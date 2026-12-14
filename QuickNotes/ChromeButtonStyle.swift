import SwiftUI

/// The one look for every icon button around the editor (toolbar, formatting
/// bar, sidebar header, find bar), matching macOS's own toolbar buttons: a
/// plain symbol, a capsule on hover, and a filled capsule when on.
struct ChromeButtonStyle: ButtonStyle {
    /// Selected, as for the current view mode or Match Case.
    var isOn = false
    /// A text button (Replace): a resting capsule so it reads as a button.
    var isText = false

    func makeBody(configuration: Configuration) -> some View {
        ChromeButton(configuration: configuration, isOn: isOn, isText: isText)
    }

    private struct ChromeButton: View {
        let configuration: Configuration
        let isOn: Bool
        let isText: Bool
        @State private var hovering = false
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(.system(size: isText ? 13 : 15))
                .padding(.horizontal, isText ? 10 : 0)
                .frame(minWidth: 28, minHeight: 26)
                .background(Capsule().fill(.primary.opacity(fillOpacity)))
                .contentShape(Capsule())
                .opacity(isEnabled ? 1 : 0.35)
                .onHover { hovering = $0 && isEnabled }
                .accessibilityAddTraits(isOn ? .isSelected : [])
        }

        private var fillOpacity: Double {
            if configuration.isPressed { return 0.18 }
            if isOn { return 0.13 }
            if hovering { return isText ? 0.13 : 0.08 }
            return isText ? 0.07 : 0
        }
    }
}

extension ButtonStyle where Self == ChromeButtonStyle {
    static var chrome: ChromeButtonStyle { ChromeButtonStyle() }
    static func chrome(isOn: Bool) -> ChromeButtonStyle { ChromeButtonStyle(isOn: isOn) }
    static var chromeText: ChromeButtonStyle { ChromeButtonStyle(isText: true) }
}

// macOS 26 groups toolbar items on a shared glass background. These keep the
// plain look there and do nothing on earlier systems, which have no glass.
extension ToolbarContent {
    @ToolbarContentBuilder
    func hidingSharedBackground() -> some ToolbarContent {
        if #available(macOS 26, *) {
            sharedBackgroundVisibility(.hidden)
        } else {
            self
        }
    }
}

/// A fixed gap between toolbar groups on macOS 26 and later.
struct FixedToolbarSpacer: ToolbarContent {
    var body: some ToolbarContent {
        if #available(macOS 26, *) {
            ToolbarSpacer(.fixed)
        }
    }
}
