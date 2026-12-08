import QtQuick

Sheet {
  id: page
  title: "displays"
  readonly property var s: displays.s
  readonly property var all: s.monitors || []
  readonly property var lit: all.filter(function(m) { return m.enabled })
  note: s.error ? s.error : all.length === 1 ? "1 display" : all.length + " displays"

  function near(list, hz) {
    var best = list.length ? list[0] : hz
    for (var i = 0; i < list.length; i++) if (Math.abs(list[i] - hz) < Math.abs(best - hz)) best = list[i]
    return best
  }
  function others(name) { return lit.filter(function(m) { return m.name !== name }) }
  function time(title, now, done) {
    root.ask(title, { text: now, hint: "like 20:00" }, function(text) { done(text.trim()) })
  }
  // The room a screen takes on the desk: its pixels, turned and scaled.
  function box(m) {
    var turned = (m.transform || 0) % 2 === 1, sc = Math.max(0.5, m.scale || 1)
    return { x: m.x || 0, y: m.y || 0, w: (turned ? m.height : m.width) / sc, h: (turned ? m.width : m.height) / sc }
  }
  // "right|eDP-1": which side of which other screen this one is on
  function where(m) {
    var a = box(m), rest = others(m.name)
    for (var i = 0; i < rest.length; i++) {
      var b = box(rest[i])
      if (a.x >= b.x + b.w - 2) return "right|" + rest[i].name
      if (a.x + a.w <= b.x + 2) return "left|" + rest[i].name
      if (a.y + a.h <= b.y + 2) return "above|" + rest[i].name
      if (a.y >= b.y + b.h - 2) return "below|" + rest[i].name
    }
    return ""
  }
  function sides(m) {
    var out = [], rest = others(m.name)
    for (var i = 0; i < rest.length; i++)
      for (var side of ["left", "right", "above", "below"])
        out.push({ value: side + "|" + rest[i].name, label: (side === "left" || side === "right" ? side + " of " : side + " ") + rest[i].label })
    return out
  }

  // How the screens sit next to each other
  Group {
    when: page.lit.length > 1
    Item {
      id: desk
      width: parent ? parent.width : 0
      height: 168
      readonly property var boxes: page.lit.map(function(m) { var b = page.box(m); b.label = m.label; b.size = m.resolution; return b })
      readonly property real minX: Math.min.apply(null, boxes.map(function(b) { return b.x }))
      readonly property real minY: Math.min.apply(null, boxes.map(function(b) { return b.y }))
      readonly property real wide: Math.max.apply(null, boxes.map(function(b) { return b.x + b.w })) - minX
      readonly property real tall: Math.max.apply(null, boxes.map(function(b) { return b.y + b.h })) - minY
      readonly property real f: boxes.length && wide > 0 && tall > 0 ? Math.min((width - 64) / wide, (height - 44) / tall) : 0
      Repeater {
        model: desk.boxes.length
        Rectangle {
          id: pane
          required property int index
          readonly property var b: desk.boxes[index] || ({})
          x: (desk.width - desk.wide * desk.f) / 2 + (b.x - desk.minX) * desk.f + 2
          y: (desk.height - desk.tall * desk.f) / 2 + (b.y - desk.minY) * desk.f + 2
          width: Math.max(0, b.w * desk.f - 4); height: Math.max(0, b.h * desk.f - 4)
          radius: Math.min(6, theme.radius)
          color: Qt.alpha(theme.accent, 0.12)
          border.color: Qt.alpha(theme.accent, 0.55)
          Column {
            anchors.centerIn: parent
            width: parent.width - 12
            spacing: 2
            Txt { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: pane.b.label || ""; font.pixelSize: 13; font.weight: Font.Medium }
            Txt { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: String(pane.b.size || "").replace("x", " × "); font.pixelSize: 12; color: theme.dim }
          }
        }
      }
    }
  }

  Rows {
    id: screens
    list: page.all
    key: "name"
    delegate: Group {
      id: screen
      required property string k
      readonly property var d: screens.byKey[k] || ({})
      title: d.label || ""
      note: page.all.length > 1 ? k : ""
      Flip {
        visible: page.all.length > 1
        key: screen.k + " on"
        title: "enabled"
        on: screen.d.enabled === true
        faded: screen.d.enabled && page.lit.length < 2
        onFlipped: function(on) { displays.change(screen.k, { disabled: !on }) }
      }
      Choice {
        visible: screen.d.enabled === true
        key: screen.k + " resolution"
        title: "resolution"
        asList: true
        options: (screen.d.resolutions || []).map(function(r) { return { value: r, label: r.replace("x", " × ") } })
        current: screen.d.resolution
        onChosen: function(v) { displays.change(screen.k, { resolution: v }) }
      }
      Choice {
        visible: screen.d.enabled === true && (screen.d.rates || []).length > 1
        key: screen.k + " rate"
        title: "refresh rate"
        asList: true
        options: (screen.d.rates || []).map(function(r) { return { value: r, label: Math.round(r) + " hz" } })
        current: page.near(screen.d.rates || [], screen.d.refresh || 0)
        onChosen: function(v) { displays.change(screen.k, { rate: v }) }
      }
      Choice {
        visible: screen.d.enabled === true
        key: screen.k + " scale"
        title: "scale"; note: "size of text and everything else"
        options: (screen.d.scales || []).map(function(x) { return { value: x, label: Math.round(x * 100) + "%" } })
        current: screen.d.scale
        onChosen: function(v) { displays.change(screen.k, { scale: v }) }
      }
      Choice {
        visible: screen.d.enabled === true
        key: screen.k + " turn"
        title: "rotation"
        options: [{ value: 0, label: "none" }, { value: 1, label: "90°" }, { value: 2, label: "180°" }, { value: 3, label: "270°" }]
        current: screen.d.transform
        onChosen: function(v) { displays.change(screen.k, { transform: v }) }
      }
      Flip {
        visible: screen.d.enabled === true
        key: screen.k + " vrr"
        title: "variable refresh rate"; note: "smoother motion in games"
        on: screen.d.vrr === true
        onFlipped: function(on) { displays.change(screen.k, { vrr: on }) }
      }
      Choice {
        visible: screen.d.enabled === true && page.others(screen.k).length > 0 && !screen.d.mirror
        key: screen.k + " place"
        title: "position"
        options: page.sides(screen.d)
        current: page.where(screen.d)
        onChosen: function(v) { displays.place(screen.k, v.split("|")[0], v.split("|")[1]) }
      }
      Choice {
        visible: screen.d.enabled === true && page.others(screen.k).length > 0
        key: screen.k + " mirror"
        title: "mirror"; note: "show the same picture as another display"
        asList: true
        options: [{ value: "", label: "off" }].concat(page.others(screen.k).map(function(m) { return { value: m.name, label: m.label } }))
        current: screen.d.mirror || ""
        onChosen: function(v) { displays.change(screen.k, { mirror: v }) }
      }
    }
  }

  Group {
    title: "brightness"
    when: page.s.brightness >= 0
    Slide {
      icon: root.ic.brightness
      title: "brightness"
      from: 1; to: 100; unit: "%"
      level: page.s.brightness || 0
      onMoved: function(v) { displays.setBrightness(v) }
    }
  }

  Group {
    title: "night light"
    when: page.s.nightAvailable === true
    Flip {
      icon: root.ic.night
      title: "night light"; note: "warmer colors that are easier on the eyes"
      on: page.s.night === true
      onFlipped: function(on) { displays.setNight(on) }
    }
    Slide {
      title: "color temperature"; note: "further right is warmer"
      // Further right is warmer, though the number it stands for gets smaller.
      from: 0; to: 3500; step: 100
      level: 6000 - (page.s.warmth || 4000)
      show: function(v) { return (6000 - v) + " k" }
      onMoved: function(v) { displays.setWarmth(6000 - v) }
    }
    Flip {
      title: "schedule"; note: "turn on in the evening and off in the morning"
      on: page.s.scheduled === true
      onFlipped: function(on) { displays.setSchedule(on, page.s.from, page.s.to) }
    }
    Line {
      visible: page.s.scheduled === true
      title: "turn on at"; value: page.s.from || ""
      valueColor: theme.foreground
      opens: true
      onActivated: page.time("night light turns on at", page.s.from, function(t) { displays.setSchedule(true, t, page.s.to) })
    }
    Line {
      visible: page.s.scheduled === true
      title: "turn off at"; value: page.s.to || ""
      valueColor: theme.foreground
      opens: true
      onActivated: page.time("night light turns off at", page.s.to, function(t) { displays.setSchedule(true, page.s.from, t) })
    }
  }
}
