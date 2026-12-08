import QtQuick

Sheet {
  id: page
  title: "windows"
  readonly property var s: desktop.s
  readonly property var o: s.o || ({})
  note: s.error || ""

  function has(option) { return page.o[option] !== undefined }
  function px(v) { return v + " px" }

  Group {
    title: "layout"
    Choice {
      title: "window layout"; note: "for new workspaces"
      options: [{ value: "dwindle", label: "tiled" }, { value: "scrolling", label: "scrolling" }, { value: "floating", label: "floating" }]
      current: page.s.layout
      onChosen: function(v) { desktop.setLayout(v) }
    }
    Slide {
      title: "gap between windows"
      from: 0; to: 30; nudge: 1
      level: page.o["general:gaps_in"] || 0
      faded: !page.has("general:gaps_in")
      show: page.px
      onMoved: function(v) { desktop.set("general:gaps_in", v) }
    }
    Slide {
      title: "gap at screen edges"
      from: 0; to: 40; nudge: 1
      level: page.o["general:gaps_out"] || 0
      faded: !page.has("general:gaps_out")
      show: page.px
      onMoved: function(v) { desktop.set("general:gaps_out", v) }
    }
    Flip {
      title: "focus follows mouse"; note: "the window under the pointer becomes active"
      on: page.o["input:follow_mouse"] === 1
      onFlipped: function(on) { desktop.set("input:follow_mouse", on ? 1 : 0) }
    }
  }

  Group {
    title: "look"
    Slide {
      title: "border width"
      from: 0; to: 6; nudge: 1
      level: page.o["general:border_size"] || 0
      show: page.px
      onMoved: function(v) { desktop.set("general:border_size", v) }
    }
    Slide {
      title: "rounded corners"
      from: 0; to: 24; nudge: 1
      level: page.o["decoration:rounding"] || 0
      show: page.px
      onMoved: function(v) { desktop.set("decoration:rounding", v) }
    }
    Choice {
      title: "transparency"
      options: [{ value: "opaque", label: "off" }, { value: "transparent", label: "transparent" }, { value: "glassy", label: "glassy" }]
      current: page.s.transparency
      onChosen: function(v) { desktop.setTransparency(v) }
    }
    Flip {
      title: "blur"; note: "blurs what shows through a window"
      on: page.o["decoration:blur:enabled"] === true
      onFlipped: function(on) { desktop.set("decoration:blur:enabled", on) }
    }
    Flip {
      title: "shadows"
      on: page.o["decoration:shadow:enabled"] === true
      onFlipped: function(on) { desktop.set("decoration:shadow:enabled", on) }
    }
    Flip {
      key: "dim windows"
      title: "dim inactive windows"
      on: page.o["decoration:dim_inactive"] === true
      onFlipped: function(on) { desktop.set("decoration:dim_inactive", on) }
    }
    Slide {
      visible: page.o["decoration:dim_inactive"] === true
      title: "dim amount"
      from: 0; to: 0.5; step: 0.02
      level: page.o["decoration:dim_strength"] || 0
      show: function(v) { return Math.round(v * 100) + "%" }
      onMoved: function(v) { desktop.set("decoration:dim_strength", Math.round(v * 100) / 100) }
    }
    Flip {
      title: "animations"
      on: page.o["animations:enabled"] === true
      onFlipped: function(on) { desktop.set("animations:enabled", on) }
    }
  }

  Group {
    title: "reset"
    Line {
      title: "reset window settings"; note: "back to what the theme and your own files say"
      button: "reset"; danger: true
      onActivated: root.confirm("reset the window settings made here?", function() { desktop.reset() })
    }
  }
}
