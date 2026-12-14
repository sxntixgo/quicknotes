# QuickNotes

A minimal Markdown notes app for macOS: a sidebar of notes and folders, an
editor that styles Markdown as you type, a rendered preview, an outline of
headings, and a global shortcut to start a note from any app.

Notes are plain `.md` files in a folder, so any other editor can open them.

## Download

Get `QuickNotes-1.2.1.dmg` from the
[latest release](https://github.com/sxntixgo/quicknotes/releases/latest),
open it and drag QuickNotes to Applications. Requires **macOS 15.7** or later.

The app isn't notarized (it has no Developer ID signature). The first time you
open it, macOS blocks it: go to **System Settings → Privacy & Security** and
click **Open Anyway**. Or, after copying it to Applications, clear the
quarantine flag in Terminal:

```sh
xattr -dr com.apple.quarantine /Applications/QuickNotes.app
```

## Features

- **One main window:** notes and folders on the left, the editor in the
  middle, and an outline of headings on the right (hidden at first;
  toolbar button or **⇧⌘O**). Click a heading to jump to it. **⇧⌘D** (or the
  toolbar's sidebar button) shows or hides the sidebar. QuickNotes reopens the
  note you last had open in each vault.
- **New notes:** **⌘N** (or the pencil beside the vault name) creates a note in the open
  note's folder. The global shortcut (default **⇧⌘Y**) does the same from any
  app and brings QuickNotes to the front with the caret in the new note.
- **Folders:** **⇧⌘N** or the folder button beside the vault name makes a folder (a real
  subfolder, one level deep). Drag notes onto a folder, or right-click a note
  → **Move to**. Right-click a folder for **New Note in Folder**, **Rename**,
  **Show in Finder** and **Move to Trash**.
- **Search all notes:** the magnifying glass beside the vault name, or
  **⇧⌘L**, opens a search field that looks through every note's name and text,
  ignoring case and accents. Results show the matching lines; click one to
  open the note with that match selected. × , Esc or **⇧⌘L** again closes it.
- **Vaults:** a vault is a root folder of notes; its subfolders are the
  sidebar's folders. Switch vaults from the menu at the top of the sidebar, and
  add, rename or remove them there or in **Settings → General**. Removing a
  vault never deletes files.
- **Right-click a note** for **Rename**, **Move to**, **Show in Finder**,
  **Show Full Path**, **Copy Full Path** and **Move to Trash**.
- **Editor:** styles headings, bold, italic, strikethrough, code, quotes,
  lists, links and fenced code blocks as you type. Files stay plain text.
- **Formatting bar** in the toolbar, between the note's name and the view
  buttons (off at first): headings menu, bold, italic,
  strikethrough, lists, task list, quote, link, image, inline code, code block
  and table. Hover a button to see its shortcut. Show or hide it from **View →
  Show/Hide Formatting Bar** (**⇧⌘B**) or in Settings.
- **Styles:** fonts and colours for the editor and the preview, plus light or
  dark. Pick one of the built-in styles (Default, Sepia, Midnight, High
  Contrast) in **Settings → Styles**, or click **Duplicate** to make your own.
- **Paste images:** pasting an image (a screenshot, an image copied from a
  browser, or image files copied in Finder) saves it as a file beside the note
  and inserts a link, such as `![image](pasted-image-20261208-140305.png)`.
  Copied text always pastes as text, even when the app also put a picture of
  it on the clipboard (spreadsheets do). Undoing the paste removes the link
  but keeps the file.
- **Preview:** switch with the toolbar control or **⇧⌘E** (editor only),
  **⇧⌘S** (editor and preview side by side), **⇧⌘P** (preview only). It renders
  tables, images (paths relative to the note, or to the notes folder, or
  `https://` URLs),
  task lists, in-page links (`[see below](#heading-name)`, or give a heading an
  exact name with `## Heading {#name}`) and code blocks with syntax colouring.
- **Code highlighting:** swift, python, javascript/typescript, json, yaml,
  bash/sh, sql, html/xml, css, c/c++/objective-c, go, rust, java, kotlin, ruby
  and diff.
- **Format shortcuts** (Format menu):

  | Shortcut | Format | Shortcut | Format |
  |---|---|---|---|
  | ⌘1–⌘6 | Heading 1–6 | ⇧⌘8 | Bulleted list |
  | ⌘0 | Normal text | ⇧⌘7 | Numbered list |
  | ⌘B | Bold | ⇧⌘9 | Task list |
  | ⌘I | Italic | ⇧⌘. | Quote |
  | ⇧⌘X | Strikethrough | ⇧⌘C | Code block |
  | ⌘E | Inline code | ⇧⌘- | Horizontal rule |
  | ⌘K | Link | ⇧⌘T | Table (asks for columns and rows) |
  | ⇧⌘I | Image | | |

  Each one toggles: apply it again to remove the formatting.
- **Find and replace:** **⌘F** (find) or **⇧⌘F** (find and replace) opens a
  bar at the top right of the editor: the search field, **Aa** (match case),
  previous and next match, the match count ("2 of 3") and close (×). The
  replace row sits under it with **Replace** and **Replace All**. Return or
  **⌘G** goes to the next match, **⇧⌘G** to the previous one; Esc closes it.
- **Print:** **⌘P** (or the toolbar's printer button, if turned on in
  Settings) prints the note as rendered Markdown.
- **Updates:** QuickNotes checks GitHub Releases for a newer version once a
  day (turn it off in **Settings → General**), and from **QuickNotes → Check
  for Updates…**. It only tells you and opens the download page; it never
  installs anything.
- **Menu bar icon:** Show QuickNotes (brings the window forward without a new
  note), New Note, Settings…, Check for Updates… and Quit. Closing the main window
  keeps QuickNotes running in the menu bar.
- **Saving:** automatic, about 0.75 s after you stop typing, and straight away
  when you switch notes, switch apps or quit.

## Settings (⌘,)

- **General:** vaults; whether the notes list shows dates, and their format
  (System, MM/DD/YYYY or DD/MM/YYYY); whether to show the formatting bar and the
  toolbar's Settings (gear) and Print buttons, all off at first; automatic
  update checks.
- **Shortcuts:** every shortcut, grouped as File (New Note, New Folder, Print),
  Find, View (editor, split and preview modes, sidebar, outline, formatting
  bar) and Format, plus the global shortcut. All can be changed: click a
  shortcut and press the new keys (Esc cancels). Combinations already in use
  are refused. All defaults are ⌘key or ⇧⌘key.
- **Styles:** choose a style, or duplicate one and change its name, light or
  dark appearance, editor and preview fonts and sizes, and colours. A colour
  set to **Default** follows the system's light or dark colour.

## Where notes are stored

The built-in **QuickNotes** vault is inside the app's sandbox container:
`~/Library/Containers/<bundle id>/Data/Documents/QuickNotes`.

Add any other folder as a vault (**Add Vault…**). QuickNotes runs in the App
Sandbox, so it keeps a security-scoped bookmark to each folder you add, which
lets it reopen the folder after a restart.

## Building

1. Open `QuickNotes.xcodeproj` in Xcode 27 or later. Xcode fetches the one
   dependency, [swift-markdown](https://github.com/swiftlang/swift-markdown)
   (and its cmark-gfm), the first time.
2. Choose the **QuickNotes** scheme and press **⌘R**.

No Accessibility or Input Monitoring permission is needed: the global
shortcut uses the Carbon Event Manager.

From the command line:

```sh
xcodebuild -scheme QuickNotes -configuration Release build
```

## Tests

**⌘U** (or `xcodebuild test -scheme QuickNotes`) runs both test targets:

- **`QuickNotesTests`** (unit): Markdown renderer and its benchmarks, code
  highlighter, editor styling, formatting and shortcuts, formatting bar, find
  and replace, global search, pasting images, vaults, styles, update checks,
  note store (saving, switching, rename, folders, move, trash), date formats,
  menu bar menu.
- **`QuickNotesUITests`** (end to end): launch the app on a throwaway notes
  folder and drive it: single window and ⌘N, editing, outline, preview of
  tables, images, code and in-page links, view modes, renaming, folders,
  format shortcuts, formatting bar, table dialog, find and replace, global
  search, Settings toggles, printing, pasting an image, and the global
  shortcut.

UI tests need Automation Mode (macOS asks for your password once). Don't use
the Mac while they run: other windows coming to the front can steal clicks.
The menu bar icon can't be reached by XCUITest, so `TrayIconTests` covers its
menu in-process.

## Performance

- The editor restyles only the paragraph you're typing in (the whole note only
  when a ```` ``` ```` fence line changes).
- The preview and outline update once typing pauses (about 0.15 s and 0.2 s),
  and the preview renders off the main thread.
- Preview images load from disk through an internal `qn-asset://` URL instead
  of being embedded in the HTML.
- The preview is rendered with swift-markdown (cmark-gfm). On a 200 KB note
  it takes about 45 ms in a Release build, against 65 ms for the hand-written
  parser it replaced, with the same HTML size.
- `EditorStylerTests` checks incremental styling against a full restyle.
  `MarkdownRendererPerfTests` compares the renderer with the old one (kept in
  the tests as `LegacyMarkdownRenderer`) on 10, 50 and 200 KB notes and a note
  with a 2 MB image, and fails if it gets slower. Both log timings to
  `qn-perf.txt` in the test host's temporary folder.

## Project layout

| Path | What's there |
|---|---|
| `QuickNotes/` | App source; `AppIcon.icon` is the app icon (Icon Composer), `Assets.xcassets/MenuBarIcon` the menu bar glyph |
| `QuickNotesTests/` | Unit tests (Swift Testing) |
| `QuickNotesUITests/` | End-to-end tests (XCUITest) |
