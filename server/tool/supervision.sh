#!/usr/bin/env bash
# Creates or updates the outside probe in Google Cloud Monitoring:
# three uptime checks, one e-mail channel, one alert policy and a budget. It
# can run again: what exists is updated, nothing is duplicated.
#
# Usage, from server/, once signed in with an account of the project:
#   CLOUDSDK_CONFIG=~/.votidien/gcloud tool/supervision.sh
set -euo pipefail

cd "$(dirname "$0")/.."

# The project ID, not its number: the uptime commands refuse the number.
project=votidien
email=ceo@ipapps.dev
regions=europe,usa-virginia,asia-pacific
policy_name="Votidien ne répond plus"
api=https://monitoring.googleapis.com/v3/projects/$project

gc() { gcloud --project="$project" --quiet "$@"; }
rest() {
  curl -sS --fail-with-body -H "Authorization: Bearer $(gcloud auth print-access-token)" \
    -H "Content-Type: application/json" "$@"
}

gc services enable monitoring.googleapis.com

# One check per address. Arguments: name, host, path. Every step returns on
# failure, since the bash of macOS does not stop inside $(...).
check() {
  local id
  id=$(gc monitoring uptime list-configs --filter="displayName=\"$1\"" --format='value(name)') ||
    return 1
  if [ -z "$id" ]; then
    gc monitoring uptime create "$1" --resource-type=uptime-url \
      --resource-labels="host=$2,project_id=$project" --protocol=https --path="$3" \
      --validate-ssl=true --status-codes=200 --period=1 --timeout=10 --regions="$regions" \
      >/dev/null || return 1
    id=$(gc monitoring uptime list-configs --filter="displayName=\"$1\"" --format='value(name)') ||
      return 1
  else
    gc monitoring uptime update "${id##*/}" --path="$3" --validate-ssl=true \
      --set-status-codes=200 --period=1 --timeout=10 --set-regions="$regions" >/dev/null ||
      return 1
  fi
  [ -n "$id" ] || return 1
  echo "${id##*/}"
}

api_check=$(check "Votidien API" api.votidien.ipapps.dev /health) || exit 1
files_check=$(check "Votidien fichiers publics" votidien.ipapps.dev /v1/live.json) || exit 1
privacy_check=$(check "Votidien confidentialité" votidien.ipapps.dev /confidentialite) || exit 1
ids=("$api_check" "$files_check" "$privacy_check")

# The e-mail channel, created once.
channel=$(rest "$api/notificationChannels?filter=type%3D%22email%22" |
  python3 -c "import json,sys; c=[n['name'] for n in json.load(sys.stdin).get('notificationChannels',[]) if n['labels'].get('email_address')=='$email']; print(c[0] if c else '')")
if [ -z "$channel" ]; then
  channel=$(rest -X POST "$api/notificationChannels" -d "{
    \"type\": \"email\",
    \"displayName\": \"Votidien, $email\",
    \"labels\": {\"email_address\": \"$email\"}
  }" | python3 -c "import json,sys; print(json.load(sys.stdin)['name'])")
fi

# One condition for the three checks: an address that fails from at least two
# regions for two minutes.
one_of=$(printf '\\"%s\\",' "${ids[@]}")
policy_file=$(mktemp)
trap 'rm -f "$policy_file"' EXIT
cat >"$policy_file" <<EOF
{
  "displayName": "$policy_name",
  "combiner": "OR",
  "conditions": [{
    "displayName": "Une adresse échoue depuis au moins deux régions",
    "conditionThreshold": {
      "filter": "metric.type=\"monitoring.googleapis.com/uptime_check/check_passed\" AND resource.type=\"uptime_url\" AND metric.label.check_id=one_of(${one_of%,})",
      "aggregations": [{
        "alignmentPeriod": "120s",
        "perSeriesAligner": "ALIGN_NEXT_OLDER",
        "crossSeriesReducer": "REDUCE_COUNT_FALSE",
        "groupByFields": ["metric.label.check_id"]
      }],
      "comparison": "COMPARISON_GT",
      "thresholdValue": 1,
      "duration": "120s",
      "trigger": {"count": 1}
    }
  }],
  "alertStrategy": {"autoClose": "1800s"},
  "documentation": {
    "content": "Une adresse de Votidien échoue depuis au moins deux régions. /health échoue aussi quand la base ne répond pas, ou quand les clôtures et la publication sont bloquées depuis deux minutes.",
    "mimeType": "text/markdown"
  },
  "notificationChannels": ["$channel"]
}
EOF

policy=$(gc monitoring policies list --filter="displayName=\"$policy_name\"" --format='value(name)')
if [ -z "$policy" ]; then
  gc monitoring policies create --policy-from-file="$policy_file" >/dev/null
else
  gc monitoring policies update "$policy" --policy-from-file="$policy_file" >/dev/null
fi

# A budget of one euro a month: Google Cloud cannot cap spending, but it warns
# the billing account's admins by e-mail at half, nine tenths and all of it.
billing=$(gcloud billing projects describe "$project" --format='value(billingAccountName)')
billing=${billing##*/}
[ -n "$billing" ] || exit 1
gc services enable billingbudgets.googleapis.com
budget=$(gcloud billing budgets list --billing-account="$billing" --billing-project="$project" \
  --filter="displayName=\"Votidien\"" --format='value(name)')
if [ -z "$budget" ]; then
  gcloud billing budgets create --billing-account="$billing" --billing-project="$project" \
    --display-name="Votidien" --budget-amount=1EUR --filter-projects="projects/$project" \
    --threshold-rule=percent=0.5 --threshold-rule=percent=0.9 --threshold-rule=percent=1.0 \
    >/dev/null
fi

echo "Supervision en place : ${#ids[@]} contrôles, alerte vers $email, budget de 1 € par mois."
