#!/bin/sh
# Checks a built Cam Group app against the shared rules in DESIGN.md that the compiler cannot see. Run it on every
# build and release: sh check-app.sh path/to/App.app
set -eu
app=${1:?usage: check-app.sh path/to/App.app}
plist="$app/Contents/Info.plist"
fail=0
bad() { echo "CAMKIT_CHECK_FAIL $*" >&2; fail=1; }

[ -f "$plist" ] || { echo "CAMKIT_CHECK_FAIL no Info.plist in $app" >&2; exit 1; }
read_key() { /usr/libexec/PlistBuddy -c "Print :$1" "$plist" 2>/dev/null || true; }

# An absent kind keeps the original menu bar contract. An explicit kind must be a recognized string.
kind=menubar.
if /usr/bin/plutil -type CamAppKind "$plist" >/dev/null 2>&1; then
    # A suffix keeps command substitution from stripping newlines in the value.
    kind=$(/usr/bin/plutil -extract CamAppKind raw -expect string -n "$plist" 2>/dev/null && printf .) || kind=
fi
case "$kind" in
    menubar.)
        [ "$(read_key LSUIElement)" = "true" ] || bad "LSUIElement is not true: a Cam app lives in the menu bar, not the Dock"
        ;;
    document.)
        if /usr/bin/plutil -type LSUIElement "$plist" >/dev/null 2>&1; then
            value=$(/usr/bin/plutil -extract LSUIElement raw -expect bool "$plist" 2>/dev/null || true)
            [ "$value" = "false" ] || bad "LSUIElement must be absent or false for a document app"
        fi
        for key in CFBundleDocumentTypes UTExportedTypeDeclarations; do
            count=$(/usr/bin/plutil -extract "$key" raw -expect array "$plist" 2>/dev/null || echo 0)
            [ "$count" -gt 0 ] || bad "$key must be a nonempty array for a document app"
        done
        ;;
    *) bad "CamAppKind must be 'menubar' or 'document'" ;;
esac

# Release format: x.y.z version.
version=$(read_key CFBundleShortVersionString)
echo "$version" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' || bad "version '$version' is not x.y.z"

# Shared look: CamKit's resources are inside the app.
[ -d "$app/Contents/Resources/CamKit_CamKit.bundle" ] || bad "CamKit_CamKit.bundle is missing: CamKit text would show only in English"

# Current design: an executable stamped with an SDK before macOS 26 is drawn in the old compatibility style
# (outlined Form sections, other contrast). SwiftPM stamps the deployment target unless told otherwise.
executable="$app/Contents/MacOS/$(read_key CFBundleExecutable)"
sdk=$(/usr/bin/vtool -show-build "$executable" 2>/dev/null | awk '$1 == "sdk" { print $2; exit }')
major=${sdk%%.*}
if [ -z "$sdk" ] || [ "$major" -lt 26 ]; then
    bad "executable SDK stamp is '${sdk:-none}', not 26 or later: link with -Xlinker -platform_version -Xlinker macos -Xlinker <min> -Xlinker \$(xcrun --show-sdk-version)"
fi

[ "$fail" = 0 ] && echo "CAMKIT_CHECK_OK $app (version $version, SDK $sdk)"
exit "$fail"
