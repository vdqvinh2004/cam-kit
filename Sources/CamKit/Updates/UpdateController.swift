import AppKit
import Combine

public enum UpdatePhase: String, Codable, Sendable {
    case unavailable, ready, checking, current, available, offline, error, deferred, preparing, installing
}

public struct UpdateSnapshot: Codable, Equatable, Sendable {
    public var phase: UpdatePhase
    /// A short code (`updateAvailable`, `networkUnavailable`, an app's own blocker…) that the Updates view puts in words.
    public var reason: String
    public var version: String?
    /// A release is known, but `reason` names what holds its install.
    public var waiting: Bool

    public init(phase: UpdatePhase, reason: String, version: String? = nil, waiting: Bool = false) {
        self.phase = phase; self.reason = reason; self.version = version; self.waiting = waiting
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        phase = try c.decode(UpdatePhase.self, forKey: .phase)
        reason = try c.decode(String.self, forKey: .reason)
        version = try c.decodeIfPresent(String.self, forKey: .version)
        waiting = try c.decodeIfPresent(Bool.self, forKey: .waiting) ?? false
    }
}

/// What the app says about updating right now. Each blocker is a short code the Updates view puts in words.
public struct UpdateSafety: Equatable, Sendable {
    /// What holds a check. A check changes nothing on the Mac; it only asks GitHub, so few things should hold it.
    public var checkBlocker: String?
    /// What holds an install. The release stays offered, with this reason, until it clears.
    public var installBlocker: String?
    /// The install ends something the user started, so it asks first (CamLid: a running session). It never holds it.
    public var needsConsent: Bool

    public init(checkBlocker: String? = nil, installBlocker: String? = nil, needsConsent: Bool = false) {
        self.checkBlocker = checkBlocker; self.installBlocker = installBlocker; self.needsConsent = needsConsent
    }
}

/// The check reads the app's GitHub releases and downloads nothing. An install starts only from the Update button, and
/// only after the release has been checked.
@MainActor public final class UpdateController: ObservableObject {
    @Published public private(set) var snapshot: UpdateSnapshot
    /// The once-a-day check. On by default in every Cam app (DESIGN.md › Updates); only the user's own choice turns it off.
    @Published public private(set) var automaticChecks: Bool
    public let identity: CamAppIdentity
    public let currentVersion: String
    let automaticChecksKey: String
    let lastRequestKey: String
    static let automaticInterval: TimeInterval = 24 * 60 * 60
    private let safety: @MainActor () -> UpdateSafety
    private let makeDriver: @MainActor () -> any UpdateProbeDriver
    private let installer: any UpdateInstalling
    private let defaults: any CamPreferences
    private let now: @MainActor () -> Date
    private var driver: (any UpdateProbeDriver)?
    private var timer: Timer?
    private var pendingCheck = false
    private var inFlight = false
    private var lastOutcome: UpdateProbeOutcome?
    /// The zip and checksum of the release the last check offered. Nil when the release has neither.
    private var pendingAssets: UpdateAssets?
    /// The swap script of the install in progress, so a quit that stays cancelled can stop it.
    private var launchedScriptPID: Int32?
    /// Called once the swap script is running. The caller ends what the user agreed to end, then quits the app.
    public var onInstallLaunched: (@MainActor () -> Void)?

    /// The app's controller: the bundled version, the GitHub feed, and the installer for `home` (the real home, or a QA folder).
    public convenience init(identity: CamAppIdentity, home: URL = FileManager.default.homeDirectoryForCurrentUser,
                            defaults: any CamPreferences = UserDefaults.standard,
                            safety: @escaping @MainActor () -> UpdateSafety = { UpdateSafety() }) {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        self.init(identity: identity, safety: safety,
                  makeDriver: { GitHubReleaseFeed(identity: identity, currentVersion: version) },
                  installer: UpdateInstaller(identity: identity, home: home), defaults: defaults, currentVersion: version)
    }

    public init(identity: CamAppIdentity, safety: @escaping @MainActor () -> UpdateSafety,
                makeDriver: @escaping @MainActor () -> any UpdateProbeDriver,
                installer: any UpdateInstalling = NoUpdateInstaller(),
                defaults: any CamPreferences = UserDefaults.standard, now: @escaping @MainActor () -> Date = { Date() },
                currentVersion: String = "0.0.0") {
        self.identity = identity
        self.safety = safety; self.makeDriver = makeDriver; self.installer = installer; self.defaults = defaults
        self.now = now; self.currentVersion = currentVersion
        automaticChecksKey = "\(identity.assetPrefix)AutomaticUpdateChecks"
        lastRequestKey = "\(identity.assetPrefix)LastUpdateRequest"
        snapshot = UpdateSnapshot(phase: .ready, reason: "manualCheckReady")
        automaticChecks = defaults.object(forKey: automaticChecksKey) as? Bool ?? true
        if automaticChecks { scheduleTimer() }
    }

    /// A check can be asked for unless one is running or something holds it.
    public var canCheck: Bool { !inFlight && safety().checkBlocker == nil }
    /// The Update button is offered for an available release with known assets, in a build that can install, while
    /// nothing holds it. The release itself stays shown.
    public var canInstall: Bool {
        snapshot.phase == .available && !snapshot.waiting && pendingAssets != nil && installer.canInstall
    }
    /// The install would end something the user started, so the Update button asks first.
    public var installNeedsConsent: Bool { safety().needsConsent }

    public func check() {
        pendingCheck = true
        resumeIfSafe()
    }

