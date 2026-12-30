#!/usr/bin/env bash
set -euo pipefail

AVD_HOME="${ANDROID_AVD_HOME:-${HOME}/.android/avd}"
AVD_CONFIG="${AVD_HOME}/test.avd/config.ini"

if [[ ! -f "$AVD_CONFIG" ]]; then
  echo "Android emulator AVD configuration not found: $AVD_CONFIG" >&2
  exit 1
fi

# android-emulator-runner appends disk-size to config.ini. The base AVD
# template can already contain disk.dataPartition.size, and the emulator
# honours the earlier value. Normalize duplicate entries so the requested
# smaller data partition actually takes effect.
TEMP_CONFIG="$(mktemp)"
awk '
  /^disk\.dataPartition\.size=/ {
    if (!written) {
      print "disk.dataPartition.size=4G"
      written = 1
    }
    next
  }
  { print }
  END {
    if (!written) print "disk.dataPartition.size=4G"
  }
' "$AVD_CONFIG" > "$TEMP_CONFIG"

cat "$TEMP_CONFIG" > "$AVD_CONFIG"
rm -f "$TEMP_CONFIG"

PARTITION_SETTING="$(grep -m1 '^disk.dataPartition.size=' "$AVD_CONFIG" || true)"
if [[ "$PARTITION_SETTING" != "disk.dataPartition.size=4G" ]]; then
  echo "Failed to normalize Android emulator userdata partition: $PARTITION_SETTING" >&2
  exit 1
fi

echo "Android emulator userdata partition configured: $PARTITION_SETTING"
