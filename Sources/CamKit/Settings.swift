import AppKit
import SwiftUI

/// The Settings window every Cam app shows: a preference toolbar over panes of the same size and layout.
public enum CamSettings {
    public static let windowSize = NSSize(width: 580, height: 700)
    /// The smallest size where every pane still lays out.
    public static let minimumSize = NSSize(width: 500, height: 360)
}

/// The Settings window every Cam app uses (DESIGN.md › App structure): one hosting view that switches panes under a preference
/// `NSToolbar` with an icon and a label per pane. Not an `NSTabViewController`: it draws panes on another background
/// and the grouped sections lose their fill. The window title is the pane name; minimise and zoom are off.
@MainActor public final class CamSettingsWindow: NSObject, NSToolbarDelegate, NSWindowDelegate {
    public struct Pane {
        public let id: String
        public let symbol: String
        public let title: () -> String
        /// `title` is read again after a language change.
        public init(id: String, symbol: String, title: @escaping () -> String) {
            self.id = id; self.symbol = symbol; self.title = title
        }
    }

    public let window: NSWindow
    public var selectedID: String { selection.id }
    /// Called with the shown pane when the window closes, so the app can keep it for next time.
    public var onClose: ((String) -> Void)?
    /// Called with the pane the person picked in the toolbar, after the window shows it.
    public var onSelect: ((String) -> Void)?
    /// Asked before the window closes; false keeps it open (CamLid: edits still being applied).
    public var shouldClose: (() -> Bool)?
    private let panes: [Pane]
    private let selection: CamSettingsSelection

    /// `name` keys the toolbar and the saved window frame. `content` draws the pane for an id, usually in a
    /// `CamSettingsPane`.
    public init<Content: View>(name: String, panes: [Pane], selected: String,
                               @ViewBuilder content: @escaping (String) -> Content) {
        self.panes = panes
        selection = CamSettingsSelection(id: panes.contains { $0.id == selected } ? selected : panes[0].id)
        let host = NSHostingController(rootView: CamSettingsRoot(selection: selection, content: content))
        host.sizingOptions = []
        window = NSWindow(contentViewController: host)
        super.init()
        window.isReleasedWhenClosed = false
        window.contentMinSize = CamSettings.minimumSize
        window.setContentSize(CamSettings.windowSize)
        window.center()
        window.setFrameAutosaveName(name + ".Settings")   // restores the size and position the person left
        window.delegate = self
        let toolbar = NSToolbar(identifier: name + ".Settings")
        toolbar.delegate = self
        toolbar.displayMode = .iconAndLabel
        toolbar.allowsUserCustomization = false
        window.toolbar = toolbar
        window.toolbarStyle = .preference
        window.standardWindowButton(.miniaturizeButton)?.isEnabled = false
        window.standardWindowButton(.zoomButton)?.isEnabled = false
        select(selection.id)
    }

    /// Shows `id` (or keeps the current pane); the window title follows the pane, as in macOS settings windows.
    public func select(_ id: String) {
        guard let pane = panes.first(where: { $0.id == id }) else { return }
        selection.id = id
        window.toolbar?.selectedItemIdentifier = NSToolbarItem.Identifier(id)
        window.title = pane.title()
    }

    /// Labels are set when an item is created, so a language change sets them again.
    public func refreshLabels() {
        for item in window.toolbar?.items ?? [] {
            guard let pane = panes.first(where: { $0.id == item.itemIdentifier.rawValue }) else { continue }
            item.label = pane.title()
            item.toolTip = kitTextf("%@ settings", pane.title())
        }
        select(selection.id)
    }

    public func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        panes.map { NSToolbarItem.Identifier($0.id) }
    }
    public func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }
    public func toolbarSelectableItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }
    public func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier,
                        willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        guard let pane = panes.first(where: { $0.id == identifier.rawValue }) else { return nil }
        let item = NSToolbarItem(itemIdentifier: identifier)
        item.label = pane.title()
        item.toolTip = kitTextf("%@ settings", pane.title())
        item.image = NSImage(systemSymbolName: pane.symbol, accessibilityDescription: pane.title())
        item.target = self
        item.action = #selector(selectPane(_:))
        return item
    }
    @objc private func selectPane(_ sender: NSToolbarItem) {
        select(sender.itemIdentifier.rawValue)
        onSelect?(selection.id)
    }

    public func windowShouldClose(_ sender: NSWindow) -> Bool { shouldClose?() ?? true }
    public func windowWillClose(_ notification: Notification) { onClose?(selection.id) }
}

@Observable @MainActor final class CamSettingsSelection {
    var id: String
    init(id: String) { self.id = id }
}

struct CamSettingsRoot<Content: View>: View {
    let selection: CamSettingsSelection
    let content: (String) -> Content
    var body: some View { content(selection.id) }
}

/// One Settings pane: a grouped Form in a scroll view, so every Cam app draws its panes the same way. `footer` stays
/// below the scroll view, outside the Form (CamLid: an edit that could not be applied).
public struct CamSettingsPane<Content: View, Footer: View>: View {
    private let content: Content
    private let footer: Footer

