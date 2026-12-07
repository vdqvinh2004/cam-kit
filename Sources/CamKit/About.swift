import AppKit

/// The standard macOS About window, the same in every Cam app. Icon, name, version and copyright come from the app
/// bundle; the credits add one sentence and the project's link.
@MainActor public enum CamAbout {
    public static func show(tagline: String, link: URL?) {
        // A menu bar app is not active by itself, so the panel would open behind other windows. Cooperative activate()
        // is refused while another app is frontmost.
        if !NSApp.isActive { NSApp.activate(ignoringOtherApps: true) }
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits(tagline: tagline, link: link)])
    }

    public static func credits(tagline: String, link: URL?) -> NSAttributedString {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        let text: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: style,
        ]
        let credits = NSMutableAttributedString(string: tagline, attributes: text)
        if let link {
            let shown = (link.host ?? "") + link.path
            credits.append(NSAttributedString(string: "\n" + shown, attributes: text.merging([.link: link]) { _, link in link }))
        }
        return credits
    }
}
