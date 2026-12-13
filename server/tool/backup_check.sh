#!/usr/bin/env bash
# Proves the backup chain end to end, against a real S3 storage with the rights
# and the immutability of production. Run it before each release, like
# tool/mutation.sh. Every check runs, so one pass reports every failure.
# Exit 1 if any check fails.

cd "$(dirname "$0")/.." || exit 1
export PATH="/opt/homebrew/bin:$PATH"

keys=target/backup-check
compose=(docker compose -f compose.backup-check.yml)
bucket=sauvegardes
marker=TEMOIN-JAMAIS-EN-CLAIR
# To measure the full volume: BACKUP_CHECK_VOTES=3400000 tool/backup_check.sh
votes=${BACKUP_CHECK_VOTES:-500}
status=0

finish() {
  "${compose[@]}" --profile jobs down --volumes --timeout 1 >/dev/null 2>&1
  rm -rf "$keys"
}
trap finish EXIT

check() {
  if [ "$2" = "$3" ]; then
    echo "ok    $1"
  else
    echo "ECHEC $1 : attendu [$3], obtenu [$2]"
    status=1
  fi
}

# Passes when the command fails with the expected reason. A refusal alone proves
# nothing: a mistyped command is refused too.
refuses() {
  local output
  if output=$("${@:3}" 2>&1); then
    echo "ECHEC $1 : c'était possible"
    status=1
  elif grep -qiE "$2" <<<"$output"; then
    echo "ok    $1"
  else
    echo "ECHEC $1 : refus pour une autre raison :"
    tail -n 3 <<<"$output"
    status=1
  fi
}

sql() {
  "${compose[@]}" exec -T "$1" psql -q -tA -v ON_ERROR_STOP=1 -U votidien -d votidien -c "$2"
}
admin() { "${compose[@]}" run --rm -T admin "$@" 2>/dev/null; }
backup() { "${compose[@]}" run --rm -T backup now; }
stored() { admin ls --versions "stock/$bucket" | grep -c '\.age'; }

# A digest of each table, so that a restoration is compared to the byte.
digest() {
  for table in voters candidates candidate_photos candidate_logos votes renewals \
    round_closures round_results round_blanks duels finalists app_settings web_days; do
    sql "$1" "SELECT '$table', count(*), md5(coalesce(string_agg(t::text, ',' ORDER BY t::text), ''))
              FROM $table t"
  done
}

"${compose[@]}" --profile jobs down --volumes --timeout 1 >/dev/null 2>&1
rm -rf "$keys"
mkdir -p "$keys"
"${compose[@]}" up --detach --wait --quiet-pull db restored s3 || exit 1
"${compose[@]}" --profile jobs build --quiet backup restore || exit 1

