import QtQuick

Sheet {
  id: page
  title: "accessibility"
  readonly property var s: desktop.s
  readonly property var o: s.o || ({})
  readonly property var io: input.s.o || ({})

  Group {
    title: "seeing"
    Slide {
      visible: page.s.textSize > 0
      key: "larger text"
      title: "text size"
      from: 9; to: 20; nudge: 1
      live: false
      level: page.s.textSize || 12
      show: function(v) { return v + " px" }
      onMoved: function(v) { desktop.setTextSize(v) }
    }
    Slide {
      title: "zoom"; note: "magnifies the screen around the pointer"
      from: 1; to: 4; step: 0.25
      level: page.o["cursor:zoom_factor"] || 1
      show: function(v) { return v === 1 ? "off" : Number(v).toFixed(2) + " ×" }
      onMoved: function(v) { desktop.set("cursor:zoom_factor", v) }
    }
    Slide {
      key: "larger pointer"
      title: "pointer size"
      from: 16; to: 64; step: 4
      live: false
      level: page.s.cursorSize || 24
      show: function(v) { return v + " px" }
      onMoved: function(v) { desktop.setCursor(page.s.cursor || "default", v) }
    }
    Flip {
      title: "reduce motion"; note: "turns off window animations"
      on: page.o["animations:enabled"] === false
      onFlipped: function(on) { desktop.set("animations:enabled", !on) }
    }
    Flip {
      key: "dim others"
      title: "dim inactive windows"; note: "makes the active window stand out"
      on: page.o["decoration:dim_inactive"] === true
      onFlipped: function(on) { desktop.set("decoration:dim_inactive", on) }
    }
    Flip {
      title: "screen reader"; note: "reads the screen aloud"
      on: page.s.reader === true
      onFlipped: function(on) { desktop.setReader(on) }
    }
  }

  Group {
    title: "typing"
    Slide {
      key: "slow repeat"
      title: "repeat delay"; note: "how long a key is held before it repeats"
      from: 150; to: 1000; step: 25
      level: page.io["input:repeat_delay"] || 600
      show: function(v) { return v + " ms" }
      onMoved: function(v) { input.set("input:repeat_delay", v) }
    }
  }

  Group {
    title: "pointing"
    Slide {
      key: "pointer speed"
      title: "pointer speed"
      from: -1; to: 1; step: 0.05
      level: page.io["input:sensitivity"] || 0
      show: function(v) { var p = Math.round(v * 100); return p === 0 ? "normal" : (p > 0 ? "+" : "") + p + "%" }
      onMoved: function(v) { input.set("input:sensitivity", Math.round(v * 100) / 100) }
    }
    Flip {
      key: "left hand"
      title: "left-handed"; note: "swaps the left and right buttons"
      on: page.io["input:left_handed"] === true
      onFlipped: function(on) { input.set("input:left_handed", on) }
    }
    Flip {
      visible: input.s.touchpad === true
      key: "tap"
      title: "tap to click"; note: "no need to press the touchpad down"
      on: page.io["input:touchpad:tap_to_click"] === true
      onFlipped: function(on) { input.set("input:touchpad:tap_to_click", on) }
    }
  }
}
