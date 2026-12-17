import AppKit
import SwiftUI

/// Shared Cam app menus (DESIGN.md › App structure). Menu bar apps use the AppKit menus and update dot;
/// SwiftUI document apps add `DocumentCommands` to their scene instead of installing a main menu.
@MainActor public enum CamMenus {
    /// App-menu commands for a SwiftUI `DocumentGroup`. File, Edit, Window and Quit stay native.
    public struct DocumentCommands: Commands {
        private let appName: String
        private let onAbout: () -> Void
        private let onCheckForUpdates: () -> Void
        private let onSettings: () -> Void

        public init(appName: String, onAbout: @escaping () -> Void, onCheckForUpdates: @escaping () -> Void,
                    onSettings: @escaping () -> Void) {
            self.appName = appName
            self.onAbout = onAbout
            self.onCheckForUpdates = onCheckForUpdates
            self.onSettings = onSettings
        }

        public var body: some Commands {
            CommandGroup(replacing: .appInfo) { appInfoItems }
            CommandGroup(replacing: .appSettings) { settingsItem }
        }

        @ViewBuilder var appInfoItems: some View {
            Button(kitTextf("About %@", appName), action: onAbout)
            Button(kitText("Check for Updates…"), action: onCheckForUpdates)
        }

        var settingsItem: some View {
            Button(kitText("Settings…"), action: onSettings).keyboardShortcut(",")
        }
    }

    /// The app's handlers for the shared items. `openUpdates` shows Settings › Updates, where the Update button is.
    public struct Actions {
        public let target: AnyObject
        public let settings: Selector
        public let checkForUpdates: Selector
        public let about: Selector
        public let openUpdates: Selector
        /// The app's own Quit (CamLid releases its power hold first). Nil: `NSApplication.terminate(_:)`.
        public let quit: Selector?

        public init(target: AnyObject, settings: Selector, checkForUpdates: Selector, about: Selector,
                    openUpdates: Selector, quit: Selector? = nil) {
            self.target = target
            self.settings = settings
            self.checkForUpdates = checkForUpdates
            self.about = about
            self.openUpdates = openUpdates
            self.quit = quit
        }

        @MainActor func quitItem(appName: String) -> NSMenuItem {
            CamMenus.item(kitTextf("Quit %@", appName), action: quit ?? #selector(NSApplication.terminate(_:)), key: "q",
                          target: quit == nil ? NSApp : target, identifier: "cam.menu.quit")
        }
    }

