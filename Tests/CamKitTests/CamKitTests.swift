import Foundation
import SwiftUI
import Testing
@testable import CamKit

private let identity = CamAppIdentity(name: "CamFace", bundleName: "CamFace.app", bundleIdentifier: "local.camface.app",
                                      repository: "owner/cam-face", assetPrefix: "CamFace", folderName: "cam-face")

/// Canned `codesign` answers: whether the signature verifies, and the designated requirement it names.
private struct CodesignFake: CamCommandRunning {
    let verifies: Bool
    let requirement: String
    func run(_ executable: String, _ arguments: [String]) -> (status: Int32, output: String) {
        if arguments.contains("--verify") { return (verifies ? 0 : 1, "") }
        return (0, requirement)
    }
}

@Suite("Release identity, versions and package checks")
struct ReleaseTests {
    private let leaf = String(repeating: "f", count: 40)

    private func requirement(leaf: String? = nil, identifier: String = "local.camface.app") -> String {
        "designated => identifier \"\(identifier)\" and certificate leaf = H\"\(leaf ?? self.leaf)\""
    }

    private func fixtureApp(identifier: String = "local.camface.app", version: String = "1.1.0") throws -> URL {
        let app = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            .appendingPathComponent("CamFace.app", isDirectory: true)
        let contents = app.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let info: [String: Any] = ["CFBundleIdentifier": identifier, "CFBundleShortVersionString": version]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: contents.appendingPathComponent("Info.plist"))
        return app
    }

    // The next three tests pin the release-format contract (DESIGN.md › Release format is a contract): installed apps
    // keep the CamKit they shipped with, so changing an expectation here breaks their updates.
    @Test func identityNamesItsGitHubPlacesAndReleaseFiles() {
        #expect(identity.releasesAPI.absoluteString == "https://api.github.com/repos/owner/cam-face/releases?per_page=5")
        #expect(identity.releasesPage.absoluteString == "https://github.com/owner/cam-face/releases")
        #expect(identity.zipName(version: "1.1.0") == "CamFace-1.1.0-macos-arm64.zip")
    }

    @Test func versionsCompareByNumberAndRefuseSuffixes() {
        #expect(ReleaseVersion("v1.10.0")! > ReleaseVersion("1.9.9")!)
        #expect(ReleaseVersion("1.2")! == ReleaseVersion("1.2.0")!)
        #expect(ReleaseVersion("1.2.0-beta") == nil)
        #expect(ReleaseVersion("1") == nil)
    }

    @Test func theChecksumFileMustNameTheZipAndHoldSixtyFourLowercaseHexDigits() {
        let digest = String(repeating: "a", count: 64)
        #expect(UpdatePackage.expectedDigest(checksumFile: "\(digest)  z.zip\n", zipName: "z.zip") == digest)
        #expect(UpdatePackage.expectedDigest(checksumFile: "\(digest)  other.zip\n", zipName: "z.zip") == nil)
        #expect(UpdatePackage.expectedDigest(checksumFile: "\(String(repeating: "A", count: 64))  z.zip", zipName: "z.zip") == nil)
        #expect(UpdatePackage.expectedDigest(checksumFile: digest, zipName: "z.zip") == nil)
    }

    @Test func theLeafCertificateIsReadOnlyFromACertificateRequirement() {
        #expect(CodeSignature.leaf(inDesignatedRequirement: requirement()) == leaf)
        #expect(CodeSignature.leaf(inDesignatedRequirement: "designated => cdhash H\"\(String(repeating: "a", count: 40))\"") == nil)
    }

    @Test func eachBundleCheckFailsOnItsOwn() throws {
        let app = try fixtureApp()
        let ok = CodesignFake(verifies: true, requirement: requirement())
        #expect(UpdatePackage.verifyBundle(app, identifier: identity.bundleIdentifier, pinnedLeaf: leaf, version: "1.1.0", runner: ok) == nil)
        #expect(UpdatePackage.verifyBundle(app.appendingPathComponent("x"), identifier: identity.bundleIdentifier, pinnedLeaf: leaf,
                                           version: "1.1.0", runner: ok) == .bundleMissing)
        #expect(UpdatePackage.verifyBundle(app, identifier: identity.bundleIdentifier, pinnedLeaf: leaf, version: "1.1.0",
                                           runner: CodesignFake(verifies: false, requirement: requirement())) == .signatureInvalid)
        #expect(UpdatePackage.verifyBundle(app, identifier: identity.bundleIdentifier, pinnedLeaf: leaf, version: "1.1.0",
                                           runner: CodesignFake(verifies: true, requirement: requirement(leaf: String(repeating: "e", count: 40)))) == .signerMismatch)
        #expect(UpdatePackage.verifyBundle(app, identifier: identity.bundleIdentifier, pinnedLeaf: leaf, version: "1.1.0",
                                           runner: CodesignFake(verifies: true, requirement: requirement(identifier: "other"))) == .identifierMismatch)
        #expect(UpdatePackage.verifyBundle(app, identifier: identity.bundleIdentifier, pinnedLeaf: leaf, version: "1.2.0", runner: ok) == .versionMismatch)
    }
}

