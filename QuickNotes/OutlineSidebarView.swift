import SwiftUI
import Combine

/// The open note's headings. Recomputed once typing pauses, and only while
/// the outline is shown.
struct OutlineSidebarView: View {
    let document: NoteDocument
    /// Called with the heading's range when the user clicks it.
    let onSelect: (NSRange) -> Void
    @State private var headings: [MarkdownHeading] = []

    var body: some View {
        Group {
            if headings.isEmpty {
                VStack {
                    Spacer()
                    Text("No headings yet")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("Use # Heading in your note")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            } else {
                List(headings) { heading in
                    Button {
                        onSelect(heading.range)
                    } label: {
                        Text(heading.title)
                            .font(.system(size: 12, weight: heading.level == 1 ? .semibold : .regular))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.leading, CGFloat(heading.level - 1) * 12)
                }
                .listStyle(.sidebar)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("outline")
        .onAppear { headings = MarkdownSyntax.headings(in: document.text) }
        .onReceive(document.$text.dropFirst().debounce(for: .milliseconds(200), scheduler: RunLoop.main)) {
            headings = MarkdownSyntax.headings(in: $0)
        }
    }
}
