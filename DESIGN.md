# Cam Design System

The rules every Cam Group app follows, so the apps look and behave as one family. Apple's Human Interface Guidelines
come first; these rules only choose among what they allow. App-specific layout lives in each app's own design notes
(CamLid: `design-system/camlid/MASTER.md`).

## Visual rules

- System typography, semantic primary and secondary labels, the system accent colour and SF Symbols.
- Spacing of 8, 12 and 16 pt. Native corners and materials. Monospaced digits for values that change.
- State never shows by colour alone: each `CamTone` comes with a symbol and words (`CamStatusLabel`, `CamNoticeCard`).
- No decorative gradients inside windows, no custom fonts, no perpetual animation.
- Respect system appearance, Reduce Motion, Reduce Transparency and Increase Contrast (`CamMetricChip` and `camPill`
  draw a clear outline under Increase Contrast).

## Components (CamKit)

| Component | Use |
| --- | --- |
| `CamTone` | neutral, info, accent, success, warning, danger: foreground, card fill and text colour |
| `CamStatusLabel` | one line of state, validation or notice: symbol plus text |
| `CamNoticeCard` | a rounded notice with a title, optional detail and one optional action |
| `CamEmptyState` | an empty list or no matches: symbol, title, message, optional action |
| `CamMetricChip` | a compact value with a symbol, equal width in a row |
| `camPill(_:)` | the one capsule style for selectable and activity pills |
| `CamUpdatesView` | Settings › Updates |

## App structure

- **Settings** is the native Settings window (Command-comma) with a segmented pane picker at the top: General first,
  Updates last. Changes apply at once; there is no Save button. Validation appears beside its control.
- **General** holds Language (System, English, Tiếng Việt), Open at Login, and the app's own general choices.
- **About** is the standard macOS About panel (`CamAbout.show`): icon, name, version and copyright from the bundle,
  one sentence and the GitHub link as credits.
- **App menu**: About, Check for Updates…, Settings…, then Quit. Standard shortcuts only.
- **Language**: English and Vietnamese. Keys are the English text; each bundle's `Localizable.xcstrings` holds the
  Vietnamese. `CamLanguage` is the one switch for the app and CamKit together.
- **Icon**: an Icon Composer `.icon` with Light and Dark fills, one simple glyph, no text.

## Updates

All Cam apps update the same way (CamLid specs 021 and 026):

1. **Check** asks the GitHub releases API of the app's repository. Nothing is downloaded. Automatic checks are off by
   default and run at most once a day.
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
