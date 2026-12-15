# CamKit

The shared package of the Cam Group apps (CamLid, CamNotch, cam-face and any later one). Read [DESIGN.md](DESIGN.md) first.

- CamKit is the standard; no app is the reference (owner decision, 2026-12-15). Every app, CamLid included, follows
  DESIGN.md and uses CamKit's parts; when an app differs, the app changes. If an app needs a piece CamKit lacks, add it
  here first, shaped by DESIGN.md and Apple's guidelines, then use it in every app that has that need.
- A dashboard is optional (cam-face has none: any click opens a short menu); when present it uses CamKit's parts and
  colours and shows only what its own app needs.
- Every app passes the DESIGN.md checklist, including screenshots in both appearances and languages.
- Every app's sources pass `sh scripts/check-source.sh <Sources>` in its build and release scripts. Add a rule there
  when CamKit takes over something apps used to do themselves.
- Every built app passes `sh scripts/check-app.sh <App.app>`.
- Keep the release format contract in DESIGN.md; its tests pin it.
- Every `kitText` key needs a Vietnamese value in `Sources/CamKit/Resources/Localizable.xcstrings`; `swift test`
  checks it.
