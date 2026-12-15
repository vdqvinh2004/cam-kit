import SwiftUI

/// The menu bar dashboard every Cam app with live controls uses: `CamDashboardHeader`, an update link, one
/// `CamDashboardDetail` line, notices (`CamNoticeCard`), the main actions as `CamActionPill`s, then `CamMetricChip`s.
public struct CamDashboard<Content: View>: View {
    /// The popover width (first set for CamLid).
    public static var width: CGFloat { 390 }
    private let content: Content

    public init(@ViewBuilder content: () -> Content) { self.content = content() }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) { content }
            .padding(10)
            .frame(width: Self.width, alignment: .topLeading)
    }
}

/// The status line: a secondary symbol and a one-word headline, with the Activity button on the right. An app whose
/// status has another form (CamLid's sleep countdown) passes its own leading view.
public struct CamDashboardHeader<Leading: View>: View {
    private let leading: Leading
    private let onActivity: () -> Void

    public init(onActivity: @escaping () -> Void, @ViewBuilder leading: () -> Leading) {
        self.leading = leading()
        self.onActivity = onActivity
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 8) {
            leading
            Spacer(minLength: 4)
            Button(action: onActivity) { Label(kitText("Activity"), systemImage: "clock.arrow.circlepath") }
                .labelStyle(.iconOnly).buttonStyle(.borderless).help(kitText("Open Activity Log"))
                .accessibilityIdentifier("cam.dashboard.activity")
        }
    }
}

extension CamDashboardHeader where Leading == CamDashboardStatus {
    public init(_ title: String, systemImage: String, onActivity: @escaping () -> Void) {
        self.init(onActivity: onActivity) { CamDashboardStatus(title, systemImage: systemImage) }
    }
}

/// The header's usual leading view: a secondary symbol and a one-word headline.
public struct CamDashboardStatus: View {
    private let title: String
    private let systemImage: String

    public init(_ title: String, systemImage: String) {
        self.title = title
        self.systemImage = systemImage
    }

    public var body: some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage).font(.title3).foregroundStyle(.secondary)
            Text(title).font(.headline).lineLimit(1).truncationMode(.tail)
        }
        .accessibilityElement(children: .combine)
    }
}

/// One secondary line under the header: the reason or the latest event.
public struct CamDashboardDetail: View {
    private let text: String

    public init(_ text: String) { self.text = text }

    public var body: some View {
        Text(text).font(.callout).foregroundStyle(.secondary).lineLimit(1).truncationMode(.tail).help(text)
    }
}

/// A main dashboard action as an equal-width pill (CamLid's Auto and Timed): accent text and fill while selected.
/// An unavailable action is dimmed and disabled; explicit colours do not dim with `.disabled` alone.
public struct CamActionPill: View {
    private let title: String
    private let systemImage: String
    private let selected: Bool
    private let available: Bool
    private let action: () -> Void

    public init(_ title: String, systemImage: String, selected: Bool = false, available: Bool = true,
                action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.selected = selected
        self.available = available
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.callout.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? Color.accentColor : Color.primary)
                .padding(.horizontal, 9).padding(.vertical, 6)
                .frame(maxWidth: .infinity)
                .camPill(selected ? .selected : .neutral)
                .opacity(available ? 1 : 0.4)
        }
        .buttonStyle(.borderless)
        .disabled(!available)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