@Suite("GitHub release feed")
struct FeedTests {
    private func body(_ releases: [[String: Any]]) -> Data { try! JSONSerialization.data(withJSONObject: releases) }
    private func asset(_ name: String, host: String = "github.com") -> [String: Any] {
        ["name": name, "browser_download_url": "https://\(host)/owner/cam-face/releases/download/v1.1.0/\(name)"]
    }

    @Test func aNewerTaggedReleaseIsOfferedWithItsAssets() {
        let current = ReleaseVersion("1.0.0")!
        let zip = "CamFace-1.1.0-macos-arm64.zip"
        let outcome = GitHubReleaseFeed.outcome(status: 200, body: body([
            ["tag_name": "v9.0.0", "draft": true],
            ["tag_name": "v1.1.0", "assets": [asset(zip), asset(zip + ".sha256")]],
        ]), current: current, identity: identity)
        guard case .available(let version, let assets) = outcome else { Issue.record("\(outcome)"); return }
        #expect(version == "1.1.0")
        #expect(assets?.zipURL.lastPathComponent == zip)
    }

    @Test func assetsOffGitHubOrWithoutAChecksumAreNotInstallable() {
        let zip = "CamFace-1.1.0-macos-arm64.zip"
        #expect(GitHubReleaseFeed.assets(of: ["assets": [asset(zip)]], version: "1.1.0", identity: identity) == nil)
        #expect(GitHubReleaseFeed.assets(of: ["assets": [asset(zip, host: "evil.example"), asset(zip + ".sha256")]],
                                         version: "1.1.0", identity: identity) == nil)
    }

    @Test func sameVersionIsCurrentAndMissingReleasesAreReported() {
        let current = ReleaseVersion("1.1.0")!
        #expect(GitHubReleaseFeed.outcome(status: 200, body: body([["tag_name": "v1.1.0"]]), current: current, identity: identity) == .current)
        #expect(GitHubReleaseFeed.outcome(status: 404, body: Data(), current: current, identity: identity) == .noCompatibleUpdate)
        #expect(GitHubReleaseFeed.outcome(status: 500, body: Data(), current: current, identity: identity) == .failed)
    }
}

@MainActor private final class FixedFeed: UpdateProbeDriver {
    var outcome: UpdateProbeOutcome
    init(_ outcome: UpdateProbeOutcome) { self.outcome = outcome }
    func checkInformation(completion: @escaping @MainActor (UpdateProbeOutcome) -> Void) throws { completion(outcome) }
}

@MainActor private final class RecordingInstaller: UpdateInstalling {
    var installs: [String] = []
    var canInstall = true
    func install(_ assets: UpdateAssets, version: String, current: ReleaseVersion,
                 completion: @escaping @MainActor (UpdateInstallOutcome) -> Void) {
        installs.append(version); completion(.launched(0))
    }
}

private final class MemoryPreferences: CamPreferences {
    var values: [String: Any] = [:]
    func bool(forKey key: String) -> Bool { values[key] as? Bool ?? false }
    func object(forKey key: String) -> Any? { values[key] }
    func set(_ value: Any?, forKey key: String) { values[key] = value }
}

@MainActor private final class SafetyBox { var value: UpdateSafety; init(_ v: UpdateSafety = UpdateSafety()) { value = v } }

@Suite("Update controller") @MainActor
struct ControllerTests {
    private let assets = UpdateAssets(zipURL: URL(string: "https://github.com/a.zip")!, checksumURL: URL(string: "https://github.com/a.zip.sha256")!)

