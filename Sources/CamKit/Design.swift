import SwiftUI

// The Cam Group components (DESIGN.md). System type, semantic colours and SF Symbols. State never shows by colour alone:
// each tone comes with a symbol and words.

/// Semantic colours shared by status labels, notices and compact chips.
public enum CamTone: Sendable {
    case neutral, info, accent, success, warning, danger

    public var foreground: Color {
        switch self {
        case .neutral, .info: Color.secondary
        case .accent: Color.accentColor
        case .success: Color.green
        case .warning: Color.orange
        case .danger: Color.red
        }
    }

    public var cardFill: Color {
        switch self {
        case .neutral, .info: Color.primary.opacity(0.05)
        case .accent: Color.accentColor.opacity(0.08)
        case .success: Color.green.opacity(0.08)
        case .warning: Color.orange.opacity(0.08)
        case .danger: Color.red.opacity(0.08)
        }
    }

    /// Informational text stays quiet. Actionable states keep primary text, so the tinted icon carries the colour cue
    /// without reducing legibility.
    public var text: Color {
        switch self {
        case .neutral, .info: Color.secondary
        case .accent, .success, .warning, .danger: Color.primary
        }
    }
}

/// Inline icon and message, used for validation, status and notices.
public struct CamStatusLabel: View {
    private let title: Text
    let systemImage: String
    let tone: CamTone
    var font: Font
    var help: String?

    public init(_ title: String, systemImage: String, tone: CamTone = .neutral, font: Font = .callout, help: String? = nil) {
        self.init(Text(title), systemImage: systemImage, tone: tone, font: font, help: help)
    }

    public init(_ title: Text, systemImage: String, tone: CamTone = .neutral, font: Font = .callout, help: String? = nil) {
        self.title = title
        self.systemImage = systemImage
        self.tone = tone
        self.font = font
        self.help = help
    }

    private var label: some View {
        Label {
            title.foregroundStyle(tone.text)
        } icon: {
            Image(systemName: systemImage).foregroundStyle(tone.foreground)
        }
        .font(font)
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder public var body: some View {
        if let help { label.help(help) } else { label }
    }
}

/// A setup step in Settings: done or not, in words and with a symbol (never by colour alone), and an optional detail
/// in place of "Done" or "Not done".
public struct CamStatusRow: View {
    private let title: String
    private let done: Bool
    private let detail: String?

    public init(_ title: String, done: Bool, detail: String? = nil) {
        self.title = title; self.done = done; self.detail = detail
    }

    public var body: some View {
        LabeledContent {
            Text(detail ?? (done ? kitText("Done") : kitText("Not done"))).foregroundStyle(.secondary)
        } label: {
            CamStatusLabel(title, systemImage: done ? "checkmark.circle.fill" : "circle", tone: done ? .success : .neutral,
                           font: .body)
        }
    }
}

/// Rounded notice surface for a title, an optional detail and an optional action.
public struct CamNoticeCard: View {
    /// Concentric with `CamDashboard` in its popover: the popover's corner less the dashboard's 10 pt inset (DESIGN.md).
    /// A fixed radius on purpose: `ConcentricRectangle` draws square corners inside a grouped Form (Settings).
    public static let cornerRadius: CGFloat = 8
    let tone: CamTone
    let systemImage: String
    let title: String
    var message: String?
    var help: String?
    var actionTitle: String?
    var onAction: (() -> Void)?
    @Environment(\.colorSchemeContrast) private var contrast

    public init(tone: CamTone, systemImage: String, title: String, message: String? = nil, help: String? = nil,
                actionTitle: String? = nil, onAction: (() -> Void)? = nil) {
        self.tone = tone; self.systemImage = systemImage; self.title = title; self.message = message
        self.help = help; self.actionTitle = actionTitle; self.onAction = onAction
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: systemImage)
                .foregroundStyle(tone.foreground)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.callout.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                if let message {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            if let actionTitle, let onAction {
                Button(actionTitle, action: onAction)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tone.cardFill, in: RoundedRectangle(cornerRadius: Self.cornerRadius))
        // Increase Contrast: a tinted fill alone is too faint, so the card gets the same clear outline as pills and chips.
        .overlay {
            if contrast == .increased {
                RoundedRectangle(cornerRadius: Self.cornerRadius).strokeBorder(Color.primary.opacity(0.55), lineWidth: 1)
            }
        }
        .help(help ?? title)
    }
}

/// The compact, equal-width metric tile.
public struct CamMetricChip: View {
    let value: String
    let systemImage: String
    let detail: String
    var attention: Bool
    /// Values the chip keeps room for, so its width does not follow each reading.
    var widest: [String]
    @Environment(\.colorSchemeContrast) private var contrast

    public init(value: String, systemImage: String, detail: String, attention: Bool = false, widest: [String] = []) {
        self.value = value; self.systemImage = systemImage; self.detail = detail
        self.attention = attention; self.widest = widest
    }

    public var body: some View {
        ZStack {
            ForEach(widest, id: \.self) { Label($0, systemImage: systemImage).hidden() }
            Label(value, systemImage: systemImage)
                .foregroundStyle(attention ? Color.orange : Color.primary)
        }
        .font(.caption).monospacedDigit()
        .fixedSize(horizontal: true, vertical: true)
        .padding(.horizontal, 6).padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .background(.quaternary, in: Capsule())
        .overlay { if contrast == .increased { Capsule().strokeBorder(Color.primary.opacity(0.55), lineWidth: 1) } }
        .help(detail)
        .accessibilityLabel(detail)
    }
}

/// Shared empty-state layout for lists and filtered lists.
public struct CamEmptyState: View {
    let systemImage: String
    let title: String
    var message: String?
    var actionTitle: String?
    var onAction: (() -> Void)?

    public init(systemImage: String, title: String, message: String? = nil, actionTitle: String? = nil,
                onAction: (() -> Void)? = nil) {
        self.systemImage = systemImage; self.title = title; self.message = message
        self.actionTitle = actionTitle; self.onAction = onAction
    }

    public var body: some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.system(size: 28))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
            Text(title).font(.headline)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let message {
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let actionTitle, let onAction {
                Button(actionTitle, action: onAction).controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.vertical, 20)
    }
}

/// One fill and stroke language for every selectable capsule.
public enum CamPillTone: Equatable, Sendable {
    case neutral, selected, activity

    public var fill: AnyShapeStyle {
        switch self {
        case .neutral: AnyShapeStyle(Color.primary.opacity(0.05))
        case .selected: AnyShapeStyle(Color.accentColor.opacity(0.2))
        case .activity: AnyShapeStyle(.quaternary)
        }
    }

    public var stroke: Color {
        switch self {
        case .neutral: Color.primary.opacity(0.12)
        case .selected: Color.accentColor   // full accent: selection reads without a check mark
        case .activity: Color.primary.opacity(0.08)
        }
    }

    public var strokeWidth: CGFloat { self == .selected ? 1.5 : 1 }
}

private struct CamPillSurface: ViewModifier {
    let tone: CamPillTone
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        content
            .background(tone.fill, in: Capsule())
            // Increase Contrast: the hairline outline becomes a clear one.
            .overlay(Capsule().strokeBorder(contrast == .increased ? Color.primary.opacity(tone == .selected ? 0.9 : 0.55) : tone.stroke,
                                            lineWidth: contrast == .increased ? max(tone.strokeWidth, 1.5) : tone.strokeWidth))
            .contentShape(Capsule())
    }
}

extension View {
    public func camPill(_ tone: CamPillTone) -> some View { modifier(CamPillSurface(tone: tone)) }
}
