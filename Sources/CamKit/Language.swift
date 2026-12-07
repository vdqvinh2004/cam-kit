import Foundation
import Observation

/// The language a Cam app shows. System follows macOS; English and Vietnamese are fixed choices (Settings › General).
public enum CamLanguageChoice: String, CaseIterable, Codable, Sendable {
    case system, english, vietnamese
}

/// Observed storage: a SwiftUI body that reads text through `CamLanguage` redraws when the language changes.
@Observable public final class CamLanguageState: @unchecked Sendable {
    public var isVietnamese = false
}

/// One language for the app and CamKit together. Keys are the English text. Vietnamese values come from each bundle's
/// `Localizable.xcstrings`, which SwiftPM compiles into its `vi.lproj`. The app chooses the language itself, so the
/// system lookup is not used.
public enum CamLanguage {
    public static let state = CamLanguageState()

    /// Tests scope a language to their own task with `$override.withValue`, so no other test reads it.
    @TaskLocal public static var override: Bool? = nil

    /// True while Vietnamese is shown. The app sets it from the saved choice.
    public static var isVietnamese: Bool {
        get { override ?? state.isVietnamese }
        set { state.isVietnamese = newValue }
    }

    /// Whether a saved choice shows Vietnamese now. System follows the first preferred language of macOS.
    public static func resolve(_ choice: CamLanguageChoice) -> Bool {
        switch choice {
        case .vietnamese: true
        case .english: false
        case .system: Locale.preferredLanguages.first?.hasPrefix("vi") ?? false
        }
    }

    /// The formatting locale for dates and numbers, so they follow the chosen language.
    public static var locale: Locale { isVietnamese ? Locale(identifier: "vi_VN") : Locale(identifier: "en_US") }

    /// The text for an English key from `bundle` in the current language. A key without a value falls back to its English text.
    public static func text(_ key: String, bundle: Bundle, vietnamese: Bool = isVietnamese) -> String {
        guard vietnamese, let vi = vietnameseBundle(of: bundle) else { return key }
        return vi.localizedString(forKey: key, value: key, table: nil)
    }

    /// The `vi.lproj` that SwiftPM builds from a bundle's Localizable.xcstrings.
    public static func vietnameseBundle(of bundle: Bundle) -> Bundle? {
        bundle.path(forResource: "vi", ofType: "lproj").flatMap { Bundle(path: $0) }
    }
}

/// CamKit's own text in the current language.
func kitText(_ key: String) -> String { CamLanguage.text(key, bundle: .module) }

/// CamKit's own text with placeholders (`%@`, `%lld`) filled in the current language's order.
func kitTextf(_ key: String, _ arguments: CVarArg...) -> String { String(format: kitText(key), arguments: arguments) }
