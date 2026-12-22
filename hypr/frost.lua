-- Frost look (set up 2026-12-02). Loaded last in hyprland.lua so it wins over
-- glass mode's defaults. Delete the require line there to go back to stock.
hl.config({
  general = {
    gaps_in = 6,
    gaps_out = 14,
    border_size = 2,            -- shows the theme's lilac → ice-blue gradient
  },
  decoration = {
    rounding = 14,
    rounding_power = 2.4,       -- squircle-ish corners
    dim_inactive = true,
    dim_strength = 0.08,
    active_opacity = 1.0,
    inactive_opacity = 0.96,
    blur = {
      enabled = true,
      size = 9,                 -- heavy frost
      passes = 3,
      brightness = 0.82,
      contrast = 1.05,
      noise = 0.02,             -- a little grain, like real frosted glass
      vibrancy = 0.25,
      vibrancy_darkness = 0.3,
      popups = true,
      special = true,
    },
    shadow = {
      enabled = true,
      range = 28,
      render_power = 3,
      offset = { 0, 6 },
      color = "rgba(05060dcc)",
      color_inactive = "rgba(05060d66)",
    },
  },
})

-- ---------------------------------------------------------------------------
-- Sage motion (2026-12-04): springy windows, sliding workspaces, a soft green
-- glow under the focused window and a slowly turning border gradient.
-- Backup of the file before this: frost.lua.bak.before-motion
-- ---------------------------------------------------------------------------
hl.config({
  decoration = {
    shadow = {
      enabled = true,
      range = 18,
      render_power = 2,
      offset = { 0, 0 },
      color = "rgba(00000055)",          -- no green glow, just soft depth
      color_inactive = "rgba(00000066)", -- plain depth for the rest
    },
  },
})

-- A touch of overshoot so windows settle instead of stopping dead.
hl.curve("springy", { type = "bezier", points = { { 0.05, 0.9 }, { 0.1, 1.05 } } })
hl.curve("smoothOut", { type = "bezier", points = { { 0.16, 1 }, { 0.3, 1 } } })
hl.curve("snappyIn", { type = "bezier", points = { { 0.3, 0 }, { 0.8, 0.15 } } })

hl.animation({ leaf = "windowsIn", enabled = true, speed = 4.2, bezier = "springy", style = "popin 85%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 2.2, bezier = "snappyIn", style = "popin 90%" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 4.5, bezier = "springy" })
hl.animation({ leaf = "fadeIn", enabled = true, speed = 2.5, bezier = "smoothOut" })
hl.animation({ leaf = "fadeOut", enabled = true, speed = 2, bezier = "snappyIn" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 4.5, bezier = "smoothOut", style = "slidefade 12%" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 4, bezier = "smoothOut", style = "slidevert" })

-- The focused window's sage→teal border gradient turns slowly, all the time.
hl.animation({ leaf = "border", enabled = true, speed = 6, bezier = "smoothOut" })
hl.animation({ leaf = "borderangle", enabled = true, speed = 80, bezier = "linear", style = "loop" })

-- Cursor: macOS (Mac-style outline, from github.com/ful1e5/apple_cursor), installed in
-- ~/.local/share/icons. Size stays Omarchy's 24.
hl.env("XCURSOR_THEME", "macOS")
hl.on("hyprland.start", function() hl.exec_cmd("hyprctl setcursor macOS 24") end)

-- Command Bar: frosted glass behind the card only (the dim scrim stays unblurred).
hl.layer_rule({ match = { namespace = "^omarchy-commandbar$" }, blur = true, ignore_alpha = 0.5, no_anim = true })
hl.layer_rule({ match = { namespace = "^zzkurtanidze-clipboard$" }, blur = true, ignore_alpha = 0.5, no_anim = true })

-- ---------------------------------------------------------------------------
-- Smooth workspaces (2026-12-04): same frosted look, far less GPU work per frame.
-- Backup of the file before this: frost.lua.bak.before-perf
-- ---------------------------------------------------------------------------
hl.config({
  decoration = {
    inactive_opacity = 1.0,    -- opaque background windows: nothing to re-blur behind them
    blur = {
      size = 7,
      passes = 2,              -- 3 → 2 passes looks almost identical, ~1/3 cheaper
      xray = true,             -- blur the (now still) wallpaper once and reuse it
    },
  },
})
-- Workspaces: short slide + fade (restored, user prefers it).
hl.animation({ leaf = "workspaces", enabled = true, speed = 4.5, bezier = "smoothOut", style = "slidefade 12%" })  -- the "half" slide the user liked
-- Border gradient stays, but stops spinning (it redrew the screen 60×/s forever).
hl.animation({ leaf = "borderangle", enabled = false })
hl.layer_rule({ match = { namespace = "^zzkurtanidze-displays$" }, blur = true, ignore_alpha = 0.5, no_anim = true })
-- Overview: it does its own moving, and draws its own out-of-focus desk, so nothing is blurred here per frame.
hl.layer_rule({ match = { namespace = "^zzkurtanidze-overview$" }, no_anim = true })
