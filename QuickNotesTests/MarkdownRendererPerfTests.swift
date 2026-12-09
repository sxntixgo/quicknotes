import Foundation
import Darwin
import Testing
@testable import QuickNotes

/// swift-markdown renderer vs the hand-written one it replaced
/// (`LegacyMarkdownRenderer`): render time, HTML size and memory, logged to
/// qn-perf.txt. Fails if the new one is clearly slower on a 200 KB note.
@MainActor
@Suite(.serialized)
struct MarkdownRendererPerfTests {
    /// A mixed note of about `kb` KB: headings, lists, a table, code, links.
    static func note(kb: Int) -> String {
        let chunk = """
        ## Section heading

        Some **bold**, *italic* and `code` text with a [link](https://example.com) and ~~old~~ words.
        Another line of the same paragraph, with more words to make it a realistic length.

        - first item
        - second item with **emphasis**
          - nested item
        - [ ] a task
        - [x] a done task

        1. one
        2. two

        > A quote that spans
        > two lines.

        | Name | Qty | Price |
        |:-----|:---:|------:|
        | Apple | 3 | $1 |
        | Pear | 10 | $2 |

        ```swift
        func greet(_ name: String) -> String {
            return "Hello, \\(name)!" // comment
        }
        ```


        """
        let count = max(1, kb * 1024 / chunk.utf8.count)
        return String(repeating: chunk, count: count)
    }

    /// Physical memory footprint of the test host, in bytes.
    private static func footprint() -> UInt64 {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? info.phys_footprint : 0
    }

    private static func mb(_ bytes: UInt64) -> String { String(format: "%.1f MB", Double(bytes) / 1_048_576) }

    @Test(arguments: [10, 50, 200])
    func renderTimeAndHTMLSizeVersusTheOldRenderer(kb: Int) {
        let md = Self.note(kb: kb)
        var newHTML = "", oldHTML = ""
        let new = PerfClock.best { newHTML = MarkdownRenderer.html(from: md, baseURL: nil) }
        let old = PerfClock.best { oldHTML = LegacyMarkdownRenderer.html(from: md, baseURL: nil) }
        PerfClock.report("preview render, \(kb) KB note: swift-markdown \(PerfClock.ms(new)) vs old \(PerfClock.ms(old)); HTML \(newHTML.utf8.count / 1024) KB vs \(oldHTML.utf8.count / 1024) KB")
        #expect(newHTML.utf8.count < oldHTML.utf8.count * 11 / 10, "HTML grew")
        if kb == 200 {
            // Regression budget: no slower than the old renderer, +15% for
            // noise. Unoptimised (Debug) builds favour the old code, so allow more.
            #if DEBUG
            let budget = 1.5
            #else
            let budget = 1.15
            #endif
            #expect(new <= old * budget, "swift-markdown \(PerfClock.ms(new)) vs old \(PerfClock.ms(old))")
        }
    }

    @Test func memoryWhileRenderingA200KBNote() {
        let md = Self.note(kb: 200)
        func peak(_ render: () -> String) -> UInt64 {
            let before = Self.footprint()
            var top = before
            for _ in 0..<3 {
                let html = render()
                top = max(top, Self.footprint())
                _ = html.count
            }
            return top > before ? top - before : 0
        }
        let new = peak { MarkdownRenderer.html(from: md, baseURL: nil) }
        let old = peak { LegacyMarkdownRenderer.html(from: md, baseURL: nil) }
        PerfClock.report("preview render memory, 200 KB note: swift-markdown +\(Self.mb(new)) vs old +\(Self.mb(old))")
        #expect(new < 64 * 1_048_576, "rendering a 200 KB note grew memory by \(Self.mb(new))")
    }

    @Test func noteWithALargeImage() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        try Data(count: 2 * 1_048_576).write(to: dir.appendingPathComponent("big.png"))
        let md = Self.note(kb: 10) + "\n![photo](big.png)\n"
        var html = ""
        let new = PerfClock.best { html = MarkdownRenderer.html(from: md, baseURL: dir) }
        let old = PerfClock.best { _ = LegacyMarkdownRenderer.html(from: md, baseURL: dir) }
        PerfClock.report("preview render, 10 KB note + 2 MB image: swift-markdown \(PerfClock.ms(new)) vs old \(PerfClock.ms(old)); HTML \(html.utf8.count / 1024) KB")
        #expect(html.utf8.count < 64 * 1024, "image data must not be embedded")
    }
}
