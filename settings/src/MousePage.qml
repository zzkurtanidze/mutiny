import QtQuick

Sheet {
  id: page
  title: "mouse & touchpad"
  readonly property var s: input.s
  readonly property var o: s.o || ({})
  note: s.error || ""

  function times(v) { return Number(v).toFixed(1) + " ×" }

  Group {
    title: "mouse"
    Slide {
      title: "pointer speed"
      from: -1; to: 1; step: 0.05
      level: page.o["input:sensitivity"] || 0
      show: function(v) { var p = Math.round(v * 100); return p === 0 ? "normal" : (p > 0 ? "+" : "") + p + "%" }
      onMoved: function(v) { input.set("input:sensitivity", Math.round(v * 100) / 100) }
    }
    Choice {
      title: "acceleration"; note: "flat keeps the same speed however fast you move"
      options: [{ value: "", label: "default" }, { value: "adaptive", label: "adaptive" }, { value: "flat", label: "flat" }]
      current: page.o["input:accel_profile"] || ""
      onChosen: function(v) { input.set("input:accel_profile", v) }
    }
    Flip {
      key: "mouse natural"
      title: "natural scrolling"; note: "content moves with the wheel"
      on: page.o["input:natural_scroll"] === true
      onFlipped: function(on) { input.set("input:natural_scroll", on) }
    }
    Slide {
      key: "mouse scroll"
      title: "scroll speed"
      from: 0.2; to: 3; step: 0.1
      level: page.o["input:scroll_factor"] || 1
      show: page.times
      onMoved: function(v) { input.set("input:scroll_factor", Math.round(v * 10) / 10) }
    }
    Flip {
      title: "left-handed"; note: "swaps the left and right buttons"
      on: page.o["input:left_handed"] === true
      onFlipped: function(on) { input.set("input:left_handed", on) }
    }
  }

  Group {
    title: "touchpad"
    when: page.s.touchpad === true
    Flip {
      title: "touchpad"
      on: page.s.touchpadOn === true
      onFlipped: function(on) { input.setTouchpad(on) }
    }
    Flip {
      title: "tap to click"
      on: page.o["input:touchpad:tap_to_click"] === true
      onFlipped: function(on) { input.set("input:touchpad:tap_to_click", on) }
    }
    Flip {
      title: "two-finger click"; note: "pressing with two fingers is a right click"
      on: page.o["input:touchpad:clickfinger_behavior"] === true
      onFlipped: function(on) { input.set("input:touchpad:clickfinger_behavior", on) }
    }
    Flip {
      key: "touchpad natural"
      title: "natural scrolling"; note: "content moves with your fingers"
      on: page.o["input:touchpad:natural_scroll"] === true
      onFlipped: function(on) { input.set("input:touchpad:natural_scroll", on) }
    }
    Slide {
      key: "touchpad scroll"
      title: "scroll speed"
      from: 0.1; to: 2; step: 0.05
      level: page.o["input:touchpad:scroll_factor"] || 1
      show: function(v) { return Number(v).toFixed(2) + " ×" }
      onMoved: function(v) { input.set("input:touchpad:scroll_factor", Math.round(v * 100) / 100) }
    }
    Flip {
      title: "disable while typing"
      on: page.o["input:touchpad:disable_while_typing"] === true
      onFlipped: function(on) { input.set("input:touchpad:disable_while_typing", on) }
    }
    Flip {
      title: "tap and drag"; note: "tap twice and hold to drag"
      on: page.o["input:touchpad:tap_and_drag"] === true
      onFlipped: function(on) { input.set("input:touchpad:tap_and_drag", on) }
    }
    Choice {
      title: "multi-finger drag"
      options: [{ value: 0, label: "off" }, { value: 1, label: "3 fingers" }, { value: 2, label: "4 fingers" }]
      current: page.o["input:touchpad:drag_3fg"] || 0
      onChosen: function(v) { input.set("input:touchpad:drag_3fg", v) }
    }
    Flip {
      title: "middle click"; note: "by pressing both buttons together"
      on: page.o["input:touchpad:middle_button_emulation"] === true
      onFlipped: function(on) { input.set("input:touchpad:middle_button_emulation", on) }
    }
  }

  Group {
    title: "pointer"
    Flip {
      title: "hide while typing"
      on: page.o["cursor:hide_on_key_press"] === true
      onFlipped: function(on) { input.set("cursor:hide_on_key_press", on) }
    }
    Choice {
      title: "hide when not moving"
      options: [{ value: 0, label: "never" }, { value: 3, label: "3 s" }, { value: 10, label: "10 s" }, { value: 30, label: "30 s" }]
      current: page.o["cursor:inactive_timeout"] || 0
      onChosen: function(v) { input.set("cursor:inactive_timeout", v) }
    }
  }

  Group {
    title: "reset"
    Line {
      title: "reset mouse and keyboard settings"; note: "undoes what was changed here"
      button: "reset"; danger: true
      onActivated: root.confirm("reset the mouse, touchpad and keyboard settings made here?", function() { input.reset() })
    }
  }
}
