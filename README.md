# CamKit

What every Cam Group app shares, the way Apple's apps share AppKit and SwiftUI: design components, one language switch,
the menus, launch at login, the About panel, and updates from GitHub releases. Used by [CamLid](https://github.com/vdqvinh2004/cam-lid),
[CamNotch](https://github.com/vdqvinh2004/cam-notch) and [cam-face](https://github.com/vdqvinh2004/cam-face). The rules are in [DESIGN.md](DESIGN.md): CamKit is the standard every app follows,
CamLid included. `scripts/check-source.sh Sources` checks an app's code and `scripts/check-app.sh App.app` a built app.

```swift
.package(url: "https://github.com/vdqvinh2004/cam-kit", exact: "0.7.0")
```

```swift
import CamKit

let identity = CamAppIdentity(name: "cam-face", bundleName: "CamFace.app", bundleIdentifier: "local.camface.app",
                              repository: "vdqvinh2004/cam-face", assetPrefix: "CamFace", folderName: "cam-face")
let updates = UpdateController(identity: identity) { UpdateSafety(installBlocker: scanning ? "scanning" : nil) }
CamUpdatesView(identity: identity, snapshot: updates.snapshot, canCheck: updates.canCheck,
               canInstall: updates.canInstall, onCheck: updates.check) { updates.installAvailable(consented: $0) }
```

macOS 14 or later, Swift 6. `swift test` runs the checks. MIT License.
