# Cam Design System

The rules every Cam Group app follows, so the apps look and behave as one family. Apple's Human Interface Guidelines
come first; these rules only choose among what they allow. App-specific layout lives in each app's own design notes
(CamLid: `design-system/camlid/MASTER.md`), which may add to these rules but never contradict them.

**CamKit is the standard; no app is the reference** (owner decision, 2026-12-15, replacing "CamLid is the reference"
of 2026-12-08). These rules and CamKit's components define how every Cam app looks and behaves. When an app differs
from CamKit, the app changes, CamLid included. When an app needs something CamKit lacks, it is added to CamKit first,
then used. An app never copies another app's code or draws its own version of a shared part. The checklist at the end
holds for every Cam app, new or existing, and `scripts/check-source.sh` and `scripts/check-app.sh` enforce what they can.

## Visual rules

- System typography, semantic primary and secondary labels, the system accent colour and SF Symbols.
- Spacing of 8, 12 and 16 pt; the dashboard's 10 pt inset keeps its cards concentric (below). Native
  corners and materials. Monospaced digits for values that change.
- State never shows by colour alone: each `CamTone` comes with a symbol and words (`CamStatusLabel`, `CamNoticeCard`).
- No decorative gradients inside windows, no custom fonts, no perpetual animation.
- Respect system appearance, Reduce Motion, Reduce Transparency and Increase Contrast (`CamMetricChip`, `camPill` and
  `CamNoticeCard` draw a clear outline under Increase Contrast).

## Apple standards

Rules taken from Apple's Human Interface Guidelines and the macOS 26 design system, with what CamKit already does for
each. They bind every Cam app; when a rule here and the HIG differ, the HIG wins and this section is corrected.

- **Concentric corners.** A rounded shape inside a rounded container shares its corner centres: inner radius = outer
  radius − inset, never more. Capsules are concentric by shape, so pills, chips and small controls are capsules
  (`camPill`, `CamMetricChip`, `CamActionPill`). `CamNoticeCard` uses 8 pt: the dashboard popover's corner less
  `CamDashboard`'s 10 pt inset. Do not use `ConcentricRectangle` (macOS 26) in shared views: it resolves only where a
  container shape exists, and inside a grouped `Form` it draws **square** corners (probe on macOS 27.0.1,
  2026-12-12). An app's own nested shape states its radius as container − inset in a comment.
- **System controls and materials first.** Native buttons, toggles, Forms, toolbars and popovers get Liquid Glass,
  focus rings, keyboard access and accessibility for free. A custom surface is for content the system has no control
  for; it never imitates glass with its own blur or gradient.
- **Increase Contrast.** Every custom filled shape that carries meaning (card, pill, chip) gains a clear outline when
  `colorSchemeContrast` is `.increased`. Tinted fills alone are too faint.
- **Reduce Motion and Reduce Transparency.** Motion that moves or scales becomes a crossfade or nothing; translucent
  custom surfaces become opaque.
- **Colour is never the only cue.** A state has a symbol and words (`CamTone` with `CamStatusLabel` or
  `CamNoticeCard`); semantic system colours keep contrast in Light, Dark and Increase Contrast.
