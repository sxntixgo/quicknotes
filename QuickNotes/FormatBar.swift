import SwiftUI

/// Settings for the editor's extra controls (Settings → General).
enum EditorChrome {
    static let showFormatBarKey = "showFormatBar"
    static let showSettingsButtonKey = "showSettingsButton"
    static let showFormatBarDefault = true
    static let showSettingsButtonDefault = true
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

/// Buttons for the Format menu's actions, above the editor.
struct FormatBar: View {
    let editor: EditorController
    @ObservedObject private var shortcuts = FormatShortcuts.shared

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(FormatBarItem.all.enumerated()), id: \.offset) { _, item in
                control(item)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .buttonStyle(.borderless)
        .background(.bar)
        .overlay(alignment: .bottom) { Divider() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("formatBar")
    }

    @ViewBuilder
    private func control(_ item: FormatBarItem) -> some View {
        switch item {
        case .divider:
            Divider().frame(height: 16).padding(.horizontal, 4)
        case .headings:
            Menu {
                ForEach(FormatBarItem.headingActions) { action in
                    Button("\(action.title)  \(shortcuts[action].display)") { editor.perform(action) }
                        .accessibilityIdentifier("formatBar.\(action.rawValue)")
                }
            } label: {
                Image(systemName: item.symbol)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.visible)
            .fixedSize()
            .help(item.help(shortcuts))
            .accessibilityLabel("Heading")
            .accessibilityIdentifier("formatBar.headings")
        case .button(let action):
            Button { editor.perform(action) } label: {
                Image(systemName: item.symbol)
                    .frame(width: 24, height: 22)
                    .contentShape(Rectangle())
            }
            .help(item.help(shortcuts))
            .accessibilityLabel(action.title.replacingOccurrences(of: "…", with: ""))
            .accessibilityIdentifier("formatBar.\(action.rawValue)")
        }
    }
}
