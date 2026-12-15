import AppKit

/// The menus of a Cam menu bar app (DESIGN.md › App structure), so every app lists the same items in the same order
/// and words: the status item's menu, the main menu shown while one of its windows is active, and the update dot.
@MainActor public enum CamMenus {
    /// The app's handlers for the shared items. `openUpdates` shows Settings › Updates, where the Update button is.
    public struct Actions {
        public let target: AnyObject
        public let settings: Selector
        public let checkForUpdates: Selector
        public let about: Selector
        public let openUpdates: Selector

        public init(target: AnyObject, settings: Selector, checkForUpdates: Selector, about: Selector,
                    openUpdates: Selector) {
            self.target = target
            self.settings = settings
            self.checkForUpdates = checkForUpdates
            self.about = about
            self.openUpdates = openUpdates
        }
    }

    /// A text-only item. macOS adds a symbol on its own to some items (a gear on Settings…); Cam menus stay text-only.
    public static func item(_ title: String, action: Selector?, key: String = "",
                            modifiers: NSEvent.ModifierFlags = .command, target: AnyObject?) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        item.target = target
        if #available(macOS 27, *) { item.preferredImageVisibility = .hidden }
        return item
    }

    /// The status item's menu: Update to x.y.z… while a release waits, the app's main actions (`leading`), Settings…,
    /// the app's Activity or log (`afterSettings`), Check for Updates…, About, then Quit.
    public static func statusMenu(appName: String, availableUpdate: String?, actions: Actions,
                                  leading: [NSMenuItem] = [], afterSettings: [NSMenuItem] = []) -> NSMenu {
        let menu = NSMenu()
        if let version = availableUpdate {
            menu.addItem(item(kitTextf("Update to %@…", version), action: actions.openUpdates, target: actions.target))
            menu.addItem(.separator())
        }
        if !leading.isEmpty {
            for entry in leading { menu.addItem(entry) }
            menu.addItem(.separator())
        }
        menu.addItem(item(kitText("Settings…"), action: actions.settings, key: ",", target: actions.target))
        for entry in afterSettings { menu.addItem(entry) }
        menu.addItem(item(kitText("Check for Updates…"), action: actions.checkForUpdates, target: actions.target))
        menu.addItem(item(kitTextf("About %@", appName), action: actions.about, target: actions.target))
        menu.addItem(.separator())
        menu.addItem(item(kitTextf("Quit %@", appName), action: #selector(NSApplication.terminate(_:)), key: "q",
                          target: NSApp))
        return menu
    }

    /// The main menu while one of the app's windows is active: the app menu (About, Check for Updates…, Settings…,
    /// Quit), Edit so text fields copy and paste, and Window.
    public static func mainMenu(appName: String, actions: Actions) -> NSMenu {
        let app = NSMenu(title: appName)
        app.addItem(item(kitTextf("About %@", appName), action: actions.about, target: actions.target))
        app.addItem(item(kitText("Check for Updates…"), action: actions.checkForUpdates, target: actions.target))
        app.addItem(.separator())
        app.addItem(item(kitText("Settings…"), action: actions.settings, key: ",", target: actions.target))
        app.addItem(.separator())
        app.addItem(item(kitTextf("Quit %@", appName), action: #selector(NSApplication.terminate(_:)), key: "q",
                         target: NSApp))
        let edit = NSMenu(title: kitText("Edit"))
        for (title, action, key) in [(kitText("Undo"), Selector(("undo:")), "z"), (kitText("Redo"), Selector(("redo:")), "Z"),
                                     (kitText("Cut"), #selector(NSText.cut(_:)), "x"),
                                     (kitText("Copy"), #selector(NSText.copy(_:)), "c"),
                                     (kitText("Paste"), #selector(NSText.paste(_:)), "v"),
                                     (kitText("Select All"), #selector(NSText.selectAll(_:)), "a")] {
            edit.addItem(NSMenuItem(title: title, action: action, keyEquivalent: key))   // nil target: the focused field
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
