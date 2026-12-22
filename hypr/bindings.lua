-- Keep only your personal keybinding overrides here. Add new bindings with
-- o.bind or replace defaults with o.rebind.

-- See current bindings and descriptions:
--   omarchy menu keybindings --print

-- To disable every Omarchy default binding, set this in
-- ~/.config/hypr/hyprland.lua before require("default.hypr.omarchy"), then add
-- only the bindings you want below:
--   omarchy_default_bindings = false

-- To disable all preinstalled app/webapp bindings, set:
--   omarchy_preinstalled_bindings = false

-- Add a new binding.
-- o.bind("SUPER + SHIFT + R", "SSH", "alacritty -e ssh your-server")

-- Change an existing binding. o.rebind takes the same arguments as o.bind.
-- This example replaces the default file manager with Flea.
-- o.rebind("SUPER + SHIFT + F", "File manager", { launch = "flea" })

-- Disable a default binding without replacing it.
-- hl.unbind("SUPER + SHIFT + B")

-- Logitech MX Keys examples:
-- o.bind("SUPER + H", nil, "voxtype record toggle")
-- o.bind("SUPER + PERIOD", nil, { panel = "omarchy.emojis" })

-- ===== Personal (set up 2026-12-02) =====
o.bind("SUPER + SHIFT + J", "Jump to project", "uwsm-app -- xdg-terminal-exec --app-id=proj-picker -e proj")
o.bind("SUPER + SHIFT + U", "Telegram", { launch = "Telegram", focus = "TelegramDesktop" })
o.bind("SUPER + SHIFT + K", "Slack", { launch = "slack", focus = "^Slack$" })
o.bind("SUPER + SHIFT + D", "Docker (lazydocker)", { tui = "lazydocker", focus = true })

-- Vim-style focus: Super + H/J/K/L moves focus left/down/up/right
o.rebind("SUPER + H", "Focus left window", hl.dsp.focus({ direction = "l" }))
o.rebind("SUPER + J", "Focus window below", hl.dsp.focus({ direction = "d" }))
o.rebind("SUPER + K", "Focus window above", hl.dsp.focus({ direction = "u" }))
o.rebind("SUPER + L", "Focus right window", hl.dsp.focus({ direction = "r" }))
-- the defaults they displaced, moved here
o.bind("SUPER + ALT + J", "Toggle window split", hl.dsp.layout("togglesplit"))
o.bind("SUPER + SHIFT + L", "Cycle workspace layout", "omarchy-hyprland-workspace-layout-toggle")

-- Super + Space switches keyboard layout (English ⇄ Georgian), like before
o.rebind("SUPER + SPACE", "Switch keyboard layout", "hyprctl switchxkblayout all next")
-- Tap Super on its own (press and release, nothing else) to open the app launcher
o.bind("SUPER + Super_L", "Command bar (tap Super)", "omarchy-shell shell toggle io.github.saikomantisu.commandbar", { release = true })
-- Super + / shows all keybindings; monitor scaling up moves to Super + Ctrl + /
o.rebind("SUPER + SLASH", "Keybindings", "omarchy-menu-keybindings")
o.bind("SUPER + CTRL + SLASH", "Monitor scaling up", "omarchy-hyprland-monitor-scaling up")

-- Alt + Shift + S and Super + Shift + S: screenshot with still
o.bind("ALT + SHIFT + S", "Screenshot", os.getenv("HOME") .. "/.local/bin/still")
o.rebind("SUPER + SHIFT + S", "Screenshot", os.getenv("HOME") .. "/.local/bin/still")

-- fling and murmur are programs of their own, so their keys are only there when they are.
local function installed(name)
  local file = io.open(os.getenv("HOME") .. "/.local/bin/" .. name, "r")
  if file then file:close() end
  return file ~= nil