- **Hit regions.** Interactive elements get padding around them so the hit region is larger than the glyph, and an
  icon-only button has a label for VoiceOver and a tooltip (`CamDashboardHeader`'s Activity button). Apple gives no
  numeric minimum for macOS; do not invent one.

Sources: [HIG](https://developer.apple.com/design/human-interface-guidelines/),
[Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility),
[Pointing devices](https://developer.apple.com/design/human-interface-guidelines/pointing-devices),
[WWDC25: Get to know the new design system](https://developer.apple.com/videos/play/wwdc2025/356/),
[ConcentricRectangle](https://developer.apple.com/documentation/swiftui/concentricrectangle).

## Components (CamKit)

| Component | Use |
| --- | --- |
| `CamTone` | neutral, info, accent, success, warning, danger: foreground, card fill and text colour |
| `CamStatusLabel` | one line of state, validation or notice: symbol plus text |
| `CamStatusRow` | a setup step in Settings: title with a done or not-done symbol, and Done, Not done or the app's own detail |
| `CamNoticeCard` | a rounded notice with a title, optional detail and one optional action; `cornerRadius` 8 pt, concentric in the dashboard |
| `CamEmptyState` | an empty list or no matches: symbol, title, message, optional action |
| `CamMetricChip` | a compact value with a symbol, equal width in a row |
| `camPill(_:)` | the one capsule style for selectable and activity pills |
| `CamUpdatesView` | the update status, check and install |
| `CamSettingsPane` | every Settings pane: a grouped Form in a scroll view (`cam.settings.scroll`), the same size and contrast in every app; an optional footer stays below the scroll view |
| `CamSettingsWindow` | the Settings window: one hosting view under a preference `NSToolbar`, title = pane name; `onSelect` reports a toolbar pick, `shouldClose` can keep the window open |
| `CamAppSection` | General › App: Language, Launch at login, plus the app's login notes; menu bar apps with a `CamMenuBarChoice` add Show in menu bar and then Quit, with one line on what stops |
| `CamUpdatesSettings` | Settings › Updates: the status, Installed version and the daily check |
| `CamSettings` | the Settings window size (580 × 700) and its smallest size (500 × 360) |
| `CamDashboard` | the menu bar dashboard frame: 390 pt wide, padding 10, spacing 8; the content is the app's |
| `CamDashboardHeader` | the dashboard's first line: secondary symbol, one-word headline (`CamDashboardStatus`) or the app's own leading view, Activity button (`cam.dashboard.activity`) |
| `CamDashboardDetail` | one secondary line under the header |
| `CamActionPill` | a main dashboard action: equal-width pill, accent while selected, dimmed and disabled while unavailable |

## App structure

- **Menu bar (`CamAppKind`: `menubar` or absent)**: a Cam app that works in the background lives in the menu bar,
  with no Dock icon (`LSUIElement` is `true`). Its
  SF Symbol template icon shows the state, with words for VoiceOver and the tooltip. A dashboard is optional and only
  for an app that needs live controls (CamLid: sessions). With one, left-click opens it: a `CamDashboard` built from
  CamKit parts and tones (`CamStatusLabel` or `CamDashboardHeader`, `CamNoticeCard`, `CamActionPill`,
  `CamMetricChip`), showing only what the person needs now; apps share the parts and colours, not the layout (owner,
  2026-12-08). Right-click or Control-click opens the menu: the app's main actions, Settings…, Activity or log, Check
  for Updates…, About, Quit. Without a dashboard (CamFace), any click opens that menu, kept short: Settings…,
  Activity…, Check for Updates…, About, then Quit. `CamMenus.statusMenu` builds that menu, `CamMenus.mainMenu` the app,
  Edit and Window menus shown while a window is active, and `CamMenus.withUpdateDot` the icon's update dot.
  Opening the app again while it runs shows Settings (`applicationShouldHandleReopen`). An app may offer **Show in menu bar** (General › App, on by
  default): off hides the icon, and opening the app again is then the way back to Settings.
- **Document (`CamAppKind`: `document`)**: a regular Dock app such as CamStudio opens and reopens document windows
  using SwiftUI `DocumentGroup` as its first scene. No status item, utility dashboard, or reopen-to-Settings override.
  Omit `LSUIElement` or set it to Boolean `false`. Register the app's format with nonempty `CFBundleDocumentTypes`
  and `UTExportedTypeDeclarations` arrays in Info.plist; use the same type identifier in the document code.
  Add `CamMenus.DocumentCommands` to `DocumentGroup` with `.commands`. Wire About to `CamAbout.show`, Check for
  Updates… to the update check and Updates pane, and Settings… (Command-comma) to the shared Settings window.
  Do not install `CamMenus.mainMenu` or a second Settings command. SwiftUI and macOS retain File, Edit, Window,
  and native Quit, including document and focused-window behavior.
- **Settings** is a native preference window (Command-comma) with a toolbar, an icon and a label per pane, General
  first and Updates last. The window title is the pane name, and the last pane is kept. Changes apply at once; there
  is no Save button. Validation appears beside its control. `CamSettingsWindow` is one hosting view
  that switches panes under an `NSToolbar` (not an `NSTabViewController`, which draws panes on another background and
  drops the section fill). Panes, the shared sections and the window size come from CamKit, so two apps never draw
  Settings differently; an app writes only its own sections.
- **General** holds the app's own general choices, then App (`CamAppSection`: Language and Launch at login, read
  from macOS through `CamLoginItem`). Document apps omit `showInMenuBar` and quit from the native app menu. Only a
  menu bar app that can hide its icon (`CamMenuBarChoice`) also has **Quit** in Settings, as the last General section
  with one line on what stops, since a hidden icon takes its menu's Quit with it (owner decision, 2026-12-13).
- **About** is the standard macOS About panel (`CamAbout.show`): icon, name, version and copyright from the bundle,
  one sentence and the GitHub link as credits.
- **Build**: link against the current macOS SDK, as Xcode does. SwiftPM stamps the deployment target as the SDK
  version, and macOS then draws SwiftUI in its old compatibility style (outlined Form sections, other contrast); pass
  `-Xlinker -platform_version -Xlinker macos -Xlinker <min> -Xlinker $(xcrun --show-sdk-version)`. Every build and
  release runs `scripts/check-app.sh <App.app>`, which fails on this and on the other rules the compiler cannot see.
- **App menu**: About, Check for Updates…, Settings…, then Quit, with standard system items retained in document
  apps. Standard shortcuts only.
- **Language**: English and Vietnamese. Keys are the English text; each bundle's `Localizable.xcstrings` holds the
  Vietnamese. `CamLanguage` is the one switch for the app and CamKit together; native document commands follow the
  system's language.
- **Icon**: an orange (*cam*) with the app's own idea on or in it (CamLid: the lid lifted open; CamFace: the Face ID
  mark), on a cream tile in Light and a night tile with stars in Dark. An Icon Composer `.icon`, drawn by a script with
  the shared peel, leaf and tiles (first drawn for CamLid: `scripts/make-app-icon.swift`). No text.

## Updates

All Cam apps update the same way (CamLid specs 021 and 026):

1. **Check** asks the GitHub releases API of the app's repository. Nothing is downloaded. Automatic checks are **on by
   default in every Cam app** (owner rule, 2026-12-17) and run at most once a day. Only the user's own choice in
   Settings › Updates turns them off, and that choice is kept; an app never ships them off or turns them off for the
   user.
2. **Update to X** appears for a newer release that has `<Prefix>-<version>-macos-arm64.zip` and its `.sha256`.
   One confirmation alert, then the zip is downloaded without cookies or an account.
3. Before anything changes: the SHA-256 must match, `codesign --verify --deep --strict` must pass, the signer's leaf
   certificate must equal the running app's, the bundle identifier must match and the version must be newer and equal to
   the tag. A failed check deletes the download and names the check.
4. A script waits for the app to quit, moves the old app to
   `~/Library/Application Support/<App>/Update/previous/` and starts the new one. Rollback is manual from that folder.

Releases are signed with the project's own certificate (no Apple Developer ID), so the pinned leaf certificate is what
makes an update trustworthy.

### Release format is a contract

Every installed copy of a Cam app updates itself with the CamKit it was built with, and that copy never changes. So each
release must stay readable by **every CamKit version that has shipped**, not only the newest. A release provides:

- a published (not draft) GitHub release whose tag is a numeric version, `v1.2.3` (2–4 numbers, no suffix). Other tags,
  such as `model-1`, are skipped;
- the newest app release among the repository's **5 most recent releases** (the API asks for `per_page=5`, and the first
  version tag in that list is taken as the newest);
- the asset `<assetPrefix>-<version>-macos-arm64.zip`, where `<version>` is the tag without `v`, with
  `<bundleName>` (such as `CamLid.app`) at the top level of the zip;
- the asset `<zip name>.sha256`, one line of `shasum -a 256` output: `<64 lowercase hex>  <zip name>`;
- both assets on github.com over HTTPS;
- an app signed with the **same leaf certificate** as the installed app, with the same bundle identifier and a
  `CFBundleShortVersionString` equal to `<version>`.

Rules:

1. A new CamKit version may accept more, but must not require anything a release in the format above lacks.
2. If the format must change, publish both the old and the new assets in every release while any shipped version still
   reads the old ones.
3. Never change an app's `CamAppIdentity` after it has shipped (`repository`, `assetPrefix`, `bundleName`,
   `bundleIdentifier`, `folderName`), or its signing certificate. Installed copies could no longer update and would need
   a manual download.
4. The release-format tests in `Tests/CamKitTests` pin this contract. Changing one of their expectations is a contract
   change: follow rule 2.

### First install: the disk image

The zip is for the updater. People download the disk image, `<assetPrefix>-<version>-macos-arm64.dmg` with its `.sha256`,
built by `scripts/make-dmg.sh <App.app> <out.dmg>` from the same signed app. It opens on a window with the app, an arrow
and the Applications folder on the Cam Group background (`scripts/dmg/`). An app opened straight from Downloads runs from
a read-only copy (App Translocation) that the updater cannot replace; a copy dragged to Applications can. Download
buttons and README links point at the image; the release notes give its SHA-256 beside the zip's.

## New app checklist

No Cam app, new or existing, is finished until each line holds. CamFace 1.2.0 missed the first four and looked
different from the others while it used CamKit.

1. Settings is a `CamSettingsWindow`; every pane is a `CamSettingsPane`; General ends with `CamAppSection` (with
   `CamLoginItem`, and `CamMenuBarChoice` only when the icon can be hidden, which adds Quit); Updates is `CamUpdatesSettings` with
   `CamUpdatesView`. No `NSTabViewController`, no own `Form` wrapper, no own window size.
2. Only a menu bar app with live controls needs a dashboard; otherwise the status menu opens on any click. A
   dashboard is a `CamDashboard` built only from CamKit parts and `CamTone` colours, with no own paddings, widths,
   pill or chip styles, and its content is the app's own and minimal.
3. The build stamps the current SDK, and `scripts/check-app.sh` passes on the built app in the build script and in the
   release script.
4. `scripts/check-source.sh` passes on the app's sources in the build script and in the release script. Settings and
   any dashboard show only CamKit's parts: check screenshots in Light and Dark and in both languages against these
   rules (section fill, footer size and colour, toolbar, size), never the code alone.
5. Text goes through `CamLanguage` with Vietnamese for every key; CamKit's own text comes from CamKit.
6. The Apple standards above hold: nested corners concentric (container − inset), meaningful custom shapes outlined
   under Increase Contrast, motion and transparency reduced on request, no state by colour alone.
7. The app passes its kind's checklist below. Both kinds use `CamAbout`, the orange icon, the release format above,
   and daily update checks on by default.
   - **Menu bar**: `CamAppKind` absent or `menubar`, `LSUIElement` true, status and app menus from `CamMenus`.
     Reopening shows Settings.
   - **Document**: `CamAppKind` is `document`, `LSUIElement` absent or false, and both document registration arrays
     are populated. No status item, menu bar choice, or Quit in Settings. Verify Finder opens the registered format;
     File › New/Open/Save, Edit › Undo/Redo, and Window commands target the right window with two documents open.
     Verify native Quit respects unsaved changes, reopening follows the normal document lifecycle, and the app-menu
     About, Check for Updates…, and Command-comma Settings commands work.

When an app needs something CamKit lacks, add it to CamKit first, shaped by these rules and Apple's guidelines, then
use it in the app. A line that must differ from CamKit carries a `camkit-exempt: <reason>` comment that
`check-source.sh` accepts; keep those rare and say why.