    @Test func anAvailableReleaseInstallsOnlyWhenNothingHoldsIt() {
        let safety = SafetyBox()
        let installer = RecordingInstaller()
        let preferences = MemoryPreferences()
        let controller = UpdateController(identity: identity, safety: { safety.value }, makeDriver: { FixedFeed(.available("1.1.0", self.assets)) },
                                          installer: installer, defaults: preferences, currentVersion: "1.0.0")
        safety.value.installBlocker = "scanning"
        controller.check()
        #expect(controller.snapshot.phase == .available && controller.snapshot.waiting && controller.snapshot.reason == "scanning")
        #expect(!controller.canInstall)
        controller.installAvailable()
        #expect(installer.installs.isEmpty)
        safety.value.installBlocker = nil
        controller.refreshSafety()
        #expect(controller.snapshot.reason == "updateAvailable" && !controller.snapshot.waiting && controller.canInstall)
        safety.value.needsConsent = true
        controller.installAvailable(consented: false)
        #expect(installer.installs.isEmpty)
        controller.installAvailable(consented: true)
        #expect(installer.installs == ["1.1.0"] && controller.snapshot.phase == .installing)
        #expect(preferences.values["CamFaceLastUpdateRequest"] is Date)
    }

    @Test func aCheckBlockerDefersTheCheckUntilItClears() {
        let safety = SafetyBox(UpdateSafety(checkBlocker: "recoveryRequired"))
        let controller = UpdateController(identity: identity, safety: { safety.value }, makeDriver: { FixedFeed(.current) },
                                          defaults: MemoryPreferences(), currentVersion: "1.0.0")
        controller.check()
        #expect(controller.snapshot.phase == .deferred && controller.snapshot.reason == "recoveryRequired")
        safety.value.checkBlocker = nil
        controller.refreshSafety()
        #expect(controller.snapshot.phase == .current)
    }

    @Test func automaticChecksUseTheAppsOwnPreferenceKey() {
        let preferences = MemoryPreferences()
        let controller = UpdateController(identity: identity, safety: { UpdateSafety() }, makeDriver: { FixedFeed(.current) },
                                          defaults: preferences, currentVersion: "1.0.0")
        controller.setAutomaticChecks(true)
        #expect(preferences.values["CamFaceAutomaticUpdateChecks"] as? Bool == true)
        controller.setAutomaticChecks(false)
    }

    @Test func automaticChecksAreOnUntilTheUserTurnsThemOff() {
        let preferences = MemoryPreferences()
        func make() -> UpdateController {
            UpdateController(identity: identity, safety: { UpdateSafety() }, makeDriver: { FixedFeed(.current) },
                             defaults: preferences, currentVersion: "1.0.0")
        }
        let fresh = make()
        #expect(fresh.automaticChecks && fresh.isScheduled)
        fresh.setAutomaticChecks(false)
        let relaunched = make() // the user's off is kept
        #expect(!relaunched.automaticChecks && !relaunched.isScheduled)
    }

    @Test func anOldSnapshotWithoutWaitingStillDecodes() throws {
        let old = Data(#"{"phase":"available","reason":"updateAvailable","version":"1.1.0"}"#.utf8)
        let snapshot = try JSONDecoder().decode(UpdateSnapshot.self, from: old)
        #expect(snapshot.version == "1.1.0" && !snapshot.waiting)
    }
}

@Suite("Language")
struct LanguageTests {
    @Test func everyKitTextHasAVietnameseValueAndEnglishIsTheKey() throws {
        let vi = try #require(CamLanguage.vietnameseBundle(of: .module))
        let path = try #require(vi.path(forResource: "Localizable", ofType: "strings"))
        let table = try #require(NSDictionary(contentsOfFile: path) as? [String: String])
        #expect(table.count >= 50)
        #expect(CamLanguage.text("Check for Updates", bundle: .module, vietnamese: true) == "Kiểm tra cập nhật")
        #expect(CamLanguage.text("Check for Updates", bundle: .module, vietnamese: false) == "Check for Updates")
        CamLanguage.$override.withValue(true) {
            #expect(kitTextf("Update to %@", "1.1.0") == "Cập nhật lên 1.1.0")
            #expect(kitTextf("Quit %@", "CamFace") == "Thoát CamFace")
        }
    }

