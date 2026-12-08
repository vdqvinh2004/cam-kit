import Foundation

public enum UpdateProbeOutcome: Equatable, Sendable {
    case current, available(String, UpdateAssets?), noCompatibleUpdate, offline, failed
}

/// Where a check asks for the newest release. A protocol, so tests and QA can use a fixed answer.
@MainActor public protocol UpdateProbeDriver: AnyObject {
    func checkInformation(completion: @escaping @MainActor (UpdateProbeOutcome) -> Void) throws
}

/// Asks GitHub's public API for the newest published release, only when a check runs. Read-only: no account, no cookies,
/// no system profile, nothing downloaded or installed. Pre-releases count (`/releases/latest` hides them).
@MainActor public final class GitHubReleaseFeed: UpdateProbeDriver {
    nonisolated private static let maximumResponseBytes = 256 * 1024
    private let identity: CamAppIdentity
    private let currentVersion: String
    private var task: Task<Void, Never>?

    public init(identity: CamAppIdentity, currentVersion: String) {
        self.identity = identity
        self.currentVersion = currentVersion
    }

    public func checkInformation(completion: @escaping @MainActor (UpdateProbeOutcome) -> Void) throws {
        guard let current = ReleaseVersion(currentVersion) else { throw CocoaError(.featureUnsupported) }
        task?.cancel()
        let identity = identity, version = currentVersion
        task = Task { @MainActor in
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = 10
            configuration.httpCookieStorage = nil
            configuration.urlCredentialStorage = nil
            var request = URLRequest(url: identity.releasesAPI)
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            request.setValue("\(identity.assetPrefix)/\(version)", forHTTPHeaderField: "User-Agent")
            do {
                let (data, response) = try await URLSession(configuration: configuration).data(for: request)
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                completion(Self.outcome(status: status, body: data, current: current, identity: identity))
            } catch let error as URLError where Self.isOffline(error) {
                completion(.offline)
            } catch {
                if !Task.isCancelled { completion(.failed) }
            }
        }
    }

    /// Pure: the newest non-draft release with a version tag, compared with the installed version.
    nonisolated public static func outcome(status: Int, body: Data, current: ReleaseVersion,
                                           identity: CamAppIdentity) -> UpdateProbeOutcome {
        if status == 404 { return .noCompatibleUpdate }   // no release published yet
        guard status == 200, body.count <= maximumResponseBytes,
              let releases = try? JSONSerialization.jsonObject(with: body) as? [[String: Any]] else { return .failed }
        for release in releases where release["draft"] as? Bool != true {
            guard let tag = release["tag_name"] as? String, let version = ReleaseVersion(tag) else { continue }
            let number = String(tag.drop { $0 == "v" })
            return version > current ? .available(number, assets(of: release, version: number, identity: identity)) : .current
        }
        return .noCompatibleUpdate
    }

    /// The zip and its checksum of one release, and only when both are on github.com over HTTPS. Otherwise nil, and the
    /// app offers the Releases page only.
    nonisolated public static func assets(of release: [String: Any], version: String,
                                          identity: CamAppIdentity) -> UpdateAssets? {
        let zipName = identity.zipName(version: version)
        let items = release["assets"] as? [[String: Any]] ?? []
        func url(_ name: String) -> URL? {
            guard let text = items.first(where: { $0["name"] as? String == name })?["browser_download_url"] as? String,
                  let url = URL(string: text), url.scheme == "https", url.host == "github.com" else { return nil }
            return url
        }
        guard let zip = url(zipName), let checksum = url(zipName + ".sha256") else { return nil }
        return UpdateAssets(zipURL: zip, checksumURL: checksum)
    }

    nonisolated public static func isOffline(_ error: URLError) -> Bool {
        [.notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost, .timedOut,
         .dnsLookupFailed].contains(error.code)
    }
}
