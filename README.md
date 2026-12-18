# CamKit

What every Cam Group app shares, the way Apple's apps share AppKit and SwiftUI: design components, one language switch,
the menus, launch at login, the About panel, and updates from GitHub releases. Used by [CamLid](https://github.com/vdqvinh2004/cam-lid),
[CamNotch](https://github.com/vdqvinh2004/cam-notch) and [CamFace](https://github.com/vdqvinh2004/cam-face). The rules are in [DESIGN.md](DESIGN.md): CamKit is the standard every app follows,
CamLid included. `scripts/check-source.sh Sources` checks an app's code and `scripts/check-app.sh App.app` a built app.
`scripts/make-dmg.sh App.app App-<version>-macos-arm64.dmg` builds the drag-to-install disk image (needs `uv`).

```swift
.package(url: "https://github.com/vdqvinh2004/cam-kit", exact: "0.10.0")
```

```swift
import CamKit

let identity = CamAppIdentity(name: "CamFace", bundleName: "CamFace.app", bundleIdentifier: "local.camface.app",
                              repository: "vdqvinh2004/cam-face", assetPrefix: "CamFace", folderName: "cam-face")
let updates = UpdateController(identity: identity) { UpdateSafety(installBlocker: scanning ? "scanning" : nil) }
CamUpdatesView(identity: identity, snapshot: updates.snapshot, canCheck: updates.canCheck,
               canInstall: updates.canInstall, onCheck: updates.check) { updates.installAvailable(consented: $0) }
```

## App kinds

- **Menu bar app:** Set `LSUIElement` to `true`. `CamAppKind` defaults to `menubar`, so existing apps need no plist change.
  Keep using `CamMenus.statusMenu` and `CamMenus.installMainMenu`.
- **Document app:** Set the Info.plist string `CamAppKind` to `document`, omit `LSUIElement` (or set it to Boolean
  `false`), and provide nonempty `CFBundleDocumentTypes` and `UTExportedTypeDeclarations` arrays. Use `DocumentGroup`
  and add `CamMenus.DocumentCommands` to that scene, not `CamMenus.installMainMenu`. Native File, Edit, Window, and
  Quit stay intact. Use `CamAppSection(language:loginItem:launchHelp:)` without `showInMenuBar`, and the same shared
  Settings, About, and daily update check as a menu bar app. Follow the [new app checklist](DESIGN.md#new-app-checklist).

Attach these commands to your `DocumentGroup`; the handlers show About, open Settings › Updates and check, and open
Settings respectively:

```swift
.commands {
    CamMenus.DocumentCommands(appName: "CamStudio", onAbout: showAbout,
                              onCheckForUpdates: checkForUpdates, onSettings: showSettings)
}
```

macOS 14 or later, Swift 6. `swift test` runs the checks. MIT License.