    @Test func theChoiceResolvesToALanguage() {
        #expect(CamLanguage.resolve(.vietnamese))
        #expect(!CamLanguage.resolve(.english))
    }
}

@Suite("Shared app structure")
struct SharedStructureTests {
    /// Every `kitText` and `kitTextf` key in CamKit's sources has a Vietnamese value, so no shared view shows English
    /// in Vietnamese.
    @Test func everyKitLiteralIsInTheCatalogue() throws {
        let vi = try #require(CamLanguage.vietnameseBundle(of: .module))
        let path = try #require(vi.path(forResource: "Localizable", ofType: "strings"))
        let table = try #require(NSDictionary(contentsOfFile: path) as? [String: String])
        let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Sources/CamKit")
        let files = try #require(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil))
        let literal = try NSRegularExpression(pattern: #"kitTextf?\("((?:[^"\\]|\\.)*)""#)
        var keys = Set<String>()
        for case let file as URL in files where file.pathExtension == "swift" {
            let text = try String(contentsOf: file, encoding: .utf8)
            for match in literal.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                keys.insert((text as NSString).substring(with: match.range(at: 1)).replacingOccurrences(of: "\\\"", with: "\""))
            }
        }
        keys.remove("key")   // the helpers' own parameter name
        #expect(keys.count > 40)
        #expect(keys.subtracting(table.keys).isEmpty, "missing Vietnamese: \(keys.subtracting(table.keys).sorted())")
    }

    /// The window title and the toolbar selection follow the pane, and an unknown saved pane falls back to the first.
    @Test @MainActor func theSettingsWindowFollowsThePane() {
        let panes = [CamSettingsWindow.Pane(id: "general", symbol: "gearshape") { "General" },
                     CamSettingsWindow.Pane(id: "updates", symbol: "arrow.down.circle") { "Updates" }]
        let settings = CamSettingsWindow(name: "CamKitTests", panes: panes, selected: "gone") { Text($0) }
        #expect(settings.selectedID == "general" && settings.window.title == "General")
        settings.select("updates")
        #expect(settings.selectedID == "updates" && settings.window.title == "Updates")
        #expect(settings.window.toolbar?.selectedItemIdentifier?.rawValue == "updates")
        #expect(settings.window.toolbarStyle == .preference && settings.window.contentMinSize == CamSettings.minimumSize)
        settings.window.close()
    }
    /// An app can keep Settings open (CamLid: edits still being applied); without a hook the window closes.
    @Test @MainActor func theSettingsWindowAsksBeforeClosing() {
        let panes = [CamSettingsWindow.Pane(id: "general", symbol: "gearshape") { "General" }]
        let settings = CamSettingsWindow(name: "CamKitTests", panes: panes, selected: "general") { Text($0) }
        #expect(settings.windowShouldClose(settings.window))
        var asked = 0
        settings.shouldClose = { asked += 1; return false }
        #expect(!settings.windowShouldClose(settings.window) && asked == 1)
        settings.shouldClose = nil
        settings.window.close()
    }
}

/// Quit is in Settings only when an app's menu bar icon can be hidden, never in a document app.
@MainActor @Test func settingsOffersQuitOnlyWhenTheMenuBarIconCanBeHidden() {
    let plain = CamAppSection(language: .constant(.system), launchAtLogin: .constant(false), launchHelp: "")
    let hideable = CamAppSection(language: .constant(.system), launchAtLogin: .constant(false), launchHelp: "",
                                 showInMenuBar: CamMenuBarChoice(appName: "CamFace", shown: .constant(true), quitNote: "", quit: {}))
    let document = CamAppSection(language: .constant(.system), loginItem: CamLoginItem(status: { .notRegistered }),
                                 launchHelp: "")
    #expect(!plain.offersQuit)
    #expect(hideable.offersQuit)
    #expect(!document.offersQuit)
}

@Suite("Login item")
@MainActor struct LoginItemTests {
    private struct Refused: Error {}

    /// The state is what macOS reports after a change; a failed change reads `error` with a way to Login Items.
    @Test func theStateFollowsMacOSAndAFailureSaysSo() {
        var status = CamLoginItem.State.notRegistered
        var refuse = false
        let item = CamLoginItem(status: { status }, register: { if refuse { throw Refused() }; status = .requiresApproval },
                                unregister: { status = .notRegistered })
        #expect(!item.isOn && item.note == nil && !item.offersSettings)
        item.set(true)
        #expect(item.state == .requiresApproval && item.isOn && item.offersSettings)
        CamLanguage.$override.withValue(false) { #expect(item.note?.contains("Login Items") == true) }
        status = .enabled
        item.refresh()
        #expect(item.isOn && item.note == nil)
        item.set(false)
        #expect(item.state == .notRegistered && !item.isOn)
        refuse = true
        item.set(true)
        #expect(item.state == .error && item.offersSettings && item.note != nil)
        item.refresh()
        #expect(item.state == .notRegistered)
    }

    /// The App section reads its toggle from the login item.
    @Test func theAppSectionTogglesTheLoginItem() {
        var status = CamLoginItem.State.notRegistered
        let item = CamLoginItem(status: { status }, register: { status = .enabled }, unregister: { status = .notRegistered })
        _ = CamAppSection(language: .constant(.system), loginItem: item, launchHelp: "")
        item.set(true)
        #expect(item.isOn)
    }
}

@Suite("Menus")
@MainActor struct MenuTests {
    private final class Handler: NSObject {
        @objc func settings() {}
        @objc func check() {}
        @objc func about() {}
        @objc func updates() {}
    }

