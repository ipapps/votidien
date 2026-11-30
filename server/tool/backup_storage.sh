#!/usr/bin/env bash
# Creates the backup storage, once, with the administrator key of the Object
# Storage. It runs from a Mac, never from the VPS.
#
# Needs BACKUP_ENDPOINT, BACKUP_REGION, BACKUP_BUCKET, BACKUP_ADMIN_ACCESS_KEY
# and BACKUP_ADMIN_SECRET_KEY.

set -euo pipefail

# Nobody can destroy a backup during these days, not even the administrator.
retention_days=30
# One more day, so that the storage never tries to expire a locked file.
expiry_days=31

aws() {
  docker run --rm --network "${BACKUP_NETWORK:-bridge}" \
    -e AWS_ACCESS_KEY_ID="$BACKUP_ADMIN_ACCESS_KEY" \
    -e AWS_SECRET_ACCESS_KEY="$BACKUP_ADMIN_SECRET_KEY" \
    -e AWS_DEFAULT_REGION="$BACKUP_REGION" \
    amazon/aws-cli:2.27.50 --endpoint-url "$BACKUP_ENDPOINT" s3api "$@"
}

aws create-bucket --bucket "$BACKUP_BUCKET" --object-lock-enabled-for-bucket \
  --create-bucket-configuration "LocationConstraint=$BACKUP_REGION" >/dev/null

aws put-object-lock-configuration --bucket "$BACKUP_BUCKET" \
  --object-lock-configuration \
  "{\"ObjectLockEnabled\":\"Enabled\",\"Rule\":{\"DefaultRetention\":{\"Mode\":\"COMPLIANCE\",\"Days\":$retention_days}}}"

aws put-bucket-lifecycle-configuration --bucket "$BACKUP_BUCKET" \
  --lifecycle-configuration \
  "{\"Rules\":[{\"ID\":\"expire\",\"Status\":\"Enabled\",\"Filter\":{\"Prefix\":\"\"},\"Expiration\":{\"Days\":$expiry_days},\"NoncurrentVersionExpiration\":{\"NoncurrentDays\":$expiry_days}}]}"

echo "Stockage prêt : verrou de $retention_days jours, effacement après $expiry_days jours."
