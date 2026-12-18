import SwiftUI

/// The words an install needs when it ends something the user started (CamLid: a running session).
public struct UpdateConsent: Sendable {
    /// The alert title, with `%@` for the version.
    public var title: String
    public var message: String
    public var button: String
    /// A sentence added to the Updates text while the release can be installed.
    public var note: String
    /// The Update button's help.
    public var help: String

    public init(title: String, message: String, button: String, note: String, help: String) {
        self.title = title; self.message = message; self.button = button; self.note = note; self.help = help
    }
}

/// Settings › Updates in every Cam app. It says what the app found and what happens next, and offers the one action that
/// fits: Update when the install can run (asking first when it ends something), the same button disabled with its reason
/// while a blocker holds it, and Check for Updates whenever a check can be asked for. Values in, actions out, so a UI in
/// another process can draw it from a snapshot.
public struct CamUpdatesView: View {
    let identity: CamAppIdentity
    let snapshot: UpdateSnapshot
    let canCheck: Bool
    let canInstall: Bool
    let needsConsent: Bool
    let consent: UpdateConsent?
    let installedVersion: String
    /// The app's words for its own reason codes; `waiting` is true for a release whose install is held.
    let describe: (_ reason: String, _ waiting: Bool) -> String?
    /// Help for a disabled Check button.
    let checkBlockedHelp: String?
    let onCheck: () -> Void
    /// Called with `true` when the user agreed to what the install ends.
    let onInstall: (Bool) -> Void
    /// The app runs from macOS's read-only copy of a download it was opened from before it was moved (App Translocation).
    let translocated: Bool
    @State private var confirmingInstall = false

    public init(identity: CamAppIdentity, snapshot: UpdateSnapshot, canCheck: Bool, canInstall: Bool = false,
                needsConsent: Bool = false, consent: UpdateConsent? = nil,
                installedVersion: String = CamUpdatesView.bundleVersion,
                describe: @escaping (_ reason: String, _ waiting: Bool) -> String? = { _, _ in nil },
                checkBlockedHelp: String? = nil, onCheck: @escaping () -> Void, onInstall: @escaping (Bool) -> Void = { _ in },
                translocated: Bool = CamUpdatesView.isTranslocated()) {
        self.identity = identity; self.snapshot = snapshot; self.canCheck = canCheck; self.canInstall = canInstall
        self.needsConsent = needsConsent && consent != nil; self.consent = consent; self.installedVersion = installedVersion
        self.describe = describe; self.checkBlockedHelp = checkBlockedHelp; self.onCheck = onCheck; self.onInstall = onInstall
        self.translocated = translocated
    }

    /// macOS runs an app opened straight from Downloads from a read-only copy under this folder, which no update can replace.
    nonisolated public static func isTranslocated(_ path: String = Bundle.main.bundlePath) -> Bool {
        path.contains("/AppTranslocation/")
    }

