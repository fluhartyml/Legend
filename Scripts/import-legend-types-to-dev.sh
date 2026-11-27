#!/bin/bash
# REM: Michael 2026-11-27 13:3x: "yes import them into development". DEVELOPMENT ONLY. Additive only:
# REM: export the live Dev schema (backup), append the 40 Legend-only types, validate, then import.
# REM: Production is never touched here; a Deploy to Production needs his yes in CloudKit Console.
set -euo pipefail
TEAM="${1:?usage: import-legend-types-to-dev.sh <team-id>}"
C=iCloud.com.accountability.dailyrepcrew
cd "$(dirname "$0")/.."
mkdir -p Schema-Backups
STAMP=$(date "+%Y-%m-%d-%H%M")
BACKUP="Schema-Backups/dailyrepcrew-Development-$STAMP.ckdb"
/usr/bin/xcrun cktool export-schema --team-id "$TEAM" --container-id "$C" --environment development --output-file "$BACKUP"
echo "backup: $BACKUP"
for t in $(/usr/bin/grep -oE 'RECORD TYPE [A-Za-z_]+' RepCrew-Container-LegendTypes.ckdb | /usr/bin/awk '{print $3}'); do
  if /usr/bin/grep -qE "RECORD TYPE $t \(" "$BACKUP"; then echo "STOP: $t already in Dev"; exit 1; fi
done
MERGED="Schema-Backups/dailyrepcrew-Development-$STAMP-plus-Legend.ckdb"
{ /usr/bin/cat "$BACKUP"; echo; /usr/bin/grep -v '^DEFINE SCHEMA' RepCrew-Container-LegendTypes.ckdb; } > "$MERGED"
/usr/bin/xcrun cktool validate-schema --team-id "$TEAM" --container-id "$C" --environment development --file "$MERGED"
/usr/bin/xcrun cktool import-schema --team-id "$TEAM" --container-id "$C" --environment development --file "$MERGED"
echo "imported into DEVELOPMENT: $MERGED"
