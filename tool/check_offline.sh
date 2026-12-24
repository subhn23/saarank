#!/bin/sh
# Fails if the built release APK requests network access.
set -eu
APK=${1:-build/app/outputs/flutter-apk/app-release.apk}
SDK=${ANDROID_HOME:-$HOME/Library/Android/sdk}
AAPT=$(ls "$SDK"/build-tools/*/aapt2 | sort -V | tail -1)
PERMS=$("$AAPT" dump permissions "$APK")
echo "$PERMS"
if echo "$PERMS" | grep -Eq 'android\.permission\.(INTERNET|ACCESS_NETWORK_STATE)'; then
  echo "FAIL: release APK requests network access" >&2
  exit 1
fi
echo "OK: no network permission"
