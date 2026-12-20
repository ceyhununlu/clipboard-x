# ClipboardX

Clipboard history for macOS — like Windows’ `Win+V`. Press `⇧⌘V` anywhere, pick
an earlier copy from a popup under your text cursor, and it pastes into the app
you were using.

ClipboardX remembers recent text, rich text, and images; lets you search, pin,
and delete items; has an emoji picker; and lives in the menu bar. Nothing you
copy leaves your Mac.

Requires macOS 15 or later (Apple Silicon or Intel).

![ClipboardX demo — open history, search, select, paste](docs/demo.gif)

## Install

1. Download the latest **`.dmg`** from
   [Releases](https://github.com/ceyhununlu/clipboard-x/releases/latest).
2. Open it and drag **ClipboardX** into **Applications**.
3. Launch the app and grant **Accessibility** when macOS asks (needed for
   auto-paste and placing the popup at the caret).

Updates install automatically after that (or use **Check for Updates…** in the
menu bar). You do not need to download from GitHub again for new versions.

## How to use

| Shortcut | Action |
| --- | --- |
| `⇧⌘V` | Open clipboard history |
| `⌥⌘V` | Paste what is on the clipboard as plain text (formatting removed) |
| `↑` / `↓` | Move through the list |
| `←` / `→` | Move the search caret |
| `Return` | Paste the selected item |
| `⌥Return` | Paste without formatting |
| `⌘1`–`⌘9` | Paste that row |
| `⌘P` | Pin / unpin |
| `⌘⌫` | Delete the selected item |
| Type to search | Filter the history (ignores case and accents) |
| `⌃1` / `⌃2` | Switch between the Clipboard and Emoji tabs |
| `Escape` | Clear search, then close (`⌘W` closes straight away) |

In the **Emoji** tab the arrow keys move through the grid, `Return` pastes the
highlighted emoji, and typing searches by name — including country names for
flags ("japan", "türkiye").

Shortcuts and history size are configurable under **Settings…** in the menu bar
menu. Open at login is available there too. If you hide the menu bar icon, open
ClipboardX again from Applications to get back to Settings.

## Where your data lives

```
~/Library/Application Support/ClipboardX/
  history.json    # previews, timestamps, pins
  blobs/          # payloads (content-addressed)
```

Preferences are stored in standard macOS app settings. History is stored only on
this Mac and is not encrypted (same idea as Windows clipboard history).

Passwords copied from a password manager are skipped: ClipboardX does not record
anything an app marks as concealed or transient (the
[nspasteboard.org](http://nspasteboard.org) convention that 1Password and other
password managers follow). A secret copied from anywhere else is recorded like
any other text — delete that entry (`⌘⌫`) or clear the history.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Coding agents: start with
[AGENTS.md](AGENTS.md).

## License

[MIT](LICENSE)