    /// A text-only item. macOS adds a symbol on its own to some items (a gear on Settings…); Cam menus stay text-only.
    public static func item(_ title: String, action: Selector?, key: String = "",
                            modifiers: NSEvent.ModifierFlags = .command, target: AnyObject?,
                            identifier: String? = nil, tag: Int = 0) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        item.target = target
        item.tag = tag
        if let identifier { item.setAccessibilityIdentifier(identifier) }
        if #available(macOS 27, *) { item.preferredImageVisibility = .hidden }
        return item
    }

    /// The status item's menu: Update to x.y.z… while a release waits, the app's main actions (`leading`), Settings…,
    /// the app's Activity or log (`afterSettings`), Check for Updates…, About, then Quit.
    public static func statusMenu(appName: String, availableUpdate: String?, actions: Actions,
                                  leading: [NSMenuItem] = [], afterSettings: [NSMenuItem] = []) -> NSMenu {
        let menu = NSMenu()
        if let version = availableUpdate {
            menu.addItem(item(kitTextf("Update to %@…", version), action: actions.openUpdates, target: actions.target,
                              identifier: "cam.menu.update"))
            menu.addItem(.separator())
        }
        if !leading.isEmpty {
            for entry in leading { menu.addItem(entry) }
            menu.addItem(.separator())
        }
        addShared(to: menu, appName: appName, actions: actions, afterSettings: afterSettings)
        return menu
    }

    /// Settings…, the app's items, Check for Updates…, About, separator, Quit: the status menu's tail.
    private static func addShared(to menu: NSMenu, appName: String, actions: Actions, afterSettings: [NSMenuItem]) {
        menu.addItem(item(kitText("Settings…"), action: actions.settings, key: ",", target: actions.target,
                          identifier: "cam.menu.settings"))
        for entry in afterSettings { menu.addItem(entry) }
        menu.addItem(item(kitText("Check for Updates…"), action: actions.checkForUpdates, target: actions.target,
                          identifier: "cam.menu.updates"))
        menu.addItem(item(kitTextf("About %@", appName), action: actions.about, target: actions.target,
                          identifier: "cam.menu.about"))
        menu.addItem(.separator())
        menu.addItem(actions.quitItem(appName: appName))
    }

    /// The main menu while one of the app's windows is active: the app menu in the macOS order (About, Check for
    /// Updates…, Settings…, the app's own `items`, Quit), Edit so text fields copy and paste, and Window.
    public static func mainMenu(appName: String, actions: Actions, items: [NSMenuItem] = []) -> NSMenu {
        let app = NSMenu(title: appName)
        app.addItem(item(kitTextf("About %@", appName), action: actions.about, target: actions.target,
                         identifier: "cam.menu.about"))
        app.addItem(item(kitText("Check for Updates…"), action: actions.checkForUpdates, target: actions.target,
                         identifier: "cam.menu.updates"))
        app.addItem(.separator())
        app.addItem(item(kitText("Settings…"), action: actions.settings, key: ",", target: actions.target,
                         identifier: "cam.menu.settings"))
        if !items.isEmpty {
            app.addItem(.separator())
            for entry in items { app.addItem(entry) }
        }
        app.addItem(.separator())
        app.addItem(actions.quitItem(appName: appName))
        let edit = NSMenu(title: kitText("Edit"))
        for (title, action, key) in [(kitText("Undo"), Selector(("undo:")), "z"), (kitText("Redo"), Selector(("redo:")), "z"),
                                     (kitText("Cut"), #selector(NSText.cut(_:)), "x"),
                                     (kitText("Copy"), #selector(NSText.copy(_:)), "c"),
                                     (kitText("Paste"), #selector(NSText.paste(_:)), "v"),
                                     (kitText("Select All"), #selector(NSText.selectAll(_:)), "a")] {
            let entry = NSMenuItem(title: title, action: action, keyEquivalent: key)   // nil target: the focused field
            if action == Selector(("redo:")) { entry.keyEquivalentModifierMask = [.command, .shift] }
            edit.addItem(entry)
        }
        let window = NSMenu(title: kitText("Window"))
        window.addItem(NSMenuItem(title: kitText("Close Window"), action: #selector(NSWindow.performClose(_:)),
                                  keyEquivalent: "w"))
        let root = NSMenu()
        for submenu in [app, edit, window] {
            let holder = NSMenuItem(title: submenu.title, action: nil, keyEquivalent: "")
            holder.submenu = submenu
            root.addItem(holder)
        }
        return root
    }

    /// Builds the main menu and makes it the app's, with its Window menu as the one macOS lists windows in.
    public static func installMainMenu(appName: String, actions: Actions, items: [NSMenuItem] = []) {
        let menu = mainMenu(appName: appName, actions: actions, items: items)
        NSApp.mainMenu = menu
        NSApp.windowsMenu = menu.items.last?.submenu
    }

    /// The words for the update dot, for the status item's tooltip and VoiceOver label: "update 1.2.0 available".
    public static func updateNote(_ version: String) -> String { kitTextf("update %@ available", version) }

    /// The status item symbol with a dot at its top right, cut out of the mark so it reads at menu bar size: a release
    /// waits. Still a template.
    public static func withUpdateDot(_ symbol: NSImage) -> NSImage {
        let size = symbol.size
        let image = NSImage(size: size, flipped: false) { rect in
            symbol.draw(in: rect)
            let d = size.width * 0.30, gap = size.width * 0.07
            let dot = NSRect(x: size.width - d, y: size.height - d, width: d, height: d)
            NSGraphicsContext.current?.compositingOperation = .clear
            NSBezierPath(ovalIn: dot.insetBy(dx: -gap, dy: -gap)).fill()
            NSGraphicsContext.current?.compositingOperation = .sourceOver
            NSColor.black.setFill()
            NSBezierPath(ovalIn: dot).fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = symbol.accessibilityDescription
        return image
    }

    /// A menu bar app is not active by itself, and cooperative `activate()` is refused while another app is frontmost
    /// (CamLid, macOS 26), so this asks to be frontmost. The protocol call avoids the deprecation warning.
    public static func bringToFront() {
        (NSApp as CamLegacyActivation).activate(ignoringOtherApps: true)
    }
}

@MainActor private protocol CamLegacyActivation { func activate(ignoringOtherApps: Bool) }
extension NSApplication: CamLegacyActivation {}
