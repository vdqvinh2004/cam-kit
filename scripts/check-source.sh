#!/bin/sh
# Checks a Cam Group app's Swift sources for code that does itself what CamKit does (DESIGN.md: CamKit is the
# standard every app follows). Run it on every build and release: sh check-source.sh path/to/Sources [more paths]
# A line that must differ says why in a `camkit-exempt: <reason>` comment on the same line.
set -eu
[ "$#" -gt 0 ] || { echo "usage: check-source.sh path/to/Sources [more paths]" >&2; exit 2; }
rule() {   # rule <extended regex> <what to use instead> <paths...>
    pattern=$1; instead=$2; shift 2
    hits=$(grep -rnE --include='*.swift' --exclude-dir=.build -- "$pattern" "$@" 2>/dev/null | grep -v 'camkit-exempt:' || true)
    [ -z "$hits" ] && return 0
    printf 'CAMKIT_SOURCE_FAIL %s\n' "$hits" | sed '2,$s/^/CAMKIT_SOURCE_FAIL /'
    echo "  -> $instead"
}

check() {
    rule 'SMAppService\.mainApp' 'launch at login is CamLoginItem (with CamAppSection(loginItem:))' "$@"
    rule 'activate\(ignoringOtherApps' 'coming to the front is CamMenus.bringToFront()' "$@"
    rule 'NSTabViewController' 'Settings is CamSettingsWindow with CamSettingsPane' "$@"
    rule 'orderFrontStandardAboutPanel' 'About is CamAbout.show' "$@"
    rule 'typealias +[A-Za-z]+ *= *Cam[A-Z]' 'use the CamKit name itself, not an alias' "$@"
    rule 'preferredImageVisibility' 'menu items are CamMenus.item' "$@"
    rule '"Check for Updates…"|tr\("(About|Quit) [A-Za-z-]+"\)' 'the shared menu items come from CamMenus.statusMenu and CamMenus.mainMenu' "$@"
    rule 'api\.github\.com/repos/[^"]*/releases' 'release checks and installs are CamKit UpdateController' "$@"
    rule 'ofType: *"lproj"' 'text is CamLanguage.text(_:bundle:); the catalogue is CamLanguage.vietnameseBundle(of:)' "$@"
}

out=$(check "$@")
if [ -n "$out" ]; then
    echo "$out" >&2
    exit 1
fi
echo "CAMKIT_SOURCE_OK $*"