    private func actions(_ handler: Handler) -> CamMenus.Actions {
        CamMenus.Actions(target: handler, settings: #selector(Handler.settings), checkForUpdates: #selector(Handler.check),
                         about: #selector(Handler.about), openUpdates: #selector(Handler.updates))
    }

    /// DESIGN.md › App structure: Update to x.y.z… while a release waits, main actions, Settings…, Activity, Check for
    /// Updates…, About, Quit, in that order and in the chosen language.
    @Test func theStatusMenuListsTheSharedItemsInOrder() {
        let handler = Handler()
        CamLanguage.$override.withValue(false) {
            let activity = CamMenus.item("Activity…", action: nil, target: nil)
            let add = CamMenus.item("Add Files…", action: nil, target: nil)
            let menu = CamMenus.statusMenu(appName: "CamFace", availableUpdate: "1.2.0", actions: actions(handler),
                                           leading: [add], afterSettings: [activity])
            #expect(menu.items.map { $0.isSeparatorItem ? "-" : $0.title } ==
                    ["Update to 1.2.0…", "-", "Add Files…", "-", "Settings…", "Activity…", "Check for Updates…",
                     "About CamFace", "-", "Quit CamFace"])
            #expect(menu.items[0].action == #selector(Handler.updates) && menu.items[0].target === handler)
            #expect(menu.items.last?.keyEquivalent == "q" && menu.items[4].keyEquivalent == ",")
            let plain = CamMenus.statusMenu(appName: "CamNotch", availableUpdate: nil, actions: actions(handler))
            #expect(plain.items.first?.title == "Settings…")
        }
        CamLanguage.$override.withValue(true) {
            let menu = CamMenus.statusMenu(appName: "CamNotch", availableUpdate: nil, actions: actions(handler))
            #expect(menu.items.map(\.title).contains("Giới thiệu CamNotch"))
        }
    }

    /// The main menu has the app menu, Edit (so text fields copy and paste) and Window.
    @Test func theMainMenuHasAppEditAndWindow() {
        let handler = Handler()
        CamLanguage.$override.withValue(false) {
            let menu = CamMenus.mainMenu(appName: "CamNotch", actions: actions(handler),
                                         items: [CamMenus.item("Show Dashboard", action: nil, key: "d", target: nil)])
            #expect(menu.items.map(\.title) == ["CamNotch", "Edit", "Window"])
            // The macOS app menu order: About first, Quit last, the app's own items after Settings….
            #expect(menu.items[0].submenu?.items.map { $0.isSeparatorItem ? "-" : $0.title } ==
                    ["About CamNotch", "Check for Updates…", "-", "Settings…", "-", "Show Dashboard", "-", "Quit CamNotch"])
            #expect(menu.items[1].submenu?.items.map(\.keyEquivalent) == ["z", "z", "x", "c", "v", "a"])
            #expect(menu.items[1].submenu?.items[1].keyEquivalentModifierMask == [.command, .shift])
            #expect(menu.items[0].submenu?.items.contains { $0.keyEquivalent == "," && $0.action == #selector(Handler.settings) } == true)
        }
    }

