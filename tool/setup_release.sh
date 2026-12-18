#!/bin/bash
# Asks for the keystore password and the Google Maps keys, and writes them to
# the local files git ignores. Nothing you type is shown. Enter = keep as is.
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
store=android/advo360-release.jks

ask() { printf '%s' "$1" >&2; IFS= read -rs REPLY; echo >&2; }

while :; do
  ask 'Keystore password (Enter to skip): '
  pass=$REPLY
  [ -z "$pass" ] && break
  if PASS=$pass keytool -list -keystore "$store" -storepass:env PASS -alias advo360 >/dev/null 2>&1; then
    esc=${pass//\\/\\\\}
    printf 'storeFile=advo360-release.jks\nstorePassword=%s\nkeyAlias=advo360\nkeyPassword=%s\n' "$esc" "$esc" > android/key.properties
    echo '  Correct. Saved.'
    break
  fi
  echo '  Wrong password. Try again.'
done

maps_key() { # label, file, name
  while :; do
    ask "$1 Maps key (Enter to skip): "
    local key=${REPLY//[[:space:]]/}
    [ -z "$key" ] && return
    if [[ $key =~ ^AIza[A-Za-z0-9_-]{35}$ ]]; then
      printf '%s=%s\n' "$3" "$key" > "$2"
      echo '  Saved.'
      return
    fi
    echo '  That does not look like a Google key (39 characters, starts with AIza). Copy only the key.'
  done
}
maps_key Android android/secrets.properties MAPS_API_KEY
maps_key iOS ios/Flutter/Secrets.xcconfig GOOGLE_MAPS_API_KEY
echo 'Done. Tell Claude to build the APK.'
