import XCTest
import AppKit

/// End-to-end tests: launch the real app against a fresh, empty notes
/// folder (`-uiTesting`) and drive it through the UI.
final class QuickNotesUITests: XCTestCase {
    private var app: XCUIApplication!

    /// 1×1 red PNG.
    private static let tinyPNG =
        "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAFBQIAX8jx0gAAAABJRU5ErkJggg=="

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-ApplePersistenceIgnoreState", "YES"]
    }

    override func tearDown() {
        app.terminate()
    }

    /// Notes (and other files) to place in the app's notes folder before launch.
    private func launch(seeding files: [String: Data] = [:]) {
        for (name, data) in files {
            app.launchEnvironment["QN_SEED_\(name)"] = data.base64EncodedString()
        }
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10))
        app.activate() // keep other apps' windows from catching our clicks
    }

    private func seedNote(_ markdown: String) -> Data { Data(markdown.utf8) }

    private var editor: XCUIElement { app.textViews["noteEditor"] }
    private var preview: XCUIElement { app.webViews.firstMatch }

    private func openNote(_ title: String) {
        let row = app.staticTexts[title]
        XCTAssertTrue(row.waitForExistence(timeout: 10), "note \(title) not listed")
        row.click()
        XCTAssertTrue(editor.waitForExistence(timeout: 10), "note \(title) didn't open")
    }

    private func text(containing fragment: String) -> XCUIElement {
        preview.staticTexts.containing(NSPredicate(format: "value CONTAINS %@", fragment)).firstMatch
    }

    private func showPreviewOnly() { app.typeKey("p", modifierFlags: [.command, .shift]) }

    // MARK: - Global shortcut

    /// Uses ⌃⌥⇧⌘K as the global shortcut so it can't clash with a copy of
    /// QuickNotes you have running.
    private func launchWithGlobalShortcut(seeding files: [String: Data] = [:]) {
        let json = #"{"keyCode":40,"carbonModifiers":6912,"keyName":"K"}"#
        let hex = Data(json.utf8).map { String(format: "%02x", $0) }.joined()
        app.launchArguments += ["-uiTestingGlobalShortcut", "-globalShortcut", "<\(hex)>"]
        launch(seeding: files)
    }

    /// Presses the global shortcut while Calculator is the frontmost app.
    private func pressGlobalShortcutFromAnotherApp() {
        let other = XCUIApplication(bundleIdentifier: "com.apple.calculator")
        other.launch()
        addTeardownBlock { other.terminate() }
        XCTAssertTrue(other.wait(for: .runningForeground, timeout: 10))
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 5))
        // The global shortcut swallows the key, so XCTest never sees Calculator
        // receive it and reports a timeout; that's expected here.
        let options = XCTExpectedFailure.Options()
        options.isStrict = false
        XCTExpectFailure("global shortcut consumes the key event", options: options) {
            other.typeKey("k", modifierFlags: [.command, .shift, .option, .control])
        }
    }

    private var editorHasFocus: Bool {
        (editor.value(forKey: "hasKeyboardFocus") as? Bool) == true
    }

    func testGlobalShortcutFromAnotherAppFocusesTheNewNote() {
        launchWithGlobalShortcut(seeding: ["old.md": seedNote("old text")])
        openNote("old")

        pressGlobalShortcutFromAnotherApp()

        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5), "QuickNotes should come to the front")
        XCTAssertTrue(app.outlines["notesList"].cells.element(boundBy: 1).waitForExistence(timeout: 5))
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        let focused = expectation(for: NSPredicate { _, _ in self.editorHasFocus }, evaluatedWith: nil)
        wait(for: [focused], timeout: 5)
        XCTAssertEqual(editor.value as? String, "", "the new, empty note should be open")
        app.typeText("typed")
        XCTAssertEqual(editor.value as? String, "typed")
    }

    func testGlobalShortcutInsideQuickNotesFocusesTheNewNote() {
        launchWithGlobalShortcut(seeding: ["old.md": seedNote("old text")])
        openNote("old")
        editor.click()

        let options = XCTExpectedFailure.Options()
        options.isStrict = false
        XCTExpectFailure("global shortcut consumes the key event", options: options) {
            app.typeKey("k", modifierFlags: [.command, .shift, .option, .control])
        }

        XCTAssertTrue(app.outlines["notesList"].cells.element(boundBy: 1).waitForExistence(timeout: 5))
        let focused = expectation(for: NSPredicate { _, _ in self.editorHasFocus }, evaluatedWith: nil)
        wait(for: [focused], timeout: 5)
        XCTAssertEqual(editor.value as? String, "", "the new, empty note should be open")
        app.typeText("typed")
        XCTAssertEqual(editor.value as? String, "typed")
    }

    func testGlobalShortcutReopensAClosedWindowWithTheNewNoteFocused() {
        launchWithGlobalShortcut()
        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(app.windows.firstMatch.waitForNonExistence(timeout: 5))

        pressGlobalShortcutFromAnotherApp()

        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5), "QuickNotes should come to the front")
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        let focused = expectation(for: NSPredicate { _, _ in self.editorHasFocus }, evaluatedWith: nil)
        wait(for: [focused], timeout: 5)
    }

    // MARK: - Single window, ⌘N

    func testCommandNOpensNewNotesInTheSingleMainWindow() {
        launch()
        XCTAssertEqual(app.windows.count, 1)

        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        app.typeKey("n", modifierFlags: .command)

        XCTAssertEqual(app.windows.count, 1, "⌘N must not open extra windows")
        let notes = app.outlines["notesList"].cells
        XCTAssertTrue(notes.element(boundBy: 1).waitForExistence(timeout: 5))
        XCTAssertEqual(notes.count, 2)
    }

    func testCommandNReopensTheMainWindowAfterItWasClosed() {
        launch()
        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(app.windows.firstMatch.waitForNonExistence(timeout: 5))

        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        XCTAssertEqual(app.windows.count, 1)
    }

    func testMainWindowIsShownAtLaunchEvenIfClosedLastTime() {
        launch()
        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(app.windows.firstMatch.waitForNonExistence(timeout: 5))
        app.terminate()

        launch() // asserts a window appears
        XCTAssertEqual(app.windows.count, 1)
    }

    // The menu bar (tray) icon isn't reachable from XCUITest on this macOS:
    // status items aren't in the app's accessibility tree. TrayIconTests
    // covers its menu and actions inside the app process instead.

    func testEmptyStateWhenNoNoteIsSelected() {
        launch()
        XCTAssertTrue(app.staticTexts["No Note Selected"].waitForExistence(timeout: 5))
        XCTAssertFalse(editor.exists)
    }

    // MARK: - Editing

    func testTypedTextIsKeptAndHeadingsAppearInOutline() {
        launch()
        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(editor.waitForExistence(timeout: 5))

        editor.typeText("# Groceries\nmilk\n## Later\n")
        app.buttons["toggleOutline"].click()

        XCTAssertEqual(editor.value as? String, "# Groceries\nmilk\n## Later\n")
        XCTAssertTrue(app.buttons["Groceries"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Later"].exists)
    }

    func testEditsSurviveSwitchingNotes() {
        launch(seeding: ["a.md": seedNote("alpha"), "b.md": seedNote("beta")])
        openNote("a")
        editor.click()
        editor.typeKey(.downArrow, modifierFlags: .command)
        editor.typeText(" edited")

        openNote("b")
        XCTAssertEqual(editor.value as? String, "beta")
        openNote("a")
        XCTAssertEqual(editor.value as? String, "alpha edited")
    }

    // MARK: - Rendered preview

    func testPreviewRendersATable() {
        launch(seeding: ["table.md": seedNote("""
        # Prices

        | Fruit | Price |
        |-------|------:|
        | Apple | $1 |
        | Pear | $2 |
        """)])
        openNote("table")
        showPreviewOnly()

        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        let table = preview.tables.firstMatch
        XCTAssertTrue(table.waitForExistence(timeout: 5), "no <table> in preview")
        XCTAssertTrue(table.staticTexts["Apple"].exists)
        XCTAssertTrue(table.staticTexts["$2"].exists)
        XCTAssertFalse(preview.staticTexts["|-------|------:|"].exists, "table source leaked into preview")
    }

    func testPreviewRendersAnImageFromTheNotesFolder() {
        launch(seeding: [
            "dot.png": Data(base64Encoded: Self.tinyPNG)!,
            "pic.md": seedNote("Look:\n\n![Tiny dot](dot.png)"),
        ])
        openNote("pic")
        showPreviewOnly()

        XCTAssertTrue(preview.images["Tiny dot"].waitForExistence(timeout: 5), "image not rendered")
    }

    func testPastingAnImageSavesItAndShowsItInThePreview() {
        // macOS doesn't let a synthesized ⌘V read another app's clipboard, so
        // QuickNotes puts the image on the clipboard itself at launch.
        app.launchArguments += ["-uiTestingClipboardImage", Self.tinyPNG]
        launch(seeding: ["pic.md": seedNote("Before\n")])
        openNote("pic")

        editor.click()
        editor.typeKey(.downArrow, modifierFlags: .command)
        editor.typeKey("v", modifierFlags: .command)

        let pasted = NSPredicate { _, _ in self.editorText.contains("![image](pasted-image-") }
        wait(for: [expectation(for: pasted, evaluatedWith: nil)], timeout: 5)
        XCTAssertTrue(editorText.hasPrefix("Before\n"), "pasted over the text: \(editorText)")
        showPreviewOnly()
        XCTAssertTrue(preview.images["image"].waitForExistence(timeout: 5), "pasted image not rendered")
    }

    func testPreviewRendersCodeBlocksWithTheirLanguage() {
        launch(seeding: ["code.md": seedNote("""
        ```swift
        func greet() -> String { "hi" }
        ```

        ```python
        def greet(): return "hi"
        ```
        """)])
        openNote("code")
        showPreviewOnly()

        XCTAssertTrue(preview.staticTexts["swift"].waitForExistence(timeout: 5), "language label missing")
        XCTAssertTrue(preview.staticTexts["python"].exists, "language label missing")
        // Token colouring is covered by CodeHighlighterTests; WebKit merges the
        // spans into one accessibility text run, so here we check the code shows.
        XCTAssertTrue(text(containing: "greet() -> String").exists)
        XCTAssertTrue(text(containing: "def greet():").exists)
        XCTAssertFalse(text(containing: "```").exists, "fences leaked into preview")
    }

    func testSplitViewUpdatesPreviewWhileTyping() {
        launch()
        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        app.typeKey("s", modifierFlags: [.command, .shift])

        editor.typeText("Some **bold** words")

        XCTAssertTrue(text(containing: "Some bold words").waitForExistence(timeout: 5), "preview didn't update")
        XCTAssertFalse(text(containing: "**").exists, "markdown markers leaked into preview")
        XCTAssertTrue(editor.exists, "split mode keeps the editor visible")
    }

    func testEditorOnlyModeHidesPreview() {
        launch()
        app.typeKey("n", modifierFlags: .command)
        app.typeKey("e", modifierFlags: [.command, .shift])
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        XCTAssertFalse(preview.exists)
    }

    // MARK: - Layout

    private var notesList: XCUIElement { app.outlines["notesList"] }
    private var outline: XCUIElement { app.descendants(matching: .any)["outline"] }

    func testOutlineStartsHiddenAndTogglingItKeepsTheNotesList() {
        launch(seeding: ["a.md": seedNote("# Top\ntext")])
        openNote("a")
        XCTAssertFalse(app.buttons["Top"].exists, "outline should start hidden")

        app.buttons["toggleOutline"].click()
        XCTAssertTrue(app.buttons["Top"].waitForExistence(timeout: 5))
        XCTAssertTrue(notesList.isHittable, "showing the outline hid the notes list")
        XCTAssertLessThanOrEqual(outline.frame.width, 320, "outline too wide")
        XCTAssertGreaterThan(editor.frame.width, outline.frame.width)

        app.buttons["toggleOutline"].click()
        XCTAssertTrue(app.buttons["Top"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(notesList.isHittable, "hiding the outline hid the notes list")
    }

    func testNewNoteAndFolderButtonsAreBesideTheVaultName() {
        launch()
        let button = app.buttons["newNoteButton"]
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        XCTAssertTrue(button.isHittable)
        let vault = app.descendants(matching: .any)["vaultSwitcher"].firstMatch
        XCTAssertEqual(button.frame.midY, vault.frame.midY, accuracy: 8, "not on the vault name's row")
        XCTAssertEqual(app.buttons["newFolderButton"].frame.midY, vault.frame.midY, accuracy: 8)
        XCTAssertLessThan(button.frame.maxX, notesList.frame.maxX + 1, "not in the sidebar")
        button.click()
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        XCTAssertEqual(notesList.cells.count, 1)
    }

    // MARK: - Links in the preview

    func testPreviewLinkJumpsToItsHeading() {
        let filler = (1...80).map { "Paragraph \($0)." }.joined(separator: "\n\n")
        launch(seeding: ["long.md": seedNote("# Start\n\n[Go to the end](#the-end)\n\n\(filler)\n\n## The End\n\nDone.")])
        openNote("long")
        showPreviewOnly()

        let link = preview.links["Go to the end"]
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        let target = text(containing: "Done.")
        XCTAssertTrue(target.waitForExistence(timeout: 5))
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThan(target.frame.minY, window.maxY, "target should start off-screen")

        link.click()

        let jumped = NSPredicate { _, _ in
            target.frame.minY < window.maxY && target.frame.minY > window.minY
        }
        wait(for: [expectation(for: jumped, evaluatedWith: nil)], timeout: 5)
    }

    // MARK: - Renaming and folders

    private func row(_ title: String) -> XCUIElement { notesList.staticTexts[title] }
    private var renameField: XCUIElement { app.descendants(matching: .any)["renameField"] }

    private func typeName(_ name: String) {
        XCTAssertTrue(renameField.waitForExistence(timeout: 5))
        renameField.typeKey("a", modifierFlags: .command)
        renameField.typeText(name + "\r")
    }

    func testRenameANoteFromItsContextMenu() {
        launch(seeding: ["old name.md": seedNote("kept text")])
        openNote("old name")
        row("old name").rightClick()
        app.menuItems["Rename"].click()
        typeName("Fresh name")

        XCTAssertTrue(row("Fresh name").waitForExistence(timeout: 5))
        XCTAssertFalse(row("old name").exists)
        XCTAssertEqual(app.windows.firstMatch.title, "Fresh name")
        XCTAssertEqual(editor.value as? String, "kept text")
    }

    func testRenameRejectsANameThatIsTaken() {
        launch(seeding: ["a.md": seedNote("1"), "b.md": seedNote("2")])
        row("b").rightClick()
        app.menuItems["Rename"].click()
        typeName("a")

        XCTAssertTrue(app.staticTexts["“a” already exists here. Choose a different name."].waitForExistence(timeout: 5))
        app.buttons["OK"].click()
        XCTAssertTrue(row("b").waitForExistence(timeout: 5))
    }

    func testCreateAFolderAndMoveANoteIntoIt() {
        launch(seeding: ["plan.md": seedNote("x")])
        app.buttons["newFolderButton"].click()
        typeName("Work")
        XCTAssertTrue(row("Work").waitForExistence(timeout: 5))

        row("plan").rightClick()
        let moveTo = app.menuItems["Move to"]
        XCTAssertTrue(moveTo.waitForExistence(timeout: 5))
        moveTo.hover() // open the submenu before clicking into it
        let work = app.menuItems["Work"]
        let ready = NSPredicate { _, _ in work.exists && work.isHittable }
        wait(for: [expectation(for: ready, evaluatedWith: nil)], timeout: 5)
        // XCTest sometimes clicks a submenu item before it takes clicks; the
        // menu then stays open, so click again.
        for _ in 0..<3 where work.exists {
            work.click()
            _ = work.waitForNonExistence(timeout: 2)
        }
        XCTAssertFalse(work.exists, "Move to ▸ Work didn't take the click")

        // The note now lives inside Work (indented under it); collapsing the folder hides it.
        let indented = NSPredicate { _, _ in self.row("plan").frame.minX > self.row("Work").frame.minX }
        wait(for: [expectation(for: indented, evaluatedWith: nil)], timeout: 5)
        notesList.disclosureTriangles.firstMatch.click()
        XCTAssertTrue(row("plan").waitForNonExistence(timeout: 5))
    }

    func testNewNoteFromAFoldersContextMenuGoesIntoThatFolder() {
        launch()
        app.buttons["newFolderButton"].click()
        typeName("Ideas")
        row("Ideas").rightClick()
        app.menuItems["New Note in Folder"].click()
        XCTAssertTrue(editor.waitForExistence(timeout: 5))

        notesList.disclosureTriangles.firstMatch.click() // collapse Ideas
        XCTAssertEqual(notesList.cells.count, 1, "the new note should be inside the collapsed folder")
    }

    // MARK: - Sidebar toolbar, icons, dates, paths

    func testHidingTheSidebarHidesItsButtonsWithoutAnOverflowMenu() {
        launch()
        XCTAssertTrue(app.buttons["newFolderButton"].waitForExistence(timeout: 5))
        app.toolbars.buttons["Hide Sidebar"].click()
        XCTAssertTrue(app.toolbars.buttons["Show Sidebar"].waitForExistence(timeout: 5))

        let folder = app.buttons["newFolderButton"]
        XCTAssertFalse(folder.exists && folder.isHittable, "folder button left behind")
        let overflow = app.toolbars.buttons.matching(NSPredicate(format: "identifier CONTAINS[c] 'overflow' OR label CONTAINS[c] 'more'"))
        XCTAssertEqual(overflow.count, 0, "toolbar overflow (») shown")

        app.toolbars.buttons["Show Sidebar"].click()
        XCTAssertTrue(app.buttons["newFolderButton"].waitForExistence(timeout: 5))
    }

    func testNewNoteAndEditorModeUseDifferentIcons() {
        launch()
        let newNote = app.buttons["newNoteButton"]
        XCTAssertTrue(newNote.waitForExistence(timeout: 5))
        let editorMode = app.buttons["viewMode.edit"]
        XCTAssertTrue(editorMode.exists)
        XCTAssertNotEqual(newNote.screenshot().pngRepresentation, editorMode.screenshot().pngRepresentation)
    }

    // MARK: Search all notes

    func testSearchAllNotesFindsTextAndOpensTheNoteAtTheMatch() {
        launch(seeding: [
            "alpha.md": seedNote("nothing here"),
            "beta.md": seedNote("first line\nthe Needle is here"),
            "needles and pins.md": seedNote("title only"),
        ])
        openNote("alpha")
        app.typeKey("l", modifierFlags: [.command, .shift])
        let field = app.textFields["searchAllField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        app.typeText("needle")

        let snippet = app.buttons["searchSnippet"].firstMatch
        XCTAssertTrue(snippet.waitForExistence(timeout: 5), "content match not listed")
        XCTAssertTrue(app.buttons["searchResult.needles and pins"].exists, "file-name match not listed")
        XCTAssertFalse(app.buttons["searchResult.alpha"].exists)

        snippet.click()
        let opened = NSPredicate { _, _ in self.editorText.contains("the Needle is here") }
        wait(for: [expectation(for: opened, evaluatedWith: nil)], timeout: 5)
    }

    func testSearchAllOpensFromItsButtonAndClosesWithXOrTheShortcut() {
        launch(seeding: ["a.md": seedNote("x")])
        let field = app.textFields["searchAllField"]
        XCTAssertFalse(field.exists, "search starts hidden")

        app.buttons["searchAllButton"].click()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        app.typeText("zzz")
        XCTAssertTrue(app.outlines["searchResults"].waitForExistence(timeout: 5))
        app.buttons["closeSearchAll"].click()
        XCTAssertTrue(field.waitForNonExistence(timeout: 5))
        XCTAssertTrue(row("a").waitForExistence(timeout: 5), "notes list not back")

        app.typeKey("l", modifierFlags: [.command, .shift])
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        app.typeKey("l", modifierFlags: [.command, .shift])
        XCTAssertTrue(field.waitForNonExistence(timeout: 5), "the shortcut should close it too")
    }

    // MARK: Formatting bar and toolbar buttons

    /// Turns on the formatting bar and the Settings and Print buttons (all off by default).
    private func showAllChrome() {
        app.launchArguments += ["-showFormatBar", "YES", "-showSettingsButton", "YES", "-showPrintButton", "YES"]
    }

    func testFormattingBarSettingsAndPrintButtonsAreOffByDefault() {
        launch(seeding: ["f.md": seedNote("Hello")])
        openNote("f")
        XCTAssertFalse(app.buttons["formatBar.bold"].exists)
        XCTAssertFalse(app.buttons["settingsButton"].exists)
        XCTAssertFalse(app.buttons["printButton"].exists)
    }

    func testFormatBarIsInTheToolbarBetweenTheTitleAndTheViewButtons() {
        showAllChrome()
        launch(seeding: ["f.md": seedNote("Hello")])
        openNote("f")
        let bold = app.toolbars.buttons["formatBar.bold"]
        XCTAssertTrue(bold.waitForExistence(timeout: 5), "not in the toolbar")
        XCTAssertLessThan(bold.frame.maxX, app.buttons["viewMode.edit"].frame.minX)
        XCTAssertGreaterThan(bold.frame.minX, editor.frame.minX)
        showPreviewOnly()
        XCTAssertTrue(bold.waitForNonExistence(timeout: 5), "shown without the editor")
    }

    func testFormatBarButtonsFormatTheSelection() {
        showAllChrome()
        launch(seeding: ["f.md": seedNote("Hello")])
        openNote("f")
        editor.click()
        editor.typeKey("a", modifierFlags: .command)
        app.buttons["formatBar.bold"].click()
        XCTAssertEqual(editorText, "**Hello**")
        app.buttons["formatBar.italic"].click()
        XCTAssertEqual(editorText, "***Hello***")
        app.buttons["formatBar.bulletList"].click()
        XCTAssertEqual(editorText, "- ***Hello***")
    }

    func testSettingsShowAndHideTheFormatBarAndTheSettingsAndPrintButtons() {
        // No launch arguments here: they would override what Settings saves.
        launch(seeding: ["f.md": seedNote("Hello")])
        openNote("f")
        app.typeKey(",", modifierFlags: .command)
        let generalTab = app.toolbars.buttons["General"]
        XCTAssertTrue(generalTab.waitForExistence(timeout: 5), "Settings didn't open")
        generalTab.click()
        let toggles = ["showFormatBarToggle", "showSettingsButtonToggle", "showPrintButtonToggle"]
        XCTAssertTrue(app.checkBoxes[toggles[0]].waitForExistence(timeout: 5))
        func allShown(_ shown: Bool) -> NSPredicate {
            NSPredicate { _, _ in
                ["formatBar.bold", "settingsButton", "printButton"].allSatisfy { self.app.buttons[$0].exists == shown }
            }
        }

        for t in toggles { app.checkBoxes[t].click() }
        wait(for: [expectation(for: allShown(true), evaluatedWith: nil)], timeout: 5)
        for t in toggles { app.checkBoxes[t].click() }
        wait(for: [expectation(for: allShown(false), evaluatedWith: nil)], timeout: 5)
    }

    func testGlobalNewNoteShortcutIsInTheShortcutsSettings() {
        // The default, whatever this Mac's own QuickNotes is set to.
        let json = #"{"keyCode":16,"carbonModifiers":768,"keyName":"Y"}"#
        let hex = Data(json.utf8).map { String(format: "%02x", $0) }.joined()
        app.launchArguments += ["-globalShortcut", "<\(hex)>"]
        launch()
        app.typeKey(",", modifierFlags: .command)
        let generalTab = app.toolbars.buttons["General"]
        XCTAssertTrue(generalTab.waitForExistence(timeout: 5))
        generalTab.click()
        XCTAssertTrue(app.descendants(matching: .any)["dateFormatPicker"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["shortcut.globalNewNote"].exists, "should not be under General")

        app.toolbars.buttons["Shortcuts"].click()
        let recorder = app.buttons["shortcut.globalNewNote"]
        XCTAssertTrue(recorder.waitForExistence(timeout: 5))
        XCTAssertEqual(recorder.label, "⇧⌘Y")

        // A combination QuickNotes already uses is refused.
        recorder.click()
        app.typeKey("b", modifierFlags: .command)
        XCTAssertTrue(app.staticTexts["⌘B is already used by Bold."].waitForExistence(timeout: 5))
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertEqual(recorder.label, "⇧⌘Y")
    }

    func testViewMenuShowsAndHidesTheFormattingBar() {
        newNoteAfterLaunch("x")
        XCTAssertFalse(app.buttons["formatBar.bold"].exists)
        // The menu bar can be hidden while tests run, so use the item's shortcut
        // and check the item's title follows.
        XCTAssertTrue(app.menuItems["Show Formatting Bar"].exists)
        app.typeKey("b", modifierFlags: [.command, .shift])
        XCTAssertTrue(app.buttons["formatBar.bold"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.menuItems["Hide Formatting Bar"].waitForExistence(timeout: 5))
        app.typeKey("b", modifierFlags: [.command, .shift])
        XCTAssertTrue(app.buttons["formatBar.bold"].waitForNonExistence(timeout: 5))
    }

    func testAppShortcutsAreListedAndCanBeChanged() {
        launch()
        app.typeKey(",", modifierFlags: .command)
        let tab = app.toolbars.buttons["Shortcuts"]
        XCTAssertTrue(tab.waitForExistence(timeout: 5))
        tab.click()
        for id in ["newNote", "find", "editorOnly", "sidebar", "outline", "formatBar"] {
            XCTAssertTrue(app.buttons["shortcut.app.\(id)"].waitForExistence(timeout: 5), "\(id) not listed")
        }
        let recorder = app.buttons["shortcut.app.newFolder"]
        XCTAssertEqual(recorder.label, "⇧⌘N")
        recorder.click()
        app.typeKey("j", modifierFlags: .command)
        XCTAssertEqual(recorder.label, "⌘J")
        app.windows.containing(.button, identifier: "shortcut.app.newFolder").firstMatch
            .typeKey("w", modifierFlags: .command)

        app.typeKey("j", modifierFlags: .command)
        XCTAssertTrue(renameField.waitForExistence(timeout: 5), "⌘J didn't make a folder")
    }

    func testDatesCanBeHiddenInTheNotesList() {
        app.launchArguments += ["-noteDateFormat", "dayFirst"]
        launch(seeding: ["a.md": seedNote("x")])
        let f = DateFormatter()
        f.dateFormat = "dd/MM/yyyy"
        let date = notesList.staticTexts[f.string(from: Date())]
        XCTAssertTrue(date.waitForExistence(timeout: 5))

        app.typeKey(",", modifierFlags: .command)
        let generalTab = app.toolbars.buttons["General"]
        XCTAssertTrue(generalTab.waitForExistence(timeout: 5))
        generalTab.click()
        let toggle = app.checkBoxes["showDatesToggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        toggle.click()
        XCTAssertTrue(date.waitForNonExistence(timeout: 5))
        XCTAssertTrue(row("a").exists)
    }

    func testNotesAndFoldersCanBeShownInFinder() {
        launch(seeding: ["a.md": seedNote("x")])
        row("a").rightClick()
        XCTAssertTrue(app.menuItems["Show in Finder"].waitForExistence(timeout: 5))
        app.typeKey(.escape, modifierFlags: [])
        app.buttons["newFolderButton"].click()
        typeName("Work")
        XCTAssertTrue(row("Work").waitForExistence(timeout: 5))
        row("Work").rightClick()
        XCTAssertTrue(app.menuItems["Show in Finder"].waitForExistence(timeout: 5))
        app.typeKey(.escape, modifierFlags: [])
    }

    func testDateFormatSettingChangesTheSidebarDates() {
        app.launchArguments += ["-noteDateFormat", "dayFirst"]
        launch(seeding: ["a.md": seedNote("x")])
        let f = DateFormatter()
        f.dateFormat = "dd/MM/yyyy"
        XCTAssertTrue(notesList.staticTexts[f.string(from: Date())].waitForExistence(timeout: 5))
    }

    func testContextMenuShowsAndCopiesTheFullPath() {
        launch(seeding: ["where.md": seedNote("x")])
        row("where").rightClick()
        app.menuItems["Show Full Path"].click()
        let path = app.staticTexts.containing(NSPredicate(format: "value ENDSWITH %@", "/where.md")).firstMatch
        XCTAssertTrue(path.waitForExistence(timeout: 5), "path not shown")
        let shown = path.value as? String ?? ""
        XCTAssertTrue(shown.hasPrefix("/"), "not a full path: \(shown)")
        app.buttons["OK"].click()

        NSPasteboard.general.clearContents()
        row("where").rightClick()
        app.menuItems["Copy Full Path"].click()
        let copied = NSPredicate { _, _ in NSPasteboard.general.string(forType: .string) == shown }
        wait(for: [expectation(for: copied, evaluatedWith: nil)], timeout: 5)
    }

    // MARK: - Formatting shortcuts

    private func newNote(typing text: String) {
        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.typeText(text)
    }

    private var editorText: String { editor.value as? String ?? "" }

    func testCommandOneAndTwoMakeHeadings() {
        newNoteAfterLaunch("Title")
        app.typeKey("1", modifierFlags: .command)
        XCTAssertEqual(editorText, "# Title")
        app.typeKey("2", modifierFlags: .command)
        XCTAssertEqual(editorText, "## Title")
    }

    private func newNoteAfterLaunch(_ text: String) {
        launch()
        newNote(typing: text)
    }

    func testCommandBBoldsTheSelectionAndUndoRestoresIt() {
        newNoteAfterLaunch("make me bold")
        editor.typeKey(.leftArrow, modifierFlags: [.shift, .option]) // select "bold"
        app.typeKey("b", modifierFlags: .command)
        XCTAssertEqual(editorText, "make me **bold**")
        app.typeKey("z", modifierFlags: .command)
        XCTAssertEqual(editorText, "make me bold")
    }

    func testListShortcutsFromTheFormatMenu() {
        newNoteAfterLaunch("milk")
        app.typeKey("8", modifierFlags: [.command, .shift])
        XCTAssertEqual(editorText, "- milk")
        XCTAssertTrue(app.menuBars.menuBarItems["Format"].menuItems["Task List"].exists, "missing from Format menu")
        app.typeKey("9", modifierFlags: [.command, .shift])
        XCTAssertEqual(editorText, "- [ ] milk")
        app.typeKey(".", modifierFlags: [.command, .shift])
        XCTAssertEqual(editorText, "> - [ ] milk")
    }

    func testTableDialogInsertsTheRequestedSize() {
        newNoteAfterLaunch("")
        app.typeKey("t", modifierFlags: [.command, .shift])
        let columns = app.textFields["tableColumns"]
        XCTAssertTrue(columns.waitForExistence(timeout: 5), "table dialog didn't open")
        columns.doubleClick()
        columns.typeText("2")
        let rows = app.textFields["tableRows"]
        rows.doubleClick()
        rows.typeText("4")
        app.buttons["insertTable"].click()

        let lines = editorText.split(separator: "\n", omittingEmptySubsequences: false).filter { !$0.isEmpty }
        XCTAssertEqual(lines.count, 5, "header + separator + 3 body rows:\n\(editorText)")
        XCTAssertEqual(lines.first, "| Column 1 | Column 2 |")
    }

    func testChangedShortcutIsUsedInTheEditor() {
        newNoteAfterLaunch("word")
        app.typeKey(",", modifierFlags: .command)
        let settings = app.windows.containing(.button, identifier: "shortcut.bold").firstMatch
        let tab = app.toolbars.buttons["Shortcuts"]
        if tab.waitForExistence(timeout: 5) { tab.click() }
        let recorder = app.buttons["shortcut.bold"]
        XCTAssertTrue(recorder.waitForExistence(timeout: 5))
        recorder.click()
        app.typeKey("j", modifierFlags: .command)
        XCTAssertEqual(recorder.label, "⌘J")
        settings.typeKey("w", modifierFlags: .command)

        editor.click()
        editor.typeKey(.leftArrow, modifierFlags: [.shift, .option])
        app.typeKey("j", modifierFlags: .command)
        XCTAssertEqual(editorText, "**word**")
    }

    // MARK: - Find and replace

    private var findField: XCUIElement { app.searchFields["findField"] }
    private var findCount: XCUIElement { app.staticTexts["findCount"] }

    func testFindShowsMatchCountAndStepsThroughMatches() {
        newNoteAfterLaunch("cat Cat cat dog")
        app.typeKey("f", modifierFlags: .command)
        XCTAssertTrue(findField.waitForExistence(timeout: 5), "find bar didn't open")
        findField.typeText("cat")
        XCTAssertEqual(findCount.value as? String, "1 of 3")

        app.buttons["findNext"].click()
        XCTAssertEqual(findCount.value as? String, "2 of 3")
        app.buttons["findNext"].click()
        app.buttons["findNext"].click()
        XCTAssertEqual(findCount.value as? String, "1 of 3", "wraps around")
        app.buttons["findPrevious"].click()
        XCTAssertEqual(findCount.value as? String, "3 of 3")

        app.descendants(matching: .any)["matchCase"].firstMatch.click() // stays on the same "cat"
        XCTAssertEqual(findCount.value as? String, "2 of 2")
    }

    func testFindBarSitsAtTheTopRightOfTheEditor() {
        newNoteAfterLaunch("x")
        app.typeKey("f", modifierFlags: .command)
        XCTAssertTrue(findField.waitForExistence(timeout: 5))
        let bar = findField.frame, area = editor.frame
        XCTAssertGreaterThan(bar.midX, area.midX, "should be on the right")
        XCTAssertLessThan(bar.minY - area.minY, 80, "should be at the top")
    }

    func testReplaceAndReplaceAll() {
        newNoteAfterLaunch("cat Cat cat")
        app.typeKey("f", modifierFlags: [.command, .shift])
        XCTAssertTrue(findField.waitForExistence(timeout: 5))
        findField.typeText("cat")
        let replace = app.searchFields["replaceField"]
        replace.click()
        replace.typeText("dog")

        app.buttons["replaceOne"].click()
        XCTAssertEqual(editorText, "dog Cat cat")

        app.descendants(matching: .any)["matchCase"].firstMatch.click()
        app.buttons["replaceAll"].click()
        XCTAssertEqual(editorText, "dog Cat dog")
        XCTAssertEqual(findCount.value as? String, "No results")

        app.typeKey("z", modifierFlags: .command)
        XCTAssertEqual(editorText, "dog Cat cat", "replace all is one undo step")
    }

    func testPrintButtonOpensThePrintPanel() {
        showAllChrome()
        launch(seeding: ["p.md": seedNote("# Hello")])
        XCTAssertFalse(app.buttons["printButton"].isEnabled, "nothing to print yet")
        openNote("p")
        app.buttons["printButton"].click()
        XCTAssertTrue(app.sheets.firstMatch.waitForExistence(timeout: 10), "print panel didn't open")
        app.sheets.firstMatch.buttons["Cancel"].click()
    }

    func testCloseButtonIsFullyVisibleWithReplaceShown() {
        newNoteAfterLaunch("x")
        app.typeKey("f", modifierFlags: [.command, .shift])
        XCTAssertTrue(findField.waitForExistence(timeout: 5))
        let close = app.buttons["closeFind"]
        XCTAssertTrue(close.isHittable)
        XCTAssertLessThanOrEqual(close.frame.maxX, editor.frame.maxX, "close button cut off")
        XCTAssertGreaterThan(close.frame.width, 10, "close button squeezed")
        close.click()
        XCTAssertTrue(findField.waitForNonExistence(timeout: 5))
    }

    func testEscapeClosesTheFindBar() {
        newNoteAfterLaunch("x")
        app.typeKey("f", modifierFlags: .command)
        XCTAssertTrue(findField.waitForExistence(timeout: 5))
        findField.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(findField.waitForNonExistence(timeout: 5))
    }

    // MARK: - Printing

    func testPrintOpensThePrintPanelForTheRenderedNote() {
        launch(seeding: ["doc.md": seedNote("# Printable")])
        openNote("doc")
        app.typeKey("p", modifierFlags: .command)
        let panel = app.sheets.firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 10), "print panel didn't open")
        panel.buttons["Cancel"].click()
    }
}