    /// Call when the app's state changes (CamLid: about once a second): a deferred check resumes when its blocker clears,
    /// and a release whose install was waiting is offered again.
    public func refreshSafety() {
        if !inFlight, pendingCheck { resumeIfSafe() }
        else if !inFlight, snapshot.phase == .deferred, safety().checkBlocker == nil, let lastOutcome {
            present(lastOutcome)
        } else if !inFlight, snapshot.phase == .available {
            // The reason names the install blocker that holds the release, and clears back to "updateAvailable" by itself.
            if let blocker = safety().installBlocker {
                if snapshot.reason != blocker || !snapshot.waiting {
                    snapshot = UpdateSnapshot(phase: .available, reason: blocker, version: snapshot.version, waiting: true)
                }
            } else if snapshot.waiting {
                snapshot = UpdateSnapshot(phase: .available, reason: "updateAvailable", version: snapshot.version)
            }
        }
    }

    /// A click on Update. A blocker holds it, and the release stays offered with the reason. Something the user started is
    /// ended only when they agreed (`consented`); the caller ends it right before the restart, after the download and
    /// checks have passed. Then the release is downloaded, checked, and handed to the swap script, and the app quits.
    public func installAvailable(consented: Bool = false) {
        guard canInstall, let assets = pendingAssets, let version = snapshot.version,
              let current = ReleaseVersion(currentVersion) else { return }
        if let reason = safety().installBlocker {
            snapshot = UpdateSnapshot(phase: .available, reason: reason, version: version, waiting: true); return
        }
        // Without the user's agreement nothing they started is ended, so the click does nothing.
        guard !safety().needsConsent || consented else { return }
        snapshot = UpdateSnapshot(phase: .preparing, reason: "downloadingUpdate", version: version)
        installer.install(assets, version: version, current: current) { [weak self] outcome in self?.finishInstall(outcome) }
    }

    /// The app stayed open after the swap was launched, because a quit was refused. The swap script is stopped, so the
    /// update cannot apply later without the user, and the reason is shown.
    public func installQuitWasCancelled(reason: String = "quitCancelled") {
        guard snapshot.phase == .installing, let pid = launchedScriptPID else { return }
        launchedScriptPID = nil
        installer.cancelLaunch(pid)
        snapshot = UpdateSnapshot(phase: .error, reason: reason, version: snapshot.version)
    }

    /// Off stops the hourly tick at once. A request already sent completes.
    public func setAutomaticChecks(_ on: Bool) {
        automaticChecks = on
        defaults.set(on, forKey: automaticChecksKey)
        timer?.invalidate(); timer = nil
        if on { scheduleTimer() }
    }

    /// At most one request per 24 hours, counted from the last request of any kind. A blocker waits; the next hourly
    /// tick tries again. The hourly timer calls it; public so an app's tests can drive it with a fake clock.
    public func runScheduledCheckIfDue() {
        guard automaticChecks, !inFlight else { return }
        if let last = defaults.object(forKey: lastRequestKey) as? Date, now().timeIntervalSince(last) < Self.automaticInterval {
            return
        }
        guard safety().checkBlocker == nil else { return }
        startRequest()
    }

    public var isScheduled: Bool { timer != nil }

    private func scheduleTimer() {
        let timer = Timer.scheduledTimer(withTimeInterval: 60 * 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.runScheduledCheckIfDue() }
        }
        timer.tolerance = 5 * 60
        self.timer = timer
        // A check that is already due runs soon after the setting is turned on or the app starts, not an hour later.
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 30_000_000_000)
            self?.runScheduledCheckIfDue()
        }
    }

    private func resumeIfSafe() {
        guard !inFlight else { return }
        if let reason = safety().checkBlocker {
            snapshot = UpdateSnapshot(phase: .deferred, reason: reason); return
        }
        startRequest()
    }

    private func startRequest() {
        pendingCheck = false; inFlight = true; lastOutcome = nil; pendingAssets = nil
        snapshot = UpdateSnapshot(phase: .checking, reason: "checkingReleases")
        let driver = driver ?? makeDriver(); self.driver = driver
        do {
            try driver.checkInformation { [weak self] outcome in self?.finish(outcome) }
            defaults.set(now(), forKey: lastRequestKey)
        } catch { finish(.failed) }
    }

    private func finish(_ outcome: UpdateProbeOutcome) {
        guard inFlight else { return }
        inFlight = false; lastOutcome = outcome
        // Repeated clicks during a check do not queue another network request.
        pendingCheck = false
        if let blocker = safety().checkBlocker { snapshot = UpdateSnapshot(phase: .deferred, reason: blocker) }
        else { present(outcome) }
    }

    private func finishInstall(_ outcome: UpdateInstallOutcome) {
        switch outcome {
        case .launched(let pid):
            launchedScriptPID = pid
            snapshot = UpdateSnapshot(phase: .installing, reason: "installingUpdate", version: snapshot.version)
            onInstallLaunched?()
        case .failed(let reason):
            pendingAssets = nil
            snapshot = UpdateSnapshot(phase: .error, reason: reason, version: snapshot.version)
        }
    }

    private func present(_ outcome: UpdateProbeOutcome) {
        switch outcome {
        case .current: snapshot = UpdateSnapshot(phase: .current, reason: "latestCompatibleVersion")
        case .available(let version, let assets):
            pendingAssets = assets
            // The release is shown at once. A blocker is named in the reason until it clears.
            let blocker = safety().installBlocker
            snapshot = UpdateSnapshot(phase: .available, reason: blocker ?? "updateAvailable",
                                      version: String(version.prefix(80)), waiting: blocker != nil)
        case .noCompatibleUpdate: snapshot = UpdateSnapshot(phase: .unavailable, reason: "noCompatibleUpdate")
        case .offline: snapshot = UpdateSnapshot(phase: .offline, reason: "networkUnavailable")
        case .failed: snapshot = UpdateSnapshot(phase: .error, reason: "updateCheckFailed")
        }
    }
}