    /// An app's own Quit replaces terminate(_:) in both menus; the shared items carry CamKit's identifiers.
    @Test func anAppsQuitAndTheSharedIdentifiers() {
        let handler = Handler()
        let own = CamMenus.Actions(target: handler, settings: #selector(Handler.settings), checkForUpdates: #selector(Handler.check),
                                   about: #selector(Handler.about), openUpdates: #selector(Handler.updates), quit: #selector(Handler.about))
        let menu = CamMenus.statusMenu(appName: "CamLid", availableUpdate: "2.0.0", actions: own)
        #expect(menu.items.last?.action == #selector(Handler.about) && menu.items.last?.target === handler)
        #expect(menu.items.map { $0.accessibilityIdentifier() }.filter { !$0.isEmpty } ==
                ["cam.menu.update", "cam.menu.settings", "cam.menu.updates", "cam.menu.about", "cam.menu.quit"])
        let plain = CamMenus.statusMenu(appName: "CamFace", availableUpdate: nil, actions: actions(handler))
        #expect(plain.items.last?.action == #selector(NSApplication.terminate(_:)) && plain.items.last?.target === NSApp)
        CamMenus.installMainMenu(appName: "CamLid", actions: own)
        #expect(NSApp.windowsMenu === NSApp.mainMenu?.items.last?.submenu)
        CamLanguage.$override.withValue(false) { #expect(CamMenus.updateNote("2.0.0") == "update 2.0.0 available") }
    }

    @Test @available(macOS 14.4, *) func documentAppMenuItemsUseSharedLabelsAndActions() throws {
        var calls: [String] = []
        let commands = CamMenus.DocumentCommands(appName: "CamStudio", onAbout: { calls.append("about") },
                                                 onCheckForUpdates: { calls.append("updates") },
                                                 onSettings: { calls.append("settings") })
        try CamLanguage.$override.withValue(false) {
            let info = NSHostingMenu(rootView: commands.appInfoItems)
            let settings = NSHostingMenu(rootView: commands.settingsItem)
            info.update(); settings.update()
            #expect(info.items.map(\.title) == ["About CamStudio", "Check for Updates…"])
            let settingsItem = try #require(settings.items.first)
            #expect(settingsItem.title == "Settings…" && settingsItem.keyEquivalent == ","
                    && settingsItem.keyEquivalentModifierMask == .command)
            for index in info.items.indices { info.performActionForItem(at: index) }
            settings.performActionForItem(at: 0)
        }
        #expect(calls == ["about", "updates", "settings"])
        CamLanguage.$override.withValue(true) {
            let info = NSHostingMenu(rootView: commands.appInfoItems)
            info.update()
            #expect(info.items.map(\.title) == ["Giới thiệu CamStudio", "Kiểm tra cập nhật…"])
        }
    }

    @Test func theUpdateDotKeepsATemplateWithItsLabel() throws {
        let symbol = try #require(NSImage(systemSymbolName: "faceid", accessibilityDescription: "CamFace"))
        let dotted = CamMenus.withUpdateDot(symbol)
        #expect(dotted.isTemplate && dotted.accessibilityDescription == "CamFace" && dotted.size == symbol.size)
    }
}

/// check-source.sh fails on code that does itself what CamKit does, names the CamKit way, and honours an exemption.
@Test func theSourceCheckRefusesWhatCamKitDoes() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let script = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../scripts/check-source.sh")
    func run() throws -> (Int32, String) {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [script.path, folder.path]
        process.standardOutput = pipe; process.standardError = pipe
        try process.run(); process.waitUntilExit()
        return (process.terminationStatus, String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self))
    }
    let file = folder.appendingPathComponent("App.swift")
    try "let ok = CamLoginItem()\n".write(to: file, atomically: true, encoding: .utf8)
    #expect(try run().0 == 0)
    try "try SMAppService.mainApp.register()\ntypealias Tone = CamTone\n".write(to: file, atomically: true, encoding: .utf8)
    let (status, output) = try run()
    #expect(status == 1 && output.contains("CamLoginItem") && output.contains("not an alias"))
    try "try SMAppService.mainApp.register()   // camkit-exempt: test\n".write(to: file, atomically: true, encoding: .utf8)
    #expect(try run().0 == 0)
}

/// An app opened from Downloads before it was moved runs from a read-only copy: the Updates pane says how to fix that
/// instead of only pointing at the releases page.
@Test @MainActor func aTranslocatedAppIsToldToMoveIntoApplications() {
    #expect(CamUpdatesView.isTranslocated("/private/var/folders/x/T/AppTranslocation/ABC/d/CamFace.app"))
    #expect(!CamUpdatesView.isTranslocated("/Applications/CamFace.app"))
    let snapshot = UpdateSnapshot(phase: .available, reason: "updateAvailable", version: "2.0.0")
    func detail(_ translocated: Bool) -> String {
        CamUpdatesView(identity: identity, snapshot: snapshot, canCheck: true, canInstall: false, installedVersion: "1.0.0",
                       onCheck: {}, translocated: translocated).detail
    }
    #expect(detail(true).contains("Applications") && !detail(true).contains("releases page"))
    #expect(detail(false).contains("releases page"))
}
