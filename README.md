# Quiver for Omarchy

![Quiver](preview.png)

A scratchpad of the prompts, replies and snippets you reuse every day, one
shortcut away. Press the shortcut, type a few letters, and Enter copies the
note. You can write, edit, pin and delete notes without leaving the popover.

## Install

```sh
omarchy plugin add https://github.com/TiagoPortfolio/omarchy-quiver.git --enable
```

Omarchy plugins cannot add keybindings themselves, so add one to
`~/.config/hypr/bindings.lua`:

```lua
o.bind("SUPER + ALT + P", "Quiver", { panel = "tiagoportfolio.scratchpad" })
```

Run `omarchy menu keybindings --print` first if you want to pick another key.
To open it by tapping Super and Alt together, in either order, bind the
release of each key instead. It fires only when no other key was used, so your
other Super+Alt shortcuts keep working:

```lua
o.bind("SUPER + ALT + Alt_L", "Quiver", { panel = "tiagoportfolio.scratchpad" }, { release = true })
o.bind("SUPER + ALT + Super_L", "Quiver", { panel = "tiagoportfolio.scratchpad" }, { release = true })
```
`SUPER + S` is Hyprland's own window scratchpad, so it is not used here.

You can also open it from a terminal or script:

```sh
omarchy-shell shell toggle tiagoportfolio.scratchpad '{}'
```

## Requirements

Omarchy with its shell, on Hyprland. The plugin uses `wl-copy`, `wtype`, `jq`
and `hyprctl`, which all come with Omarchy. It installs nothing else.

## Remove

```sh
omarchy plugin remove tiagoportfolio.scratchpad
```

Then delete the `SUPER + ALT + P` line from `~/.config/hypr/bindings.lua`.
Removing the plugin keeps your notes. To delete them too:

```sh
rm -r ~/.local/share/omarchy-scratchpad
```

## Use it

| Key | In the list |
|---|---|
| Type | Search. Every word must appear in the note, in any order. |
| Enter | Copy the note and close |
| Shift+Enter | Copy the note, close, and paste it into the window you came from |
| Ctrl+C | Copy the note and keep Quiver open |
| Up, Down, Tab | Move between notes |
| Ctrl+N | New note |
| Ctrl+E | Edit the note |
| Ctrl+P | Pin or unpin the note. Pinned notes stay at the top. |
| Ctrl+K | Turn keep open on or off |
| Delete | Delete the note, after you confirm |
| Esc | Clear the search, then close |

| Key | In the editor |
|---|---|
| Tab, Shift+Tab | Move between the title and the note |
| Esc or Ctrl+S | Save and go back to the list |
| Ctrl+Enter | Save and copy, and close unless keep open is on |

Quiver opens with its first note under the mouse pointer, so one click
copies your top note. Clicking a note copies it and closes Quiver, and the Omarchy OSD
confirms the copy. The
buttons at the bottom copy, edit, pin and delete the selected note. Clicking
outside the card closes Quiver, on any monitor, and saves the note first
if you are editing.

### Keep open

The eye button at the top right, or Ctrl+K, keeps Quiver open after
you copy, like a small floating card. The screen is not dimmed and clicks
outside the card reach the windows below, so you can copy a note, click into
your app, paste, and come back for the next one. Close it with Esc, the
shortcut, or by turning keep open off. Shift+Enter still closes it, because the
paste has to reach the window below. The choice is remembered.

Each note has an optional title and a body. Only the body is copied, so the
title is just a label for finding the note. A note without a title shows the
first line of its body instead. Saving with an empty body never deletes a note;
use Delete for that.

## Where your notes live

Notes are saved in `$XDG_DATA_HOME/omarchy-scratchpad/notes.json`, which is
`~/.local/share/omarchy-scratchpad/notes.json` on most systems. The keep open
choice is saved next to it in `settings.json`. Quiver
picks up changes to that file while it runs, so you can sync it between machines
with a tool such as Syncthing.

To import notes, write the file by hand. A plain list of strings works, and
each string becomes a note without a title:

```json
["Review this branch against our standards.", "Yesterday:\nToday:"]
```

Or give each note a title:

```json
{ "version": 1, "notes": [{ "title": "Code review", "text": "Review this branch against our standards." }] }
```

Quiver adds ids and timestamps the next time it saves. If the file is
not valid JSON, Quiver shows a warning and saves nothing until you fix
it, so a typo never wipes your notes.

It holds up to 500 notes of up to 64 KB each.

## Privacy

The plugin makes no network requests. Copying uses `wl-copy`, and pasting
sends Shift+Insert with `wtype`. Both come with Omarchy, as does `jq`, which
reads the note being copied. It asks `hyprctl` where the pointer is when it
opens. Note text is never passed on a command line.

## Develop

```sh
node --test tests/*.test.js
omarchy plugin validate .
```

The tests cover the note store, the copy script (with fake `wl-copy` and
`wtype`), and that every QML `Text` renders plain text.

## License

MIT
