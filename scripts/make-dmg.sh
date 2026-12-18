#!/bin/sh
# Builds the drag-to-install disk image of a signed Cam Group app, for first installs from the website or README:
#   sh make-dmg.sh path/to/App.app path/to/App-<version>-macos-arm64.dmg
# The window shows the app, an arrow and the Applications folder on the Cam Group background (dmg/background.swift).
# A copy dragged to Applications runs from there, so macOS does not translocate it and the in-app updater can replace
# it. The updater keeps using the release zip; the image is only for the first download.
# Needs uv (brew install uv): dmgbuild runs pinned through uvx, with nothing installed system-wide. It writes the
# window layout itself, without Finder or AppleScript.
set -eu
app=${1:?usage: make-dmg.sh App.app out.dmg}
out=${2:?usage: make-dmg.sh App.app out.dmg}
here=$(CDPATH='' cd -- "$(dirname "$0")" && pwd)
fail() { echo "CAMKIT_DMG_FAIL $*" >&2; exit 1; }

[ -d "$app" ] || fail "no app at $app"
case "$out" in *.dmg) ;; *) fail "the image name must end in .dmg: $out" ;; esac
[ ! -e "$out" ] || fail "$out already exists; remove it if it was never published"
command -v uvx >/dev/null 2>&1 || fail "uvx not found: install uv (brew install uv)"
/usr/bin/codesign --verify --deep --strict "$app" 2>/dev/null || fail "$app is not validly signed"
name=$(basename "$app" .app)
cdhash=$(/usr/bin/codesign -dvvv "$app" 2>&1 | sed -n 's/^CDHash=//p')

work=$(mktemp -d)
mount=""
cleanup() {
  [ -z "$mount" ] || /usr/bin/hdiutil detach -quiet "$mount" >/dev/null 2>&1 || true
  rm -rf "$work"
}
trap cleanup EXIT

/usr/bin/swift "$here/dmg/background.swift" "$name" "$work" || fail "background"
icon="$app/Contents/Resources/AppIcon.icns"
[ -f "$icon" ] || icon=""
uvx --quiet --python 3.12 --from dmgbuild==2.0.0 dmgbuild -s "$here/dmg/settings.py" \
  -D app="$app" -D background="$work/background.png" -D icon="$icon" "$name" "$out" >"$work/dmgbuild.log" 2>&1 \
  || { tail -20 "$work/dmgbuild.log" >&2; fail "dmgbuild"; }

# The image must hold the same signed app, the Applications link and the window layout.
/usr/bin/hdiutil verify -quiet "$out" || fail "hdiutil verify"
mount="$work/mount"
mkdir "$mount"
/usr/bin/hdiutil attach -quiet -readonly -nobrowse -noautoopen -mountpoint "$mount" "$out" || { mount=""; fail "attach"; }
/usr/bin/codesign --verify --deep --strict "$mount/$name.app" 2>/dev/null || fail "the app in the image fails codesign --verify"
[ "$(/usr/bin/codesign -dvvv "$mount/$name.app" 2>&1 | sed -n 's/^CDHash=//p')" = "$cdhash" ] || fail "the app in the image differs"
[ "$(readlink "$mount/Applications")" = /Applications ] || fail "Applications link missing"
[ -f "$mount/.DS_Store" ] && [ -f "$mount/.background.png" ] || fail "window layout or background missing"
echo "DMG_OK $out"
