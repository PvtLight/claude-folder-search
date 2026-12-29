# Claude Folder Search

**For people with tons of project folders and tons of open chats in the Claude desktop app.** Press ⌘S, type a few letters of a folder, and you're in its latest chat. No more scrolling.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/folders-dark.png">
  <img src="docs/folders-light.png" width="800" alt="The search window with a long list of project folders on the left, many with dozens of open chats, and the chats of the first folder on the right.">
</picture>

*32 folders and 626 open chats (made-up ones), all a few letters away.*

## Why

I have hundreds of Claude Code chats open at any time. I declutter constantly, but a lot of them have to stay open, because they're watching what they changed in production. Scrolling from the bottom of my sidebar to the top sometimes took me 7 seconds.

There are too many chats to remember their names, but I know which **folder** I want. Claude's own ⌘K looks for chats. This looks for the folder.

### No more folding and unfolding

The folder dropdowns in the sidebar don't fix this. Leave them open and there's a lot to scroll through, even with some of them closed. Collapse them all and you have to open one again to get to a chat. So you keep going back and forth between collapse all and expand all.

Here, every folder is always one line. Press ⌘S wherever you are in the app and you get the collapsed view right away, with the chats of the folder you're on next to it. Your sidebar stays exactly how you left it.

### Type a few letters

Type "web", and 32 folders become 6:

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/search-dark.png">
  <img src="docs/search-light.png" width="800" alt="Typing “web” leaves six folders on the left and shows the open chats of the first one on the right.">
</picture>

It's a small, native Mac app that sits in the menu bar.

## How to use it

| Do this | What happens |
|---|---|
| **⌘S** in Claude | The search opens at your mouse pointer. The folder you were in last is on top. |
| Type a few letters | Only the matching folders stay. |
| **Return**, or click a folder | Opens the folder's top chat: the one with the latest activity. Pinned chats are skipped, because Claude keeps those in its own Pinned section. |
| Rest the mouse on a folder | Shows its open chats. Click any of them. |
| **→** | Goes into the folder, so you can pick a chat with the arrow keys or type to narrow them. |
| **Esc** | Closes the search. |

A blue dot marks a chat with something new since you opened it. If no folder has the name you typed, it finds folders with chats about it instead.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/chats-dark.png">
  <img src="docs/chats-light.png" width="800" alt="Inside a folder: its open chats, newest first, with the third one highlighted.">
</picture>

Prefer a folder to only show its chats? Switch off **Clicking a Folder Opens Its Top Chat** under the folder icon in the menu bar. Switch off **Open at the Mouse Pointer** there to always open it in the middle of Claude instead. You can quit the app there too.

## Install

You need a Mac with Apple silicon, macOS 14 or later, and Xcode's command line tools (`xcode-select --install`).

```bash
git clone https://github.com/PvtLight/claude-folder-search.git
cd claude-folder-search
./build.sh
open "build/Claude Folder Search.app"
```

To have it start with your Mac, switch on **Start at Login** under the folder icon in the menu bar.

## Privacy

- It reads the list of chats Claude keeps on your Mac and never changes it.
- It never uses the network.
- It needs no special macOS permissions.

## Good to know

- ⌘S is only taken while Claude is in front. Every other app saves as usual. Inside Claude, it replaces saving in the file editor and taking a screenshot in the browser and simulator panes.
- Archived chats, side chats and cloud chats aren't listed.
- Claude's chat files are not a public format, so a Claude update can break this. If the list moves, the window tells you. `Sources/Chats.swift` is the place to fix it.

## For developers

`./build.sh` builds the app and runs its self-checks. Two extra commands help with testing, and neither shows anything on screen:

```bash
app="build/Claude Folder Search.app/Contents/MacOS/FolderSearch"
"$app" --list web        # what a search finds in your own chats
"$app" --pictures docs   # redraws the pictures on this page, with made-up chats
```

## License

[MIT](LICENSE). This is an unofficial tool, not made or supported by Anthropic.