    public init(@ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) {
        self.content = content(); self.footer = footer()
    }

    public var body: some View {
        VStack(spacing: 0) {
            ScrollView { Form { content }.formStyle(.grouped).padding(.horizontal, 8) }
                .accessibilityIdentifier("cam.settings.scroll")
            footer
        }
        .frame(minWidth: CamSettings.minimumSize.width, maxWidth: .infinity,
               minHeight: CamSettings.minimumSize.height, maxHeight: .infinity, alignment: .topLeading)
    }
}

extension CamSettingsPane where Footer == EmptyView {
    public init(@ViewBuilder content: () -> Content) { self.init(content: content) { EmptyView() } }
}

/// An app whose menu bar icon can be hidden: the Show in menu bar toggle, and Quit in Settings, the one place left to
/// quit from once the icon (and its menu's Quit) is gone. A document app uses its standard app menu to quit.
public struct CamMenuBarChoice {
    public let appName: String
    public let shown: Binding<Bool>
    /// One line on what stops when the app is not running.
    public let quitNote: String
    public let quit: () -> Void

    public init(appName: String, shown: Binding<Bool>, quitNote: String, quit: @escaping () -> Void) {
        self.appName = appName
        self.shown = shown
        self.quitNote = quitNote
        self.quit = quit
    }
}

/// Settings › General › App: language and launch at login. A menu bar app can also offer Show in menu bar (off hides
/// the icon; reopening shows Settings) followed by Quit. Omit `showInMenuBar` for a document app.
/// `status` holds the app's own login item notes.
public struct CamAppSection<Status: View>: View {
    @Binding private var language: CamLanguageChoice
    @Binding private var launchAtLogin: Bool
    private let launchHelp: String
    private let menuBar: CamMenuBarChoice?
    private let status: Status

    public init(language: Binding<CamLanguageChoice>, launchAtLogin: Binding<Bool>, launchHelp: String,
                showInMenuBar: CamMenuBarChoice? = nil,
                @ViewBuilder status: () -> Status = { EmptyView() }) {
        _language = language
        _launchAtLogin = launchAtLogin
        self.launchHelp = launchHelp
        menuBar = showInMenuBar
        self.status = status()
    }

    /// Quit follows the icon: with it hidden, Settings is the only place left to quit from.
    var offersQuit: Bool { menuBar != nil }

    public var body: some View {
        Section {
            Picker(kitText("Language"), selection: $language) {
                Text(kitText("System")).tag(CamLanguageChoice.system)
                Text(verbatim: "English").tag(CamLanguageChoice.english)
                Text(verbatim: "Tiếng Việt").tag(CamLanguageChoice.vietnamese)
            }
            .help(kitText("Applies right away. System follows the macOS language."))
            .accessibilityIdentifier("cam.settings.language")
            Toggle(kitText("Launch at login"), isOn: $launchAtLogin)
                .help(launchHelp)
                .accessibilityLabel(kitText("Launch at login"))
                .accessibilityIdentifier("cam.settings.launchAtLogin")
            status
            if let menuBar {
                Toggle(kitText("Show in menu bar"), isOn: menuBar.shown)
                    .help(kitTextf("Off hides the %@ icon. The app keeps running.", menuBar.appName))
                    .accessibilityLabel(kitText("Show in menu bar"))
                    .accessibilityIdentifier("cam.settings.showInMenuBar")
                if !menuBar.shown.wrappedValue {
                    Text(kitTextf("To open %@, open it again from Spotlight or Finder.", menuBar.appName))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        } header: {
            Text(kitText("App"))
        }
        if offersQuit, let menuBar {
            Section {
                Button(kitTextf("Quit %@", menuBar.appName), action: menuBar.quit)
                    .accessibilityIdentifier("cam.settings.quit")
            } footer: {
                Text(menuBar.quitNote)
            }
        }
    }
}

/// Settings › Updates: the app's update status (usually `CamUpdatesView`), the installed version and the daily check.
public struct CamUpdatesSettings<Status: View>: View {
    @Binding private var automaticChecks: Bool
    private let installedVersion: String
    private let status: Status

    public init(automaticChecks: Binding<Bool>, installedVersion: String = CamUpdatesView.bundleVersion,
                @ViewBuilder status: () -> Status) {
        _automaticChecks = automaticChecks
        self.installedVersion = installedVersion
        self.status = status()
    }

    public var body: some View {
        Section {
            status.padding(.vertical, 4)
        }
        Section {
            LabeledContent(kitText("Installed version"), value: installedVersion)
                .accessibilityIdentifier("cam.settings.installedVersion")
            Toggle(kitText("Check for new releases once a day"), isOn: $automaticChecks)
                .help(kitText("Ask GitHub once a day whether a newer release exists"))
                .accessibilityLabel(kitText("Check for new releases once a day"))
                .accessibilityIdentifier("cam.settings.updateChecks")
        } footer: {
            Text(kitText("Checks ask GitHub only when you click Check for Updates, or once a day if the daily check is on. They send no account, no cookies and no system profile. Downloads start only when you click Update."))
        }
    }
}
