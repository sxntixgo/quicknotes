import SwiftUI
import AppKit

struct ContentView: View {
    @EnvironmentObject var store: NoteStore
    @StateObject private var editor = EditorController()
    @AppStorage(ViewMode.storageKey) private var mode: ViewMode = .edit
    @AppStorage(OutlineSettings.storageKey) private var showOutline = false
    @AppStorage(EditorChrome.showFormatBarKey) private var showFormatBar = EditorChrome.showFormatBarDefault
    @AppStorage(EditorChrome.showSettingsButtonKey) private var showSettingsButton = EditorChrome.showSettingsButtonDefault
    @Environment(\.openSettings) private var openSettings
    @ObservedObject private var styles = StyleStore.shared
    @State private var columns: NavigationSplitViewVisibility = .all

    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            SidebarView(isVisible: columns != .detailOnly)
                .navigationSplitViewColumnWidth(min: 200, ideal: 240, max: 400)
        } detail: {
            Group {
                if let noteID = store.selectedNoteID {
                    switch mode {
                    case .edit:
                        editorView(noteID)
                    case .preview:
                        preview
                    case .split:
                        HSplitView {
                            editorView(noteID).frame(minWidth: 250)
                            preview.frame(minWidth: 250)
                        }
                    }
                } else {
                    ContentUnavailableView(
                        "No Note Selected",
                        systemImage: "note.text",
                        description: Text("Pick a note, or press ⌘N to start one.")
                    )
                }
            }
            .navigationTitle(store.selectedNote?.title ?? "QuickNotes")
            .inspector(isPresented: $showOutline) {
                OutlineSidebarView(document: store.document) { editor.reveal($0) }
                    .inspectorColumnWidth(min: 160, ideal: 200, max: 320)
            }
            .toolbar {
                ToolbarItem {
                    Picker("View", selection: $mode) {
                        ForEach(ViewMode.allCases) { m in
                            Image(systemName: m.symbol)
                                .accessibilityLabel(m.title)
                                .help(m.title)
                                .tag(m)
                        }
                    }
                    .pickerStyle(.segmented)
                    .help("Editor, split or rendered preview (⇧⌘E / ⇧⌘S / ⇧⌘P)")
                }
                if showSettingsButton {
                    ToolbarItem {
                        Button {
                            openSettings()
                        } label: {
                            Label("Settings", systemImage: "gearshape")
                        }
                        .accessibilityIdentifier("settingsButton")
                        .help("Settings (⌘,)")
                    }
                }
                ToolbarItem {
                    Button {
                        showOutline.toggle()
                    } label: {
                        Label("Outline", systemImage: "sidebar.right")
                    }
                    .accessibilityIdentifier("toggleOutline")
                    .help("Show or hide the outline (⇧⌘O)")
                }
            }
        }
        .frame(minWidth: 760, minHeight: 500)
        .focusedSceneValue(\.editor, editor)
        .sheet(isPresented: $editor.showTableDialog) {
            TableDialog { editor.insertTable(columns: $0, rows: $1) }
        }
        .background(WindowAccessor { window in
            // Follow the user to whichever desktop/Space is active when the
            // global shortcut brings the window forward.
            window.collectionBehavior.insert(.moveToActiveSpace)
        })
    }
}

enum OutlineSettings {
    static let storageKey = "showOutline"
}

private extension ContentView {
    /// The editor is the source of the text, so it doesn't need redrawing
    /// as you type; it's updated when the note changes.
    func editorView(_ noteID: URL) -> some View {
        VStack(spacing: 0) {
            if showFormatBar { FormatBar(editor: editor) }
            MarkdownEditor(
                text: Binding(get: { store.text }, set: { store.edit($0) }),
                noteID: noteID,
                controller: editor
            )
            .overlay(alignment: .topTrailing) { FindOverlay(find: editor.find) }
        }
    }

    var preview: some View {
        DocumentReader(document: store.document) { text in
            MarkdownPreview(markdown: text, baseURL: store.selectedNoteID?.deletingLastPathComponent(),
                            fallbackBaseURL: store.folderURL, style: styles.current)
        }
    }
}

/// Redraws `content` when the open note's text changes; the rest of the
/// window doesn't observe the text.
private struct DocumentReader<Content: View>: View {
    @ObservedObject var document: NoteDocument
    @ViewBuilder let content: (String) -> Content

    var body: some View { content(document.text) }
}

/// Hands the hosting NSWindow to `configure` once the view is in a window.
private struct WindowAccessor: NSViewRepresentable {
    let configure: (NSWindow) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            if let window = view.window { configure(window) }
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}