echo "== Mise en place"
for file in migrations/*.sql; do
  "${compose[@]}" exec -T db psql -q -v ON_ERROR_STOP=1 -U votidien -d votidien <"$file" || exit 1
done
# Keys and hours as random as real ones: repeated values would compress far
# better than real votes, and make the measure a lie.
voter="encode(sha256((n % 20000)::text::bytea), 'hex')"
sql db "INSERT INTO candidates (id, name, sex, birth_date, party, program_url)
        SELECT id, '$marker', 'F', '1970-01-01', 'Parti', 'https://example.org'
        FROM unnest(string_to_array('a,b,c,d,e,f,g,h,i,j,k,l', ',')) id;
        INSERT INTO candidate_photos VALUES ('a', decode('ffd8ffe0', 'hex'));
        INSERT INTO candidate_logos VALUES ('a', decode('89504e47', 'hex'));
        INSERT INTO web_days VALUES ('2027-01-12', 3, 2, 1);
        INSERT INTO voters SELECT $voter, '2026-11-01'
        FROM generate_series(0, least($votes, 20000) - 1) n;
        INSERT INTO votes
        SELECT $voter, date '2026-11-01' + (n / 20000)::int, 1, chr(97 + (random() * 11)::int),
               timestamptz '2026-11-01 08:00+01' + random() * interval '36000 seconds'
                 + (n / 20000) * interval '1 day',
               'direct'
        FROM generate_series(0, $votes - 1) n;
        INSERT INTO renewals SELECT $voter, 'a', '2027-01-19' FROM generate_series(1, 1) n"

"${compose[@]}" run --rm -T --entrypoint age-keygen backup >"$keys/cle.txt" 2>/dev/null
BACKUP_RECIPIENT=$("${compose[@]}" run --rm -T --entrypoint age-keygen backup -y /keys/cle.txt)
export BACKUP_RECIPIENT

for user in redacteur:write lecteur:read; do
  name=${user%:*}
  sed "s/BUCKET/$bucket/g" "backup/policy-${user#*:}.json" >"$keys/$name.json"
done
until admin ready stock >/dev/null 2>&1; do sleep 0.2; done
{
  BACKUP_NETWORK=votidien-backup-check_default BACKUP_ENDPOINT=http://s3:9000 \
    BACKUP_REGION=us-east-1 BACKUP_BUCKET=$bucket \
    BACKUP_ADMIN_ACCESS_KEY=administrateur BACKUP_ADMIN_SECRET_KEY=administrateur-secret \
    tool/backup_storage.sh
  admin admin user add stock redacteur redacteur-secret
  admin admin user add stock lecteur lecteur-secret
  admin admin policy create stock ecrire /keys/redacteur.json
  admin admin policy create stock lire /keys/lecteur.json
  admin admin policy attach stock ecrire --user redacteur
  admin admin policy attach stock lire --user lecteur
} >/dev/null || exit 1

echo "== Sauvegarde"
start=$SECONDS
check "la sauvegarde réussit" "$(backup >/dev/null 2>&1; echo $?)" 0
echo "      $votes votes : sauvegarde en $((SECONDS - start)) s"
check "elle arrive sur le stockage" "$(stored)" 1
check "elle laisse sa trace pour le back-office" "$(sql db 'SELECT count(*) FROM backup_runs')" 1
name=$(admin ls "stock/$bucket" | awk '{print $NF}')
admin cat "stock/$bucket/$name" >"$keys/envoye"
echo "      fichier envoyé : $(($(wc -c <"$keys/envoye") / 1000000)) Mo"
check "le fichier est chiffré" "$(head -c 21 "$keys/envoye" | head -1)" "age-encryption.org/v1"
check "aucune donnée n'est lisible" "$(grep -c -a -e "$marker" -e PGDMP "$keys/envoye")" 0
check "rien ne reste sur le disque" \
  "$("${compose[@]}" run --rm -T --entrypoint sh backup -c 'ls /work | wc -l' | tr -d ' ')" 0
check "une deuxième sauvegarde le même jour remplace sa trace" \
  "$(backup >/dev/null 2>&1; sql db 'SELECT count(*) FROM backup_runs')" 1
check "les deux fichiers sont gardés" "$(stored)" 2

echo "== Stockage"
check "chaque sauvegarde est verrouillée 30 jours" \
  "$(admin retention info --default "stock/$bucket" | grep -ciE 'compliance.*30|30.*compliance')" 1
check "elle s'efface ensuite toute seule, anciennes versions comprises" \
  "$(admin ilm rule ls "stock/$bucket" 2>&1 | grep -cE '31')" 2

echo "== Un VPS piraté"
# The same commands, with the key of the VPS, then with one that has the right.
rclone_as() {
  "${compose[@]}" run --rm -T --entrypoint rclone \
    -e RCLONE_CONFIG_OFFSITE_ACCESS_KEY_ID="$1" \
    -e RCLONE_CONFIG_OFFSITE_SECRET_ACCESS_KEY="$2" \
    backup --config /dev/null --s3-no-check-bucket "${@:3}"
}
writer=(redacteur redacteur-secret)
reader=(lecteur lecteur-secret)
owner=(administrateur administrateur-secret)
denied="access ?denied|forbidden|403|insufficient permissions"
refuses "il ne peut pas lister les sauvegardes" "$denied" rclone_as "${writer[@]}" lsf "offsite:$bucket"
check "avec la clé de lecture, la même commande marche" \
  "$(rclone_as "${reader[@]}" lsf "offsite:$bucket" 2>/dev/null | grep -c '\.age')" 2
refuses "il ne peut pas en lire une" "$denied" rclone_as "${writer[@]}" cat "offsite:$bucket/$name"
check "avec la clé de lecture, la même commande marche" \
  "$(rclone_as "${reader[@]}" cat "offsite:$bucket/$name" 2>/dev/null | head -c 21 | head -1)" \
  "age-encryption.org/v1"
# Direct calls of the storage, without any tool that looks at the file first.
mc_as() {
  "${compose[@]}" run --rm -T -e "MC_HOST_compte=http://$1:$2@s3:9000" admin "${@:3}"
}
refuses "il ne peut pas en effacer une" "$denied" \
  mc_as "${writer[@]}" rm --force "compte/$bucket/$name"
refuses "il ne peut pas en effacer toutes les versions" "$denied" \
  mc_as "${writer[@]}" rm --force --versions "compte/$bucket/$name"
refuses "la clé de lecture non plus" "$denied" \
  mc_as "${reader[@]}" rm --force "compte/$bucket/$name"
rclone_as "${writer[@]}" rcat "offsite:$bucket/temoin" --s3-no-head <<<"temoin" 2>/dev/null
check "l'administrateur efface un fichier ordinaire, donc la commande est valable" \
  "$(mc_as "${owner[@]}" rm --force "compte/$bucket/temoin" >/dev/null 2>&1; echo $?)" 0
rclone_as "${writer[@]}" rcat "offsite:$bucket/zzz-intrus" --s3-no-head <<<"intrus" 2>/dev/null
refuses "même lui ne peut pas détruire une sauvegarde avant la fin du verrou" \
  "worm|locked|retention" mc_as "${owner[@]}" rm --force --versions "compte/$bucket/$name"
check "elle est toujours là" "$(stored)" 2

echo "== Planification"
quiet() { "$@" >/dev/null 2>&1; }
sql db 'DELETE FROM backup_runs'
count=$(stored)
quiet "${compose[@]}" run --detach -T --name en-attente -e BACKUP_AT=23:59:59 backup
sleep 4
check "avant l'heure, rien ne part" "$(stored)" "$count"
quiet docker rm --force en-attente
quiet "${compose[@]}" run --detach -T --name a-l-heure backup
for _ in $(seq 1 40); do
  [ "$(sql db 'SELECT count(*) FROM backup_runs')" = 1 ] && break
  sleep 0.5
done
quiet docker rm --force a-l-heure
check "à l'heure, la sauvegarde du jour part seule" "$(stored)" "$((count + 1))"
check "un gros fichier passe en plusieurs morceaux" \
  "$("${compose[@]}" run --rm -T -e RCLONE_S3_UPLOAD_CUTOFF=0 backup now >/dev/null 2>&1; stored)" \
  "$((count + 2))"
count=$(stored)

echo "== Une sauvegarde qui échoue n'est jamais envoyée"
# A pg_dump that writes half a dump, then ends with the given code.
with_dump_ending() {
  "${compose[@]}" run --rm -T --entrypoint sh backup -c "
    mkdir /work/bin
    printf '#!/bin/sh\necho moitie-de-sauvegarde\nexit $1\n' >/work/bin/pg_dump
    chmod +x /work/bin/pg_dump
    PATH=/work/bin:\$PATH /usr/local/bin/backup.sh now
    code=\$?
    rm -rf /work/bin
    exit \$code"
}
check "un faux dump qui finit bien est envoyé, donc le test est valable" \
  "$(with_dump_ending 0 >/dev/null 2>&1; stored)" "$((count + 1))"
count=$(stored)
refuses "un dump coupé en plein milieu échoue" "." with_dump_ending 1
check "rien n'est envoyé" "$(stored)" "$count"
refuses "une base injoignable échoue" "nulle-part" \
  "${compose[@]}" run --rm -T -e PGHOST=nulle-part backup now
check "rien n'est envoyé" "$(stored)" "$count"
before=$(sql db 'SELECT finished_at FROM backup_runs')
refuses "un stockage absent échoue" "$denied|nosuchbucket" \
  "${compose[@]}" run --rm -T -e BACKUP_BUCKET=absent backup now
check "la trace reste celle de la dernière réussite" "$(sql db 'SELECT finished_at FROM backup_runs')" "$before"
check "rien ne reste sur le disque" \
  "$("${compose[@]}" run --rm -T --entrypoint sh backup -c 'ls /work | wc -l' | tr -d ' ')" 0

echo "== Restauration"
"${compose[@]}" run --rm -T --entrypoint age-keygen backup >"$keys/autre.txt" 2>/dev/null
refuses "une mauvaise clé ne restaure rien" "no identity" \
  "${compose[@]}" run --rm -T -e BACKUP_IDENTITY=/keys/autre.txt restore "$name"
check "la base reste vide" "$(sql restored "SELECT to_regclass('public.votes') IS NULL")" t
start=$SECONDS
"${compose[@]}" run --rm -T restore "$name" 2>/dev/null
echo "      restauration en $((SECONDS - start)) s"
original=$(digest db)
check "toutes les tables sont identiques à l'octet" "$(digest restored)" "$original"
check "et la comparaison porte bien sur $votes votes" "$(grep -c "^votes|$votes|" <<<"$original")" 1
refuses "elle refuse d'écraser une base qui a des votes" "Restauration refusée" \
  "${compose[@]}" run --rm -T restore "$name"
check "les données n'ont pas bougé" "$(digest restored)" "$original"
"${compose[@]}" exec -T restored psql -q -U votidien -d votidien -c 'TRUNCATE votes CASCADE' 2>/dev/null
sql db "UPDATE candidates SET party = 'Modifié après la première sauvegarde'"
backup >/dev/null 2>&1
latest=$("${compose[@]}" run --rm -T restore 2>&1)
[ $? = 0 ] || echo "$latest"
check "sans nom, elle prend la plus récente, malgré un fichier étranger" \
  "$(sql restored "SELECT DISTINCT party FROM candidates")" "Modifié après la première sauvegarde"

echo "== Test mensuel depuis un Mac"
drill=$(mktemp -d)
trap 'finish; rm -rf "$drill"' EXIT
cp "$keys/cle.txt" "$drill/backup-key.txt"
cat >"$drill/backup.env" <<EOF
BACKUP_PROVIDER=Minio
BACKUP_ENDPOINT=http://host.docker.internal:59000
BACKUP_REGION=us-east-1
BACKUP_BUCKET=$bucket
BACKUP_READ_ACCESS_KEY=lecteur
BACKUP_READ_SECRET_KEY=lecteur-secret
EOF
output=$(BACKUP_KEYS=$drill tool/backup_drill.sh 2>&1)
check "il réussit" "$(grep -c 'Test réussi' <<<"$output")" 1
check "il affiche les votes" "$(grep -c "^Votes : $votes" <<<"$output")" 1
rm "$drill/backup-key.txt"
check "sans la clé, il le dit" "$(BACKUP_KEYS=$drill tool/backup_drill.sh 2>&1 | grep -c 'Il manque')" 1

if [ "$status" = 0 ]; then echo "Tout est bon."; else echo "Des contrôles ont échoué."; fi
exit "$status"
