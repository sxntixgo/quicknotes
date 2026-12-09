import SwiftUI
import AppKit

/// Settings → Styles: pick a style; duplicate one to change its fonts and
/// colours.
struct StyleSettingsView: View {
    @ObservedObject var styles: StyleStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Picker("Style", selection: Binding(get: { styles.currentID }, set: { styles.select($0) })) {
                    ForEach(styles.styles) { style in
                        Text(style.isBuiltIn ? style.name : "\(style.name) (custom)").tag(style.id)
                    }
                }
                .accessibilityIdentifier("stylePicker")
                Button("Duplicate") { styles.duplicate(styles.currentID) }
                    .help("Make an editable copy of this style")
                    .accessibilityIdentifier("duplicateStyle")
                if !styles.current.isBuiltIn {
                    Button("Delete", role: .destructive) { styles.delete(styles.currentID) }
                        .accessibilityIdentifier("deleteStyle")
                }
            }
            if styles.current.isBuiltIn {
                Text("Built-in styles can’t be changed. Click Duplicate to make your own copy.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            StyleEditor(style: styles.current) { styles.update($0) }
                .disabled(styles.current.isBuiltIn)
                .id(styles.currentID)
        }
        .padding(20)
        .frame(width: 560)
    }
}

private struct StyleEditor: View {
    let style: NoteStyle
    let onChange: (NoteStyle) -> Void

    private static let families: [String] = NSFontManager.shared.availableFontFamilies.sorted()

    var body: some View {
        Form {
            TextField("Name", text: binding(\.name))
                .accessibilityIdentifier("styleName")
            Picker("Appearance", selection: binding(\.appearance)) {
                ForEach(NoteStyle.Appearance.allCases) { Text($0.title).tag($0) }
            }
            ScrollView {
                HStack(alignment: .top, spacing: 24) {
                    pane("Editor",
                         font: binding(\.editor.fontName), size: binding(\.editor.fontSize),
                         defaultFont: "System Monospaced") {
                        ForEach(NoteStyle.EditorRole.allCases) { role in
                            colorRow(role.title, binding(\.editor.colors[role]))
                        }
                    }
                    pane("Preview",
                         font: binding(\.preview.fontName), size: binding(\.preview.fontSize),
                         defaultFont: "System") {
                        ForEach(NoteStyle.PreviewRole.allCases) { role in
                            colorRow(role.title, binding(\.preview.colors[role]))
                        }
                    }
                }
            }
            .frame(height: 330)
        }
    }

    private func binding<T>(_ path: WritableKeyPath<NoteStyle, T>) -> Binding<T> {
        Binding(get: { style[keyPath: path] }, set: { value in
            var s = style
            s[keyPath: path] = value
            onChange(s)
        })
    }

    private func pane<Rows: View>(_ title: String, font: Binding<String>, size: Binding<Double>,
                                  defaultFont: String, @ViewBuilder rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            Picker("Font", selection: font) {
                Text(defaultFont).tag("")
                Divider()
                ForEach(Self.families, id: \.self) { Text($0).tag($0) }
            }
            .accessibilityIdentifier("\(title.lowercased())Font")
            Stepper("Size: \(Int(size.wrappedValue)) pt", value: size, in: 9...36)
                .accessibilityIdentifier("\(title.lowercased())FontSize")
            Divider()
            rows()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// A colour, or "Default" (the system colour) when unset.
    private func colorRow(_ title: String, _ hex: Binding<String?>) -> some View {
        HStack {
            Text(title)
            Spacer()
            if hex.wrappedValue == nil {
                Text("Default").font(.caption).foregroundStyle(.secondary)
            } else {
                Button {
                    hex.wrappedValue = nil
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                }
                .buttonStyle(.borderless)
                .help("Use the default colour")
            }
            ColorPicker(title, selection: Binding(
                get: { Color(nsColor: hex.wrappedValue.flatMap(NoteStyle.color(hex:)) ?? .textColor) },
                set: { hex.wrappedValue = NoteStyle.hex(NSColor($0)) }
            ), supportsOpacity: false)
            .labelsHidden()
        }
    }
}
