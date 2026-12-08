# QuickNotes — setup

A minimal macOS notes app: left sidebar of notes, plain-text/Markdown editor,
right collapsible outline of headings, and a global shortcut to start a new
note in a default folder.

## 1. Create the Xcode project
1. Xcode → File → New → Project → **macOS → App**.
2. Product Name: `QuickNotes`. Interface: **SwiftUI**. Language: **Swift**.
   Uncheck Core Data and Tests.
3. Set the deployment target to **macOS 14.0** or later (Project → target →
   General → Minimum Deployments).

## 2. Add these files
Delete the default `ContentView.swift` Xcode generated, then drag all files
from this folder into the project navigator (keep the `Models/` and `Views/`
groups), with **"Copy items if needed"** checked and the app target selected.

Also delete Xcode's default `QuickNotesApp.swift` before adding the one here,
so you don't end up with two `@main` entry points.

## 3. Turn off App Sandbox
Target → **Signing & Capabilities** → remove the **App Sandbox** capability
(click the `×` on it). This app isn't going to the App Store, and without
sandboxing it can freely read/write whatever folder you point it at, with no
extra entitlements or permission prompts.

## 4. Build & run
⌘R. No Accessibility or Input Monitoring permission is needed — the global
shortcut uses the Carbon Event Manager, which works system-wide without it.

## Using it
- First launch creates `~/Documents/QuickNotes` and starts there.
- QuickNotes has **one main window**: sidebar of notes and folders, Markdown
  editor, and an outline of headings (hidden at first; toolbar button or
  **⇧⌘O**).
- **⌘N** (or the sidebar's pencil icon) creates a new note in the open note's
  folder and opens it in the main window's editor. If the window was closed,
  it reopens.
- **Folders (projects):** **⇧⌘N** or the sidebar's folder icon makes a folder
  (a real subfolder of the notes folder; one level deep). Drag notes onto a
  folder, or right-click a note → **Move to**. Right-click a folder for
  **New Note in Folder**, **Rename**, **Move to Trash**.
- **Rename:** right-click a note → **Rename** (or File → Rename Note), type,
  press Return (Esc cancels). Renaming renames the `.md` file.
- The global shortcut (default **⇧⌘Y**, macOS's own "new sticky note"
  shortcut) does the same from *any* app: it brings the main window to the
  front with the caret in the new note.
- Change the global shortcut in **Settings → Shortcuts** (⌘,): click the
  shortcut, press a new combination (Esc cancels). Combinations QuickNotes
  already uses are refused.
- The editor styles Markdown as you type (headings, bold, italic, code,
  quotes, lists, links). Files stay plain `.md` text.
- Click a heading in the outline to jump to it in the editor.
- Notes save automatically ~0.75 s after you stop typing, and immediately
  when you switch notes, switch apps or quit.
- Change the notes folder in **Settings** → **Choose Folder…**.
- **Format menu shortcuts** (change them in Settings → Shortcuts):
  ⌘1–⌘6 headings, ⌘0 normal text, ⌘B bold, ⌘I italic, ⇧⌘X strikethrough,
  ⌘E inline code, ⌘K link, ⇧⌘I image, ⇧⌘8 bulleted list, ⇧⌘7 numbered
  list, ⇧⌘9 task list, ⇧⌘. quote, ⇧⌘C code block, ⇧⌘- horizontal rule,
  ⇧⌘T table (asks for columns and rows; rows include the header). Each one
  toggles: apply it again to remove the formatting. All of QuickNotes's own
  defaults are ⌘key or ⇧⌘key, never ⌃ or ⌥; they follow Typora, Bear,
  GitHub and Google Docs where those fit.
- **Find and replace:** ⌘F (find), ⇧⌘F (find and replace) opens a bar at the
  top right of the editor. Return or ⌘G = next match, ⇧⌘G = previous, **Aa**
  = match case, **Replace** / **All**. Esc closes it.
- **Print:** ⌘P prints the note as rendered Markdown.
- **Preview:** switch with the toolbar control or **⇧⌘E** (editor), **⇧⌘S**
  (editor + preview side by side), **⇧⌘P** (preview only). The preview renders
  tables, images (paths relative to the notes folder, or `https://` URLs),
  in-page links (`[see below](#heading-name)`),
  task lists and fenced code blocks with per-language syntax colouring and a
  language label. Code blocks in the editor are coloured too.
- **Performance:** the editor restyles only the paragraph you're typing in
  (the whole note only when a ```` ``` ```` fence is added or removed). The
  preview and outline catch up once typing pauses (~0.15 s / 0.2 s), and the
  preview renders off the main thread. Preview images load from disk through
  an internal `qn-asset://` URL instead of being embedded in the HTML.
  `EditorStylerTests` checks incremental styling against a full restyle and
  logs timings to `qn-perf.txt` in the test host's temporary folder.
- Highlighted languages: swift, python, javascript/ts, json, yaml, bash/sh,
  sql, html/xml, css, c/c++/objective-c, go, rust, java, kotlin, ruby, diff.
- **App icon** is `QuickNotes/AppIcon.icon` (Icon Composer format; open it
  in Icon Composer to tweak). The menu bar glyph is the `MenuBarIcon`
  template image in `Assets.xcassets`.
- **Menu bar icon:** New Note, Settings…, Quit QuickNotes. Closing the main
  window keeps QuickNotes running in the menu bar.

## Tests
Scheme **QuickNotes** → ⌘U runs both test targets:
- `QuickNotesTests`: Markdown renderer, code highlighter, note store
  (saving, switching, symlinked folders, rename, folders, move, trash),
  menu bar menu and icon.
- `QuickNotesUITests`: end-to-end — launches the app on a throwaway notes
  folder (`-uiTesting`, seeded via `QN_SEED_<file>` env vars) and drives it:
  ⌘N/single window, editing, outline toggle and width, preview of
  tables/images/code and in-page links, modes, renaming, folders.
  The menu bar icon can't be reached by XCUITest on current macOS, so it's
  covered in-process by `TrayIconTests`. Don't use the Mac while UI tests run;
  other windows coming to the front can steal clicks.