end
-- Alt + Shift + T: screen on the last TV, or off again (fling)
if installed("fling") then o.bind("ALT + SHIFT + T", "Screen on the TV", os.getenv("HOME") .. "/.local/bin/fling go") end
-- Dictation. murmur shows superwhisper's own light and plays its sounds, and has superwhisper
-- work the text out while you talk, so a long one is not waited for at the end. Every dictation
-- key goes to it: Alt + Space and Ctrl + Alt + Space start and stop, Right Alt talks for as
-- long as it is held, and Alt + Shift + D is the key murmur came with.
if installed("murmur") then
  local murmur = os.getenv("HOME") .. "/.local/bin/murmur"
  o.bind("ALT + SHIFT + D", "Dictation", murmur)
  o.rebind("ALT + SPACE", "Toggle dictation", murmur)
  -- superwhisper insists on keeping a key of its own (Ctrl + Alt + Space); it is taken over here.
  o.rebind("CTRL + ALT + SPACE", "Toggle dictation", murmur)
  local holding = false
  local function let_go()
    if holding then
      holding = false
      hl.exec_cmd(murmur .. " stop")
    end
  end
  hl.unbind("ALT + Alt_R")
  o.bind_hold("ALT + Alt_R", "Start dictation (push-to-talk)", function()
    holding = true
    hl.exec_cmd(murmur .. " start")
  end, "Stop dictation (push-to-talk)", let_go, { ignore_mods = true })
  -- Keys that are only watched, so they still reach the window. Escape throws a dictation
  -- away, as it does in superwhisper, and does nothing unless one is going. Right Alt coming
  -- up ends a hold even when Hyprland skips the release binding (once another key was let go).
  local going = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/murmur.pid"
  function murmur_key(keycode, state)
    if keycode == 108 and state == 0 then return let_go() end
    if keycode ~= 9 or state ~= 1 then return end
    local file = io.open(going, "r")
    if not file then return end
    file:close()
    holding = false
    hl.exec_cmd(murmur .. " cancel")
  end
  hl.on("input.keyboard.key", function(keycode, _, state) murmur_key(keycode, state) end)
end
-- Control: Super + N (N is next to j k h l, which move in it), and Alt + Shift + C as before.
-- Super + Ctrl + N / A / B go straight to its wi-fi, sound and bluetooth pages.
o.bind("SUPER + N", "Control", { panel = "zzkurtanidze.control" })
o.bind("ALT + SHIFT + C", "Control", { panel = "zzkurtanidze.control" })
o.bind("ALT + SHIFT + F", "Files", os.getenv("HOME") .. "/.local/bin/files")
o.rebind("SUPER + SHIFT + F", "Files", os.getenv("HOME") .. "/.local/bin/files")
o.rebind("SUPER + ALT + SHIFT + F", "Files (cwd)", os.getenv("HOME") .. [[/.local/bin/files "$(omarchy-cmd-terminal-cwd)"]])

-- Super + G: float ⇄ tile the focused window.  Super + M: fullscreen toggle.
o.rebind("SUPER + G", "Toggle window floating/tiling", hl.dsp.window.float({ action = "toggle" }))
o.rebind("SUPER + M", "Full screen", hl.dsp.window.fullscreen({ mode = "fullscreen" }))
-- the defaults they displaced
o.bind("SUPER + CTRL + G", "Toggle window grouping", hl.dsp.group.toggle())
o.bind("SUPER + CTRL + M", "Minimize window to the dock", "omarchy-hyprland-window-minimize")

-- Super + P cycles display modes: external only → extend → mirror → laptop only
o.rebind("SUPER + P", "Display mode picker", "omarchy-shell shell summon zzkurtanidze.display {}")
o.bind("SUPER + ALT + P", "Pseudo window", hl.dsp.window.pseudo())

-- switcher: begin  (Alt+Tab → simple app switcher, plugin zzkurtanidze.switcher)
-- Hold Alt, tap Tab to move, let go to switch. Alt's release is read from the
-- raw key stream, so even a very quick tap works.
do
  local sw = { holding = false }
  local function send(name) hl.dispatch(hl.dsp.global("zzswitch:" .. name)) end
  local function chord(name)
    return function()
      sw.holding = true
      send(name)
    end
  end
  hl.on("input.keyboard.key", function(keycode, _, state)
    if state == 0 and sw.holding and (keycode == 64 or keycode == 108) then
      sw.holding = false
      send("release")
    end
  end)
  hl.unbind("ALT + TAB")
  hl.unbind("ALT + SHIFT + TAB")
  hl.bind("ALT + TAB", chord("next"), { description = "Switch windows", repeating = true })
  hl.bind("ALT + SHIFT + TAB", chord("previous"), { description = "Switch windows (back)", repeating = true })
  pcall(hl.layer_rule, { match = { namespace = "^zzkurtanidze-switcher$" }, no_anim = true, blur = true, ignore_alpha = 0.5 })
end
-- switcher: end


-- Clipboard history, Raycast-style
o.bind("ALT + SHIFT + H", "Clipboard history", "omarchy-shell shell toggle zzkurtanidze.clipboard")
o.bind("SUPER + CTRL + UP", "Overview", "omarchy-shell shell toggle zzkurtanidze.overview")
o.rebind("SUPER + CTRL + V", "Clipboard manager", "omarchy-shell shell toggle zzkurtanidze.clipboard")

-- Displays app (zzkurtanidze.displays) replaces Omarchy's Display panel.
o.rebind("SUPER + CTRL + D", "Displays", "omarchy-shell shell toggle zzkurtanidze.displays")