    public static var bundleVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    }

    private var name: String { identity.name }
    private var availableVersion: String { snapshot.version ?? "" }
    private var isBusy: Bool { [.checking, .preparing, .installing].contains(snapshot.phase) }
    /// A release is known, but a blocker holds its install. Update stays visible, disabled, with the reason.
    public var isWaitingToInstall: Bool { snapshot.phase == .available && snapshot.waiting }
    /// Update is shown when the install can run now, or when it only waits for a blocker to clear.
    public var showsUpdateButton: Bool { snapshot.phase == .available && (canInstall || isWaitingToInstall) }
    private var ids: String { identity.assetPrefix.lowercased() + ".updates" }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            Text(detail).fixedSize(horizontal: false, vertical: true)
            if isBusy {
                // The body already says what is happening; the spinner only needs a label for VoiceOver.
                ProgressView().controlSize(.small).accessibilityLabel(busyText)
            } else {
                buttons
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier(ids + ".window")
        .alert(alertTitle, isPresented: $confirmingInstall) {
            if needsConsent, let consent {
                Button(consent.button) { onInstall(true) }
            } else {
                Button(kitText("Install and Restart")) { onInstall(false) }
            }
            Button(kitText("Cancel"), role: .cancel) {}
        } message: {
            Text(alertMessage)
        }
    }

    private var alertTitle: String {
        if needsConsent, let consent { return String(format: consent.title, availableVersion) }
        return kitTextf("Install %@ %@?", name, availableVersion)
    }

    private var alertMessage: String {
        if needsConsent, let consent { return consent.message }
        return kitTextf("%@ downloads the release from GitHub, checks its checksum and its signature, replaces the app and starts the new version. Your settings are kept. If a check fails, nothing is changed.", name)
    }

    private var header: some View {
        // The title stays in the primary colour; the tone colours only the symbol, which VoiceOver does not need to read.
        Label {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
        } icon: {
            Image(systemName: symbol).foregroundStyle(tone.foreground).accessibilityHidden(true)
        }
    }

    private var buttons: some View {
        HStack(spacing: 8) {
            Spacer()
            if snapshot.phase == .available {
                Button(kitText("Open Releases")) { NSWorkspace.shared.open(identity.releasesPage) }
                    .help(kitText("Opens the project's GitHub releases page in your browser"))
                    .accessibilityIdentifier(ids + ".open")
            }
            Button(kitText("Check for Updates"), action: onCheck)
                .disabled(!canCheck)
                .help(canCheck ? kitText("Ask GitHub for the newest release") : (checkBlockedHelp ?? detail))
                .accessibilityIdentifier(ids + ".check")
            if showsUpdateButton {
                Button(kitTextf("Update to %@", availableVersion)) { confirmingInstall = true }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canInstall)
                    .help(canInstall ? installHelp : detail)
                    .accessibilityHint(canInstall ? "" : detail)
                    .accessibilityIdentifier(ids + ".install")
            }
        }
    }

    private var installHelp: String {
        if needsConsent, let consent { return consent.help }
        return kitTextf("Downloads the release, checks it, then replaces %@ and restarts", name)
    }

    private var busyText: String {
        switch snapshot.phase {
        case .preparing: kitText("Downloading and checking the update…")
        case .installing: kitText("Installing and restarting…")
        default: kitText("Checking update information…")
        }
    }

    private var symbol: String {
        switch snapshot.phase {
        case .unavailable, .ready, .preparing: "arrow.down.circle"
        case .checking, .installing: "arrow.triangle.2.circlepath"
        case .current: "checkmark.circle.fill"
        case .available: isWaitingToInstall ? "clock.fill" : "arrow.down.circle.fill"
        case .offline: "wifi.slash"
        case .error: "exclamationmark.triangle.fill"
        case .deferred: "clock.fill"
        }
    }

    private var tone: CamTone {
        switch snapshot.phase {
        case .current: .success
        case .available: isWaitingToInstall ? .neutral : .accent
        case .offline, .error, .deferred: .warning
        default: .neutral
        }
    }

    public var title: String {
        switch snapshot.phase {
        case .unavailable: kitText("Updates unavailable")
        case .ready: kitText("Ready to check")
        case .checking: kitText("Checking for updates…")
        case .current: kitText("You’re up to date")
        case .available: kitText("Update available")
        case .offline: kitText("Network unavailable")
        case .error: snapshot.reason == "updateCheckFailed" ? kitText("Couldn’t check for updates") : kitText("Couldn’t install the update")
        case .deferred: kitText("Update check deferred")
        case .preparing: kitText("Preparing the update…")
        case .installing: kitText("Installing the update…")
        }
    }

    /// The body text: one or two sentences the user can act on, for every state.
    public var detail: String {
        snapshot.phase == .available ? availableDetail : checkDetail
    }

    /// A release is known: say which version, what holds the install, or what the Update button does.
    private var availableDetail: String {
        let found = kitTextf("Version %@ is available; you have %@.", availableVersion, installedVersion)
        if isWaitingToInstall { return found + " " + (describe(snapshot.reason, true) ?? kitText("Installing waits until this clears.")) }
        guard canInstall else {
            if translocated {
                return kitTextf("%@ %@ is running from a temporary copy macOS made of the download. Quit it, drag it into Applications, open it from there, then click Update.", found, name)
            }
            return kitTextf("%@ Download it from the releases page and replace the app.", found)
        }
        if needsConsent, let consent { return found + " " + consent.note }
        return kitTextf("%@ Click Update to download, check and install it. %@ restarts when the install is done.", found, name)
    }

    private var checkDetail: String {
        if let own = describe(snapshot.reason, false) { return own }
        switch snapshot.reason {
        case "noCompatibleUpdate": return kitText("No published release was found. This doesn’t confirm that your version is the latest.")
        case "networkUnavailable": return kitText("Reconnect to the internet, then try again. Your installed version hasn’t changed.")
        case "updateCheckFailed": return kitText("The check didn’t complete. Your installed version hasn’t changed. Try again later.")
        case "quitCancelled": return kitTextf("%@ stayed open, so the update did not start. Check for updates and click Update again.", name)
        case "latestCompatibleVersion": return kitTextf("%@ %@ is the newest published version.", name, installedVersion)
        case "checkingReleases": return kitText("Asking GitHub for the newest release. Nothing is downloaded or installed.")
        case "downloadingUpdate": return kitTextf("Downloading the release from GitHub. %@ checks it before it replaces the app.", name)
        case "installingUpdate": return kitTextf("%@ restarts with the new version.", name)
        case "updateNotWritable": return kitTextf("%@ can’t replace the app in its folder. Download the release from the releases page instead.", name)
        case "updateChecksumMismatch": return kitText("The download didn’t match its published checksum. Nothing was changed.")
        case "updateSignerMismatch", "updateSignatureInvalid", "updateIdentifierMismatch", "updateVersionMismatch",
             "updateNotNewer", "updateBundleMissing", "updateUnpackFailed", "updateChecksumUnreadable", "updateDownloadFailed",
             "updateStagingFailed", "updateLaunchFailed":
            return kitText("The update was not installed, and the app was not changed. Try again later, or download the release from the releases page.")
        default: return kitText("Ask GitHub for the newest published release. Nothing is downloaded or installed.")
        }
    }
}
