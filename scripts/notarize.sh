#!/usr/bin/env bash
# Has Apple notarize a signed app or disk image and staples the ticket to it, so it opens without a
# warning, also offline.
#
#   scripts/notarize.sh build/Tagwell.app
#   scripts/notarize.sh build/Tagwell-1.2.0.dmg
#
#   APPLE_ID, APPLE_PASSWORD (an app-specific password) and APPLE_TEAM_ID are required.
set -euo pipefail

target="${1:?Usage: scripts/notarize.sh <app or dmg>}"
: "${APPLE_ID:?Set APPLE_ID}"
: "${APPLE_PASSWORD:?Set APPLE_PASSWORD}"
: "${APPLE_TEAM_ID:?Set APPLE_TEAM_ID}"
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

credentials=(--apple-id "$APPLE_ID" --password "$APPLE_PASSWORD" --team-id "$APPLE_TEAM_ID")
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
