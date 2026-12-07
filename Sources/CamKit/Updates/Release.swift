import CryptoKit
import Foundation

/// Who is updating: the names, identifier and GitHub repository of one Cam app.
public struct CamAppIdentity: Equatable, Sendable {
    /// The name shown in text, such as "CamLid" or "cam-face".
    public let name: String
    /// The app bundle's file name, such as "CamLid.app".
    public let bundleName: String
    public let bundleIdentifier: String
    /// `owner/repository` on github.com.
    public let repository: String
    /// The start of release file names and preference keys, such as "CamLid" for `CamLid-0.6.4-macos-arm64.zip`.
    public let assetPrefix: String
    /// The folder name under Caches and Application Support.
    public let folderName: String

    public init(name: String, bundleName: String, bundleIdentifier: String, repository: String, assetPrefix: String,
                folderName: String) {
        self.name = name; self.bundleName = bundleName; self.bundleIdentifier = bundleIdentifier
        self.repository = repository; self.assetPrefix = assetPrefix; self.folderName = folderName
    }

    public var repositoryURL: URL { URL(string: "https://github.com/\(repository)")! }
    public var releasesPage: URL { URL(string: "https://github.com/\(repository)/releases")! }
    public var releasesAPI: URL { URL(string: "https://api.github.com/repos/\(repository)/releases?per_page=5")! }
    public func zipName(version: String) -> String { "\(assetPrefix)-\(version)-macos-arm64.zip" }
}

/// A release tag such as "v0.1.0" read as numbers. Anything else (a pre-release suffix, a date) is not a version.
public struct ReleaseVersion: Comparable, Equatable, Sendable {
    public let parts: [Int]

    public init?(_ text: String) {
        var rest = Substring(text)
        if rest.hasPrefix("v") { rest = rest.dropFirst() }
        let pieces = rest.split(separator: ".", omittingEmptySubsequences: false)
        guard (2...4).contains(pieces.count) else { return nil }
        var numbers: [Int] = []
        for piece in pieces {
            guard !piece.isEmpty, piece.count <= 6, piece.allSatisfy({ $0 >= "0" && $0 <= "9" }),
                  let number = Int(piece) else { return nil }
            numbers.append(number)
        }
        parts = numbers
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        let count = max(lhs.parts.count, rhs.parts.count)
        for index in 0..<count {
            let a = index < lhs.parts.count ? lhs.parts[index] : 0, b = index < rhs.parts.count ? rhs.parts[index] : 0
            if a != b { return a < b }
        }
        return false
    }
    public static func == (lhs: Self, rhs: Self) -> Bool { !(lhs < rhs) && !(rhs < lhs) }
}

/// The zip and its checksum of one release, both from GitHub.
public struct UpdateAssets: Equatable, Sendable {
    public let zipURL: URL
    public let checksumURL: URL
    public init(zipURL: URL, checksumURL: URL) {
        self.zipURL = zipURL
        self.checksumURL = checksumURL
    }
}

/// Runs a tool and returns its exit status and combined output. A protocol, so checks can be tested without the tools.
public protocol CamCommandRunning: Sendable {
    func run(_ executable: String, _ arguments: [String]) -> (status: Int32, output: String)
}

public struct CamProcessRunner: CamCommandRunning {
    public init() {}
    public func run(_ executable: String, _ arguments: [String]) -> (status: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do { try process.run() } catch { return (-1, "") }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }
}

/// The signer of a bundle, read from its designated requirement.
public enum CodeSignature {
    /// SHA-1 of the leaf certificate named in a designated requirement, `… certificate leaf = H"<40 lowercase hex>"`.
    /// Nil for an ad-hoc signature, which names no certificate.
    public static func leaf(inDesignatedRequirement text: String) -> String? {
        guard let range = text.range(of: "certificate leaf = H\"") else { return nil }
        let rest = text[range.upperBound...]
        guard let end = rest.firstIndex(of: "\"") else { return nil }
        let hash = String(rest[..<end])
        return hash.count == 40 && hash.allSatisfy({ $0.isHexDigit && !$0.isUppercase }) ? hash : nil
    }
}

