import SwiftUI

/// The menu bar dashboard, laid out like CamLid's (the reference): `CamDashboardHeader`, an update link, one
/// `CamDashboardDetail` line, notices (`CamNoticeCard`), the main actions as `CamActionPill`s, then `CamMetricChip`s.
public struct CamDashboard<Content: View>: View {
    /// CamLid's popover width.
    public static var width: CGFloat { 390 }
    private let content: Content

    public init(@ViewBuilder content: () -> Content) { self.content = content() }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) { content }
            .padding(10)
            .frame(width: Self.width, alignment: .topLeading)
    }
}

/// The status line: a secondary symbol and a one-word headline, with the Activity button on the right.
public struct CamDashboardHeader: View {
    private let title: String
    private let systemImage: String
    private let onActivity: () -> Void

    public init(_ title: String, systemImage: String, onActivity: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.onActivity = onActivity
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: systemImage).font(.title3).foregroundStyle(.secondary)
                Text(title).font(.headline).lineLimit(1).truncationMode(.tail)
            }
            .accessibilityElement(children: .combine)
            .help(title)
            Spacer(minLength: 4)
            Button(action: onActivity) { Label(kitText("Activity"), systemImage: "clock.arrow.circlepath") }
                .labelStyle(.iconOnly).buttonStyle(.borderless).help(kitText("Open Activity Log"))
        }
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
public struct CamActionPill: View {
    private let title: String
    private let systemImage: String
    private let selected: Bool
    private let action: () -> Void

    public init(_ title: String, systemImage: String, selected: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.selected = selected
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
        }
        .buttonStyle(.borderless)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
