import SwiftUI

/// Settings for the editor's extra controls (Settings → General).
enum EditorChrome {
    static let showFormatBarKey = "showFormatBar"
    static let showSettingsButtonKey = "showSettingsButton"
    static let showPrintButtonKey = "showPrintButton"
    // Off until turned on in Settings → General (or View → Show Formatting Bar).
    static let showFormatBarDefault = false
    static let showSettingsButtonDefault = false
    static let showPrintButtonDefault = false
}

/// One control in the formatting bar.
enum FormatBarItem: Hashable {
    case button(FormatAction)
    /// A menu with Heading 1–6 and Normal Text.
    case headings
    case divider

    static let all: [FormatBarItem] = [
        .headings, .divider,
        .button(.bold), .button(.italic), .button(.strikethrough), .divider,
        .button(.bulletList), .button(.numberedList), .button(.taskList), .button(.quote), .divider,
        .button(.link), .button(.image), .button(.inlineCode), .button(.codeBlock), .button(.table),
    ]

    static let headingActions: [FormatAction] = [.heading1, .heading2, .heading3, .heading4, .heading5, .heading6, .paragraph]

    var actions: [FormatAction] {
        switch self {
        case .button(let action): [action]
        case .headings: Self.headingActions
        case .divider: []
        }
    }

    var symbol: String {
        switch self {
        case .headings: "textformat.size"
        case .divider: "divider"
        case .button(let action):
            switch action {
            case .bold: "bold"
            case .italic: "italic"
            case .strikethrough: "strikethrough"
            case .bulletList: "list.bullet"
            case .numberedList: "list.number"
            case .taskList: "checklist"
            case .quote: "text.quote"
            case .link: "link"
            case .image: "photo"
            case .inlineCode: "chevron.left.forwardslash.chevron.right"
            case .codeBlock: "curlybraces"
            case .table: "tablecells"
            case .horizontalRule: "minus"
            default: "textformat"
            }
        }
    }

    /// Tooltip: the action and its current shortcut.
    func help(_ shortcuts: FormatShortcuts) -> String {
        switch self {
        case .button(let action):
            "\(action.title.replacingOccurrences(of: "…", with: "")) (\(shortcuts[action].display))"
        case .headings: "Heading"
        case .divider: ""
        }
    }
}

/// Buttons for the Format menu's actions, in the toolbar between the note's
/// name and the view buttons.
struct FormatBar: View {
    let editor: EditorController
    @ObservedObject private var shortcuts = FormatShortcuts.shared

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(FormatBarItem.all.enumerated()), id: \.offset) { _, item in
                control(item)
            }
        }
        .buttonStyle(.chrome)
        .labelStyle(.iconOnly)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("formatBar")
    }

    @ViewBuilder
    private func control(_ item: FormatBarItem) -> some View {
        switch item {
        case .divider:
            Divider().frame(height: 18).padding(.horizontal, 5)
        case .headings:
            Menu {
                ForEach(FormatBarItem.headingActions) { action in
                    Button("\(action.title)  \(shortcuts[action].display)") { editor.perform(action) }
                        .accessibilityIdentifier("formatBar.\(action.rawValue)")
                }
            } label: {
                HStack(spacing: 2) {
                    Image(systemName: item.symbol)
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                }
                .padding(.horizontal, 6)
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(item.help(shortcuts))
            .accessibilityLabel("Heading")
            .accessibilityIdentifier("formatBar.headings")
        case .button(let action):
            Button { editor.perform(action) } label: {
                Image(systemName: item.symbol)
            }
            .help(item.help(shortcuts))
            .accessibilityLabel(action.title.replacingOccurrences(of: "…", with: ""))
            .accessibilityIdentifier("formatBar.\(action.rawValue)")
        }
    }
}