/// The checks a downloaded release must pass before anything is replaced. Each failure's raw value is the reason shown.
public enum UpdatePackage {
    public enum Failure: String, Equatable, Sendable {
        case checksumUnreadable = "updateChecksumUnreadable"
        case checksumMismatch = "updateChecksumMismatch"
        case unpackFailed = "updateUnpackFailed"
        case bundleMissing = "updateBundleMissing"
        case signatureInvalid = "updateSignatureInvalid"
        case signerMismatch = "updateSignerMismatch"
        case identifierMismatch = "updateIdentifierMismatch"
        case versionMismatch = "updateVersionMismatch"
    }

    /// The `.sha256` asset is `shasum` output, `<64 lowercase hex>  <file name>`. Anything else is refused.
    public static func expectedDigest(checksumFile text: String, zipName: String) -> String? {
        let fields = text.split(whereSeparator: \.isWhitespace).map(String.init)
        guard fields.count == 2, fields[1] == zipName, fields[0].count == 64,
              fields[0].allSatisfy({ $0.isHexDigit && !$0.isUppercase }) else { return nil }
        return fields[0]
    }

    /// SHA-256 of a file as 64 lowercase hex characters, or nil if it cannot be read.
    public static func digest(of file: URL) -> String? {
        guard let data = try? Data(contentsOf: file, options: .mappedIfSafe) else { return nil }
        return SHA256.hash(data: data).map { String(format: "%02x", Int($0)) }.joined()
    }

    /// An unpacked bundle: a valid signature (deep and strict), the pinned release certificate as its signer, the app's
    /// identifier, and the version the release names. Returns the first failed check, or nil.
    public static func verifyBundle(_ app: URL, identifier: String, pinnedLeaf: String, version: String,
                                    runner: any CamCommandRunning) -> Failure? {
        guard FileManager.default.fileExists(atPath: app.path) else { return .bundleMissing }
        guard runner.run("/usr/bin/codesign", ["--verify", "--deep", "--strict", app.path]).status == 0 else {
            return .signatureInvalid
        }
        let designated = runner.run("/usr/bin/codesign", ["-d", "-r-", app.path])
        guard designated.status == 0, CodeSignature.leaf(inDesignatedRequirement: designated.output) == pinnedLeaf else {
            return .signerMismatch
        }
        let bundle = Bundle(url: app)
        guard designated.output.contains("identifier \"\(identifier)\""), bundle?.bundleIdentifier == identifier else {
            return .identifierMismatch
        }
        guard bundle?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String == version else {
            return .versionMismatch
        }
        return nil
    }
}

/// The script that replaces the app after it has quit. It runs as
/// `sh <script> <process id> <installed app> <staged app> <backup> <launch arguments…>`.
public enum UpdateSwap {
    public static let script = """
    #!/bin/sh
    # Waits for the app to quit, moves the installed app to the backup, moves the staged app into its place and opens it
    # with the arguments it was started with. If the move fails, the old app goes back.
    pid="$1"; installed="$2"; staged="$3"; backup="$4"
    shift 4
    while kill -0 "$pid" 2>/dev/null; do sleep 0.2; done
    rm -rf "$backup" && mv "$installed" "$backup" || exit 1
    if mv "$staged" "$installed"; then
        rm -rf "$(dirname "$staged")"
        open -n "$installed" --args "$@"
    else
        mv "$backup" "$installed"
        exit 1
    fi

    """
}

/// The preferences the update check keeps. `UserDefaults` is one; tests use a dictionary.
public protocol CamPreferences: AnyObject {
    func bool(forKey key: String) -> Bool
    func object(forKey key: String) -> Any?
    func set(_ value: Any?, forKey key: String)
}

extension UserDefaults: CamPreferences {}
