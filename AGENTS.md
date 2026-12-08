# CamKit

The shared package of the Cam Group apps (CamLid, cam-face and any later one). Read [DESIGN.md](DESIGN.md) first.

- CamLid's look is the reference (owner decision, 2026-12-08). Shape every shared view from CamLid; never change CamLid
  to match another app.
- A new or changed app UI uses the CamKit components and passes the DESIGN.md "New app checklist", including a
  side-by-side screenshot comparison with CamLid. If CamKit lacks a piece, add it here first.
- Every built app passes `sh scripts/check-app.sh <App.app>`.
- Keep the release format contract in DESIGN.md; its tests pin it.
- Every `kitText` key needs a Vietnamese value in `Sources/CamKit/Resources/Localizable.xcstrings`; `swift test`
  checks it.
