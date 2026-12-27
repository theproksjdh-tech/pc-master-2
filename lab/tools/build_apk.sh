#!/bin/bash
# Builds and signs PC_Master_Lab.apk. Needs Godot 4.5.1 with Android templates and uber-apk-signer.
# Usage: tools/build_apk.sh [output.apk]     (env: GODOT, SIGNER, KEYSTORE)
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT=${GODOT:-/root/tools/godot}
SIGNER=${SIGNER:-/root/tools/uber-apk-signer.jar}
KEYSTORE=${KEYSTORE:-../keys/lab.jks}
PASS=${KS_PASS:-$(cat "${KEYSTORE%.jks}.pass")}
OUT=$(realpath -m "${1:-../PC_Master_Lab.apk}")
TMP=$(mktemp -d)
python3 tools/gen_i18n.py
timeout 900 "$GODOT" --headless --path . --import >/dev/null 2>&1 || true
if timeout 900 "$GODOT" --headless --path . --import 2>&1 | grep -E "SCRIPT ERROR|Parse Error"; then
  echo "parse errors, not building"; exit 1; fi
timeout 900 "$GODOT" --headless --path . --export-release "Android" "$TMP/unsigned.apk" > "$TMP/export.log" 2>&1
grep -E "ERROR" "$TMP/export.log" || true
java -jar "$SIGNER" --apks "$TMP/unsigned.apk" --ks "$KEYSTORE" --ksAlias pcmasterlab --ksPass "$PASS" --ksKeyPass "$PASS" --out "$TMP/signed" 2>&1 | grep -E "ERROR|VERIFY|Successfully" || true
mv "$TMP"/signed/*.apk "$OUT"
rm -rf "$TMP"
java -jar "$SIGNER" --apks "$OUT" --onlyVerify 2>&1 | grep -E "signature|ERROR"
echo "built $OUT"
