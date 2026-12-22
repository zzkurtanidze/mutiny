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

-- The "choose a file" window of every app (~/Work/files).
o.window("^local\\.files\\.pick$", { float = true, center = true, size = { 1080, 680 } })

-- Slack huddle: Slack paints the call at its own size in the top of a see-through
-- window, so in a tile the border went round a mostly empty box. Floating, the window
-- is the size Slack asks for and the border sits on it.
hl.window_rule({
  name = "slack-huddle",
  match = { class = "^[Ss]lack$", title = "^Huddle($|[^a-zA-Z].*)" },
  float = true,
  center = true,
})
-- If Slack only names the window "Huddle ..." after it has opened, the rule above is
-- too late, so float it then. A lone Slack window is the main one and is left alone.
-- By then it has the tile's size, so it is given the shape Slack drew the call in
-- (746 x 356 in a half-screen tile, about 2.1 to 1).
hl.on("window.title", function(window)
  if not window or window.floating then return end
  local title = window.title or ""
  if title ~= "Huddle" and not title:match("^Huddle[^%a]") then return end
  local slack = 0
  for _, other in ipairs(hl.get_windows()) do
    if other.class == "slack" or other.class == "Slack" then slack = slack + 1 end
  end
  if slack < 2 or (window.class ~= "slack" and window.class ~= "Slack") then return end
  local target = "address:" .. window.address
  hl.dispatch(hl.dsp.window.float({ action = "enable", window = target }))
  hl.dispatch(hl.dsp.window.resize({ x = 760, y = 362, window = target }))
  hl.dispatch(hl.dsp.window.center({ window = target }))
end)

-- settings app: what is changed there is kept in hypr/settings.lua, loaded last so it wins.
do
  local ok, err = pcall(dofile, os.getenv("HOME") .. "/.config/hypr/settings.lua")
  if not ok then print("settings.lua: " .. tostring(err)) end
end
