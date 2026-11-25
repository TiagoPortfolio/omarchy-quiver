# Scratchpad for Omarchy

![Scratchpad](preview.png)

Keep the prompts, replies and snippets you reuse every day one shortcut away.
Press the shortcut, type a few letters, and Enter copies the note. You can
write, edit, pin and delete notes without leaving the popover.

## Install

```sh
omarchy plugin add https://github.com/TiagoPortfolio/omarchy-scratchpad.git --enable
```

Omarchy plugins cannot add keybindings themselves, so add one to
`~/.config/hypr/bindings.lua`:

```lua
o.bind("SUPER + ALT + P", "Scratchpad notes", { panel = "tiagoportfolio.scratchpad" })
```

Run `omarchy menu keybindings --print` first if you want to pick another key.
`SUPER + S` is Hyprland's own window scratchpad, so it is not used here.

You can also open it from a terminal or script:

```sh
omarchy-shell shell toggle tiagoportfolio.scratchpad '{}'
```

## Use it

| Key | In the list |
|---|---|
| Type | Search. Every word must appear in the note, in any order. |
| Enter | Copy the note and close |
| Shift+Enter | Copy the note, close, and paste it into the window you came from |
| Ctrl+C | Copy the note and keep the scratchpad open |
| Up, Down, Tab | Move between notes |
| Ctrl+N | New note |
| Ctrl+E | Edit the note |
| Ctrl+P | Pin or unpin the note. Pinned notes stay at the top. |
| Delete | Delete the note, after you confirm |
| Esc | Clear the search, then close |

| Key | In the editor |
|---|---|
| Esc or Ctrl+S | Save and go back to the list |
| Ctrl+Enter | Save, copy and close |

Clicking a note copies it and closes the scratchpad. The buttons at the bottom
copy, edit, pin and delete the selected note. Clicking outside the card while
you are editing saves the note first.

The first line of a note is its title. Saving an empty note never deletes it;
use Delete for that.

## Where your notes live

Notes are saved in `$XDG_DATA_HOME/omarchy-scratchpad/notes.json`, which is
`~/.local/share/omarchy-scratchpad/notes.json` on most systems. The scratchpad
picks up changes to that file while it runs, so you can sync it between machines
with a tool such as Syncthing.

To import notes, write the file by hand. A plain list of strings works:

```json
["Code review\nReview this branch against our standards.", "Standup\nYesterday:\nToday:"]
```

The scratchpad adds ids and timestamps the next time it saves. If the file is
not valid JSON, the scratchpad shows a warning and saves nothing until you fix
it, so a typo never wipes your notes.

It holds up to 500 notes of up to 64 KB each.

## Privacy

The plugin makes no network requests. Copying uses `wl-copy`, and pasting
sends Shift+Insert with `wtype`. Both come with Omarchy, as does `jq`, which
reads the note being copied. Note text is never passed on a command line.

## Develop

```sh
node --test tests/*.test.js
omarchy plugin validate .
```

The tests cover the note store, the copy script (with fake `wl-copy` and
`wtype`), and that every QML `Text` renders plain text.

## License

MIT
