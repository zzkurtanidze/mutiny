<p align="center">
  <img src="docs/banner.png" alt="mutiny" width="100%">
</p>

<p align="center">a quiet desktop, built on <a href="https://omarchy.org">omarchy</a>.</p>

---

named after mutiny, the little company in *halt and catch fire*. a few friends in a house, making something they cared about.

## inside

- **sage** — a soft green theme with frosted glass
- **daylight** — the wallpaper changes with the time of day
- **clipboard** — a shelf of everything you copied, images too, with vim keys
- **still** — screenshots you can draw on, pin, blur, or copy the text out of. [more](still)
- **files** — your files, from the keyboard. other apps open it too, to choose a file. [more](files)
- **settings** — everything about the computer in one window. [more](settings)
- **control** — wi-fi, bluetooth, sound, brightness, night light, do not disturb and battery, in one list in the bar
- **battery** — a warning the moment it starts to drain, and it tells you when a charger is plugged in but too weak to keep up
- **workspaces** — the bar shows only the ones with windows in them
- **displays** — resolution, refresh rate, scale, rotation, brightness, in one small window
- **alt tab** — a simple row of your open apps
- **overview** — every workspace as a live picture in a flat grid. h j k l to move, enter to go
- **gestures** — swipe between workspaces, swipe up for the overview
- **boot picker** — two words, `omarchy` and `windows`
- **tmux** — sessions come back after a reboot. along the top edge: the windows of the session you are in. along the bottom: your sessions. after a session's name, a mark for each claude agent in it: a spinner while it works, a dot when it waits for you, a check when it is done, gone once you have looked. click a session or a window to go there, right-click it to rename, close or move it. sessions are numbered: alt + shift + the number goes there, and alt + shift + < or > moves the one you are in. without shift, alt + < or > moves the window you are in. prefix + s looks one up: type a few letters of its name, or of what an agent in it is doing. the same letters find your sesh projects and recent folders, and open one as a session


## install

```bash
git clone https://github.com/zzkurtanidze/mutiny ~/mutiny
~/mutiny/install.sh
```

anything it replaces is kept as `.bak-mutiny`.

also uses the [command bar](https://github.com/Saikomantisu/omarchy-commandbar):

```bash
omarchy plugin add https://github.com/Saikomantisu/omarchy-commandbar --enable --yes
```

the boot picker is optional. set `WIN_ESP_GUID` in `~/.config/mutiny/machine.env`, then run `sage-refind-setup` (`sage-refind-undo` reverts it).

## keys

| | |
|---|---|
| `alt tab` | switch apps |
| `alt shift h` | clipboard |
| `alt shift s` | screenshot |
| `alt shift f` | files |
| `super n` | control |
| `super ctrl d` | displays |
| `super ctrl ↑` | overview |
| tap `super` | command bar |

## saving changes

```bash
mutiny-sync --push "a note"
```

## thanks

[omarchy](https://github.com/basecamp/omarchy) · [hyprland](https://hypr.land) · [quickshell](https://quickshell.outfoxxed.me) · [refind](https://www.rodsbooks.com/refind/) · [tmux-resurrect](https://github.com/tmux-plugins/tmux-resurrect) · [sesh](https://github.com/joshmedeski/sesh) · [inter](https://rsms.me/inter/)

[mit](LICENSE)
