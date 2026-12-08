# QuickNotes

A minimal Markdown notes app for macOS: a sidebar of notes and folders, an
editor that styles Markdown as you type, a rendered preview, an outline of
headings, and a global shortcut to start a note from any app.

Notes are plain `.md` files in a folder, so any other editor can open them.

## Download

Get `QuickNotes-1.0.dmg` from the
[latest release](https://github.com/sxntixgo/quicknotes/releases/latest),
open it and drag QuickNotes to Applications. Requires **macOS 27.2** or later.

The app isn't notarized (it has no Developer ID signature). The first time you
open it, macOS blocks it: go to **System Settings → Privacy & Security** and
click **Open Anyway**.

## Features

- **One main window:** notes and folders on the left, the editor in the
  middle, and an outline of headings on the right (hidden at first;
  toolbar button or **⇧⌘O**). Click a heading to jump to it.
- **New notes:** **⌘N** (or the sidebar's pencil) creates a note in the open
  note's folder. The global shortcut (default **⇧⌘Y**) does the same from any
  app and brings QuickNotes to the front with the caret in the new note.
- **Folders:** **⇧⌘N** or the sidebar's folder button makes a folder (a real
  subfolder, one level deep). Drag notes onto a folder, or right-click a note
  → **Move to**. Right-click a folder for **New Note in Folder**, **Rename**
  and **Move to Trash**.
- **Right-click a note** for **Rename**, **Move to**, **Show Full Path**,
  **Copy Full Path** and **Move to Trash**.
- **Editor:** styles headings, bold, italic, strikethrough, code, quotes,
  lists, links and fenced code blocks as you type. Files stay plain text.
- **Preview:** switch with the toolbar control or **⇧⌘E** (editor only),
  **⇧⌘S** (editor and preview side by side), **⇧⌘P** (preview only). It renders
  tables, images (paths relative to the notes folder, or `https://` URLs),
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
  bar at the top right of the editor. Return or **⌘G** goes to the next match,
  **⇧⌘G** to the previous one; **Aa** toggles match case; **Replace** and
  **All** replace. Esc closes it.
- **Print:** **⌘P** prints the note as rendered Markdown.
- **Menu bar icon:** New Note, Settings… and Quit. Closing the main window
  keeps QuickNotes running in the menu bar.
- **Saving:** automatic, about 0.75 s after you stop typing, and straight away
  when you switch notes, switch apps or quit.

## Settings (⌘,)

- **General:** the notes folder and the date format in the notes list
  (System, MM/DD/YYYY or DD/MM/YYYY).
- **Shortcuts:** change the global shortcut and every Format shortcut. Click a
  shortcut and press the new keys (Esc cancels). Combinations already in use
  are refused. All defaults are ⌘key or ⇧⌘key.

## Where notes are stored

QuickNotes runs in the App Sandbox, so its notes folder is inside the app's
container:
`~/Library/Containers/<bundle id>/Data/Documents/QuickNotes`.

**Settings → Choose Folder…** is limited for now: QuickNotes can read a folder
you pick outside the container but not save to it, and the choice is
forgotten when the app restarts. Choosing your own
root folders is planned (vaults).

## Building

1. Open `QuickNotes.xcodeproj` in Xcode 27 or later.
2. Choose the **QuickNotes** scheme and press **⌘R**.

No Accessibility or Input Monitoring permission is needed: the global
shortcut uses the Carbon Event Manager.

From the command line:

```sh
xcodebuild -scheme QuickNotes -configuration Release build
```

## Tests

**⌘U** (or `xcodebuild test -scheme QuickNotes`) runs both test targets:

- **`QuickNotesTests`** (unit): Markdown renderer, code highlighter, editor
  styling, formatting and shortcuts, find and replace, note store (saving,
  switching, rename, folders, move, trash), date formats, menu bar menu.
- **`QuickNotesUITests`** (end to end): launch the app on a throwaway notes
  folder and drive it: single window and ⌘N, editing, outline, preview of
  tables, images, code and in-page links, view modes, renaming, folders,
  format shortcuts, table dialog, find and replace, printing, and the global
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
- `EditorStylerTests` checks incremental styling against a full restyle and
  logs timings to `qn-perf.txt` in the test host's temporary folder.

## Project layout

| Path | What's there |
|---|---|
| `QuickNotes/` | App source; `AppIcon.icon` is the app icon (Icon Composer), `Assets.xcassets/MenuBarIcon` the menu bar glyph |
| `QuickNotesTests/` | Unit tests (Swift Testing) |
| `QuickNotesUITests/` | End-to-end tests (XCUITest) |
