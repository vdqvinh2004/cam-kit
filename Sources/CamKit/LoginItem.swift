import AppKit
import Observation
import ServiceManagement
import SwiftUI

/// Launch at login for every Cam app: the state is always what macOS reports, never a stored
/// wish. A change that fails shows `error` until the next refresh.
@MainActor @Observable public final class CamLoginItem {
    public enum State: String, CaseIterable, Sendable {
        case enabled, requiresApproval, notRegistered, notFound, error
    }

    public private(set) var state: State = .notRegistered
    @ObservationIgnored private let readStatus: () -> State
    @ObservationIgnored private let register: () throws -> Void
    @ObservationIgnored private let unregister: () throws -> Void

    /// The closures replace `SMAppService.mainApp` in tests. An app run outside its `.app` bundle reads `notFound` and
    /// refuses changes, as macOS would register the wrong thing.
    public init(status: (() -> State)? = nil, register: (() throws -> Void)? = nil,
                unregister: (() throws -> Void)? = nil) {
        readStatus = status ?? {
            guard Bundle.main.bundleURL.pathExtension == "app" else { return .notFound }
            switch SMAppService.mainApp.status {
            case .enabled: return .enabled
            case .requiresApproval: return .requiresApproval
            case .notRegistered: return .notRegistered
            case .notFound: return .notFound
            @unknown default: return .error
            }
        }
        self.register = register ?? {
            guard Bundle.main.bundleURL.pathExtension == "app" else { throw CamLoginItemError.unbundled }
            try SMAppService.mainApp.register()
        }
        self.unregister = unregister ?? {
            guard Bundle.main.bundleURL.pathExtension == "app" else { throw CamLoginItemError.unbundled }
            try SMAppService.mainApp.unregister()
        }
        refresh()
    }

    /// On once registered, also while macOS still waits for the person's approval.
    public var isOn: Bool { state == .enabled || state == .requiresApproval }

    public func refresh() { state = readStatus() }

    public func set(_ on: Bool) {
        do {
            if on { try register() } else { try unregister() }
            refresh()
        } catch {
            state = .error
        }
    }

    /// The line Settings shows under the toggle, or nil when the toggle says it all.
    public var note: String? { Self.note(for: state) }

    /// Whether the note comes with a button to System Settings › General › Login Items.
    public var offersSettings: Bool { Self.offersSettings(for: state) }

    /// The note for a state, for an app whose Settings run in another process (CamLid) and get only the state.
    public static func note(for state: State) -> String? {
        switch state {
        case .enabled, .notRegistered: nil
        case .requiresApproval: kitText("Approval required in System Settings › General › Login Items.")
        case .notFound: kitText("macOS can’t find this app for login startup. Install a signed build and retry.")
        case .error: kitText("Couldn’t update login startup. Check Login Items in System Settings and retry.")
        }
    }

    public static func offersSettings(for state: State) -> Bool { state == .requiresApproval || state == .error }
}

private enum CamLoginItemError: Error { case unbundled }

/// The login item's note (and the way to Login Items) under the Launch at login toggle, then the app's own lines. It
/// reads macOS again when it appears and when the app becomes active, so an approval given in System Settings shows.
public struct CamLoginItemStatus<Extra: View>: View {
    private let item: CamLoginItem
    private let extra: Extra

    public init(item: CamLoginItem, @ViewBuilder extra: () -> Extra = { EmptyView() }) {
        self.item = item
        self.extra = extra()
    }

    public var body: some View {
        Group {
            CamLoginItemNote(state: item.state)
            extra
        }
        .onAppear { item.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            item.refresh()
        }
    }
}

/// The note for a login item state and, when it helps, the button to Login Items. `CamLoginItemStatus` shows it; an
/// app whose Settings get only the state from another process (CamLid) shows it directly.
public struct CamLoginItemNote: View {
    private let state: CamLoginItem.State

    public init(state: CamLoginItem.State) { self.state = state }

    public var body: some View {
        if let note = CamLoginItem.note(for: state) {
            Text(note).font(.caption).foregroundStyle(.secondary)
                .accessibilityIdentifier("cam.settings.launchAtLoginNote")
        }
        if CamLoginItem.offersSettings(for: state) {
            Button(kitText("Open Login Items")) { SMAppService.openSystemSettingsLoginItems() }
                .accessibilityIdentifier("cam.settings.openLoginItems")
        }
    }
}

extension CamAppSection {
    /// General › App with launch at login read from macOS through `loginItem`; `status` adds the app's own lines.
    public init<Extra: View>(language: Binding<CamLanguageChoice>, loginItem: CamLoginItem, launchHelp: String,
                             showInMenuBar: CamMenuBarChoice? = nil,
                             @ViewBuilder status: () -> Extra) where Status == CamLoginItemStatus<Extra> {
        self.init(language: language, launchAtLogin: Binding(get: { loginItem.isOn }, set: { loginItem.set($0) }),
                  launchHelp: launchHelp, showInMenuBar: showInMenuBar) {
            CamLoginItemStatus(item: loginItem, extra: status)
        }
    }

    /// General › App with launch at login read from macOS through `loginItem`.
    public init(language: Binding<CamLanguageChoice>, loginItem: CamLoginItem, launchHelp: String,
                showInMenuBar: CamMenuBarChoice? = nil) where Status == CamLoginItemStatus<EmptyView> {
        self.init(language: language, loginItem: loginItem, launchHelp: launchHelp, showInMenuBar: showInMenuBar) {
            EmptyView()
        }
    }
}
