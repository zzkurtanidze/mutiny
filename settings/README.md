# settings

Everything about this computer in one window, in the colors of the Omarchy theme.

    bin/build      compile
    bin/test       test without a display, against fake tools
    bin/install    install for this user ("bin/install remove" undoes it)

    settings             open it
    settings sound       open it on a page
    settings --help      the names of the pages

Pages, under four headings in the list on the left:

- connections: wi-fi, network, bluetooth
- devices: displays, sound, power, mouse & touchpad, keyboard, printers
- desktop: appearance, windows, default apps, notifications, accessibility
- system: privacy & security, sharing, users & accounts, date & time,
  language & region, about

Each page is a few cards of rows. What is on the right of a row says what it
does: a switch, a slider, a few choices side by side, a button that opens a
list, a button with a word on it, or an arrow for "this opens something".
Opening the app a second time brings the first window forward.

| key | does |
| --- | --- |
| `j` `k` | move |
| `l` `enter` | into the page; on a row: switch it, open it, do it |
| `h` `l` | change a value |
| `h` `esc` | back to the list of pages |
| `d` | forget or remove what is selected |
| `y` | copy a value |
| `/` | search every setting |
| `gg` `G` | top, bottom |
| `?` | the keys |
| `q` | close |

## Where things are kept

It changes the system through the tools that already own each part
(`nmcli`, `bluetoothctl`, `pactl`, `hyprctl`, the `omarchy-*` commands), so
nothing has two sources of truth. What has no owner is kept in three places:

- Hyprland options (gaps, borders, mouse, keyboard repeat and so on) are
  listed in `~/.local/state/settings/hypr.json` and written to
  `~/.config/hypr/settings.lua`. The first change adds a few lines to the end
  of `~/.config/hypr/hyprland.lua` that load it last, after a copy of that file
  is saved beside it as `hyprland.lua.bak.before-settings`. "forget what was
  changed here" on the windows and mouse pages empties it again.
- Screen arrangements go into a marked block in `~/.config/hypr/monitors.lua`,
  the same block the Displays panel writes. A risky change goes back by itself
  after 15 seconds unless it is kept.
- The idle times and the clock format are edited in place in
  `~/.config/omarchy/shell.json`.
