-- Learn how to configure Hyprland: https://wiki.hypr.land/Configuring/Start/

-- Omarchy's bootstrap keeps path setup out of this user config.
dofile((os.getenv("OMARCHY_PATH") or "/usr/share/omarchy") .. "/default/hypr/bootstrap.lua")

-- Disable all Omarchy default bindings. Add your own in hypr/bindings.lua.
-- omarchy_default_bindings = false
--
-- Or disable only bindings for Omarchy's preinstalled apps/web apps while
-- keeping core window-manager bindings:
-- omarchy_preinstalled_bindings = false

-- Load Omarchy defaults.
require("default.hypr.omarchy")

-- Put your personal overrides in these files. They're loaded after Omarchy's
-- defaults so package updates can improve the defaults without rewriting your
-- ~/.config/hypr files.
require("hypr.monitors")
require("hypr.input")
require("hypr.bindings")
require("hypr.looknfeel")
require("hypr.autostart")

-- Toggle config flags dynamically.
require("default.hypr.toggles")

-- Add any other personal Hyprland configuration below.
-- o.window("qemu", { workspace = "5" })

-- ===== Personal window rules (set up 2026-12-02) =====
-- Chat apps live on workspace 9, music on 8 — opened in the background, no jump.
-- Telegram opens as a centered floating window instead of filling the screen
o.window("^(TelegramDesktop|org\\.telegram\\.desktop)$", { float = true, center = true, size = { 1200, 800 } })
-- The project picker floats in the middle.
o.window("^proj-picker$", { float = true, center = true, size = { 900, 560 } })

-- Frost look, loaded last so it wins over glass mode defaults.
-- Flameshot overlay: cover the whole screen, no animation, no border
o.window("^flameshot$", { float = true, move = { 0, 0 }, no_anim = true, border_size = 0, rounding = 0, pin = true, no_blur = true, opacity = "1.0 override 1.0 override" })

-- External monitor only, by default: on login and whenever a monitor is plugged in
local display_mode = os.getenv("HOME") .. "/.local/bin/display-mode auto"
hl.on("hyprland.start", function() hl.exec_cmd(display_mode) end)
hl.on("monitor.added", function(monitor)
  if monitor and monitor.name and not monitor.name:match("^eDP") and not monitor.name:match("^LVDS") and not monitor.name:match("^DSI") then
    hl.exec_cmd(display_mode)
  end
end)

-- Telegram always opens on workspace 0 (Super + 0) of the monitor you are on.
-- Omarchy gives each monitor its own 1-0, so the real id is looked up per monitor.
hl.on("window.open", function(window)
  local class = window and (window.class or window.initial_class) or ""
  if class ~= "org.telegram.desktop" and class ~= "TelegramDesktop" then return end
  local monitor = hl.get_active_monitor()
  if not monitor then return end
  local id = o.workspaces.workspace_id(monitor, 10)
  local target = "address:" .. window.address
  hl.dispatch(hl.dsp.window.move({ workspace = tostring(id), follow = true, window = target }))
  -- Omarchy re-tiles a moved window on a tiled workspace; float it again once that has run.
  hl.timer(function()
    if not hl.get_window(target) then return end
    hl.dispatch(hl.dsp.window.float({ action = "enable", window = target }))
    hl.dispatch(hl.dsp.window.resize({ x = 1100, y = 720, window = target }))
    hl.dispatch(hl.dsp.window.center({ window = target }))
  end, { type = "oneshot", timeout = 150 })
end)

require("hypr.frost")

-- Quick note scratchpad (Command Bar: "note")
o.window("^quicknote$", { float = true, center = true, size = { 900, 560 } })

-- Never lock the screen while Stremio is the focused window.
o.window("^com\\.stremio\\.Stremio$", { idle_inhibit = "focus" })
