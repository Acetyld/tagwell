#!/usr/bin/env bash
# Has Apple notarize a signed app or disk image and staples the ticket to it, so it opens without a
# warning, also offline.
#
#   scripts/notarize.sh build/Tagwell.app
#   scripts/notarize.sh build/Tagwell-1.2.0.dmg
#
#   Required, from the team's App Store Connect API key: APPLE_API_KEY (its key ID), APPLE_API_ISSUER
#   (the issuer ID) and APPLE_API_KEY_PATH (where its .p8 file is).
set -euo pipefail

target="${1:?Usage: scripts/notarize.sh <app or dmg>}"
: "${APPLE_API_KEY:?Set APPLE_API_KEY}"
: "${APPLE_API_ISSUER:?Set APPLE_API_ISSUER}"
: "${APPLE_API_KEY_PATH:?Set APPLE_API_KEY_PATH}"
[ -f "$APPLE_API_KEY_PATH" ] || { echo "notarize: there is no key file at APPLE_API_KEY_PATH" >&2; exit 1; }
[ -e "$target" ] || { echo "notarize: $target is missing" >&2; exit 1; }

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# Apple takes a disk image as it is; an app goes up in a zip.
upload="$target"
case "$target" in
    *.app)
        upload="$work/$(basename "$target" .app).zip"
        ditto -c -k --sequesterRsrc --keepParent "$target" "$upload"
        ;;
esac

credentials=(--key "$APPLE_API_KEY_PATH" --key-id "$APPLE_API_KEY" --issuer "$APPLE_API_ISSUER")
result="$work/result.json"
# notarytool also exits 0 when Apple turns the upload down, so the answer itself is read below.
xcrun notarytool submit "$upload" "${credentials[@]}" --wait --output-format json > "$result" || true
status="$(plutil -extract status raw -o - "$result" 2>/dev/null || true)"
id="$(plutil -extract id raw -o - "$result" 2>/dev/null || true)"
if [ "$status" != "Accepted" ]; then
    echo "notarize: Apple did not accept $target (status: ${status:-none})" >&2
    # Apple's own list of what is wrong with it.
    [ -z "$id" ] || xcrun notarytool log "$id" "${credentials[@]}" >&2 || true
    exit 1
fi

xcrun stapler staple "$target"
xcrun stapler validate "$target"
echo "Notarized $target"
