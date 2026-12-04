import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Displays — a small Sage settings card for every screen.
// Open: Super+Ctrl+D, the app launcher ("Displays"), or
//   omarchy-shell shell toggle zzkurtanidze.displays
// Risky changes (resolution, refresh, scale, rotation, mirror, screen off) ask
// "Keep these settings?" and revert by themselves after 15 s, like macOS.
Item {
  id: root

  property bool opened: false
  property real rise: 0
  property var monitors: []
  property var rules: ({})
  property var brightness: null
  property bool night: false
  property string selectedName: ""
  property string flash: ""

  // confirm-or-revert
  property var pendingPrevious: null
  property int countdown: 0

  readonly property string backend: Quickshell.env("HOME") + "/.config/omarchy/plugins/zzkurtanidze.displays/displays.py"
  readonly property color background: Commons.Color.menu.background
  readonly property color foreground: Commons.Color.menu.text
  readonly property color accent: Commons.Color.accent
  readonly property color glass: Qt.rgba(background.r, background.g, background.b, 0.88)
  function fg(a) { return Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, a) }

  readonly property var selected: {
    for (var i = 0; i < monitors.length; i++) if (monitors[i].name === selectedName) return monitors[i]
    return monitors.length ? monitors[0] : null
  }
  readonly property int enabledCount: {
    var n = 0
    for (var i = 0; i < monitors.length; i++) if (!monitors[i].disabled) n++
    return n
  }

  // ------------------------------------------------------------------ open/close
  function open(payloadJson) {
    root.opened = true
    root.rise = 0
    riseAnim.restart()
    root.refresh()
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }
  function close() {
    if (root.pendingPrevious) root.keep()
    root.opened = false
  }
  function toggle() { if (root.opened) root.close(); else root.open("{}") }

  // ------------------------------------------------------------------ backend
  function refresh() { if (!stateProc.running) stateProc.running = true }

  Process {
    id: stateProc
    command: ["python3", root.backend, "state"]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var s = JSON.parse(text)
          root.monitors = s.monitors || []
          root.rules = s.rules || {}
          root.brightness = s.brightness
          root.night = !!s.night
          var found = false
          for (var i = 0; i < root.monitors.length; i++) if (root.monitors[i].name === root.selectedName) found = true
          if (!found) {
            var pick = root.monitors.length ? root.monitors[0].name : ""
            for (var j = 0; j < root.monitors.length; j++) if (root.monitors[j].focused) pick = root.monitors[j].name
            root.selectedName = pick
          }
        } catch (e) {}
      }
    }
  }

  Process {
    id: applyProc
    property var queue: []
    stdout: StdioCollector {
      onStreamFinished: {
        try { var r = JSON.parse(text); if (!r.ok) root.say("Hyprland refused that: " + (r.error || "")) } catch (e) {}
        refreshTimer.restart()
      }
    }
  }
  Timer { id: refreshTimer; interval: 450; onTriggered: root.refresh() }

  Process { id: oneShot; onExited: refreshTimer.restart() }
  function runOnce(cmd) { oneShot.command = cmd; oneShot.running = true }

  function hz(n) { return (Math.round(n * 100) / 100).toFixed(2) }
  function ruleFor(m) {
    var saved = root.rules[m.name] || {}
    return {
      output: m.name,
      mode: m.width + "x" + m.height + "@" + hz(m.refresh),
      position: saved.position || (m.x + "x" + m.y),
      scale: Math.round(m.scale * 1000) / 1000,
      transform: m.transform,
      vrr: m.vrr ? 1 : 0,
      mirror: (m.mirrorOf && m.mirrorOf !== "none") ? m.mirrorOf : "",
      disabled: !!m.disabled
    }
  }
  function sendRule(rule) {
    applyProc.command = ["python3", root.backend, "apply", JSON.stringify(rule)]
    applyProc.running = true
  }
  // change: an object of fields to override. risky: ask to keep.
  function change(fields, risky) {
    var m = root.selected
    if (!m || applyProc.running) return
    var prev = ruleFor(m)
    var next = ruleFor(m)
    for (var k in fields) next[k] = fields[k]
    if (JSON.stringify(prev) === JSON.stringify(next)) return
    if (risky) {
      if (!root.pendingPrevious) root.pendingPrevious = prev
      root.countdown = 15
      countdownTimer.restart()
    }
    sendRule(next)
  }
  function keep() {
    root.pendingPrevious = null
    countdownTimer.stop()
    root.say("Saved")
  }
  function revert() {
    if (!root.pendingPrevious) return
    var prev = root.pendingPrevious
    root.pendingPrevious = null
    countdownTimer.stop()
    sendRule(prev)
    root.say("Reverted")
  }
  Timer {
    id: countdownTimer
    interval: 1000; repeat: true
    onTriggered: { root.countdown--; if (root.countdown <= 0) root.revert() }
  }

  // brightness: send the latest value, never queue a pile of them
  property int wantBright: -1
  Process {
    id: brightProc
    onExited: if (root.wantBright >= 0) root.pushBright()
  }
  function setBright(p) { root.wantBright = p; root.brightness = p; if (!brightProc.running) pushBright() }
  function pushBright() {
    var p = root.wantBright; root.wantBright = -1
    brightProc.command = ["omarchy-brightness-display", "--no-osd", "--monitor", root.selected ? root.selected.name : "", p + "%"]
    brightProc.running = true
  }

  function say(t) { root.flash = t; flashTimer.restart() }
  Timer { id: flashTimer; interval: 1800; onTriggered: root.flash = "" }

  // ------------------------------------------------------------------ choices
  readonly property var resolutions: {
    var m = root.selected, seen = {}, out = []
    if (!m) return out
    for (var i = 0; i < m.modes.length; i++) {
      var k = m.modes[i].w + "×" + m.modes[i].h
      if (!seen[k]) { seen[k] = 1; out.push({ w: m.modes[i].w, h: m.modes[i].h, label: k }) }
    }
    out.sort(function(a, b) { return b.w * b.h - a.w * a.h })
    return out.slice(0, 6)
  }
  readonly property var rates: {
    var m = root.selected, seen = {}, out = []
    if (!m) return out
    for (var i = 0; i < m.modes.length; i++) {
      var md = m.modes[i]
      if (md.w !== m.width || md.h !== m.height) continue
      var k = Math.round(md.hz)
      if (!seen[k]) { seen[k] = 1; out.push(md.hz) }
    }
    out.sort(function(a, b) { return b - a })
    return out
  }
  function bestRateFor(w, h) {
    var m = root.selected, best = 0
    for (var i = 0; i < m.modes.length; i++)
      if (m.modes[i].w === w && m.modes[i].h === h && m.modes[i].hz > best) best = m.modes[i].hz
    return best
  }
  readonly property var scales: [1, 1.25, 1.5, 1.6, 1.75, 2]
  readonly property var others: {
    var out = []
    for (var i = 0; i < monitors.length; i++) if (root.selected && monitors[i].name !== root.selected.name) out.push(monitors[i].name)
    return out
  }
  function nice(m) {
    if (!m) return ""
    if (m.internal) return "Built-in"
    var d = String(m.description || m.name)
    return d.split(" ").slice(0, 2).join(" ")
  }

  // ------------------------------------------------------------------ keys
  function handleKey(event) {
    var k = event.key
    if (root.pendingPrevious) {
      if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Y) { root.keep(); return true }
      if (k === Qt.Key_Escape || k === Qt.Key_N) { root.revert(); return true }
    }
    if (k === Qt.Key_Escape || k === Qt.Key_Q) { root.close(); return true }
    if (k === Qt.Key_Tab || k === Qt.Key_L || k === Qt.Key_H) {
      if (monitors.length < 2) return true
      var idx = 0
      for (var i = 0; i < monitors.length; i++) if (monitors[i].name === root.selectedName) idx = i
      idx = (idx + (k === Qt.Key_H ? monitors.length - 1 : 1)) % monitors.length
      root.selectedName = monitors[idx].name
      return true
    }
    if (k === Qt.Key_N && !root.pendingPrevious) { root.runOnce(["omarchy-toggle-nightlight"]); return true }
    if ((k === Qt.Key_Minus || k === Qt.Key_Plus || k === Qt.Key_Equal) && root.brightness !== null) {
      root.setBright(Math.max(1, Math.min(100, root.brightness + (k === Qt.Key_Minus ? -5 : 5))))
      return true
    }
    return false
  }

  NumberAnimation { id: riseAnim; target: root; property: "rise"; from: 0; to: 1; duration: Style.duration(200); easing.type: Easing.OutCubic }

  // ------------------------------------------------------------------ pieces
  component Chip: Rectangle {
    id: chip
    property string label: ""
    property bool on: false
    signal picked()
    height: Style.space(28)
    width: chipText.implicitWidth + Style.space(24)
    radius: height / 2
    color: on ? root.accent : (chipMouse.containsMouse ? root.fg(0.11) : root.fg(0.06))
    border.width: 1
    border.color: on ? root.accent : root.fg(0.07)
    Behavior on color { ColorAnimation { duration: Style.duration(110) } }
    Text { font.capitalization: Font.AllLowercase;
      id: chipText
      anchors.centerIn: parent
      text: chip.label
      color: chip.on ? root.background : root.foreground
      font.family: "Inter"; font.pixelSize: Style.font.caption + 1
      font.weight: chip.on ? Font.DemiBold : Font.Normal
    }
    MouseArea { id: chipMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: chip.picked() }
  }

  component SettingRow: Item {
    id: srow
    property string label: ""
    property string hint: ""
    default property alias chips: chipFlow.data
    width: parent ? parent.width : 0
    height: Math.max(Style.space(34), chipFlow.implicitHeight + Style.space(6))
    Column {
      width: Style.space(150)
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.space(1)
      Text { font.capitalization: Font.AllLowercase; text: srow.label; color: root.foreground; font.family: "Inter"; font.pixelSize: Style.font.body; font.weight: Font.Medium }
      Text { font.capitalization: Font.AllLowercase; visible: srow.hint !== ""; text: srow.hint; color: root.fg(0.45); font.family: "Inter"; font.pixelSize: Style.font.caption }
    }
    Flow {
      id: chipFlow
      x: Style.space(160)
      width: parent.width - x
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.space(6)
    }
  }

  // ------------------------------------------------------------------ window
  OverlayWindow {
    id: panel
    shown: root.opened
    WlrLayershell.namespace: "zzkurtanidze-displays"

    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.22 * root.rise) }
    MouseArea { anchors.fill: parent; onClicked: root.close() }

    Item {
      id: card
      width: Math.min(Style.space(700), parent.width - Style.space(40))
      height: body.implicitHeight + Style.space(44)
      anchors.horizontalCenter: parent.horizontalCenter
      y: (parent.height - height) / 2 + Style.space(16) * (1 - root.rise)
      opacity: root.rise

      MouseArea { anchors.fill: parent; onClicked: {} }

      Rectangle {
        anchors.fill: parent
        radius: Style.space(18)
        color: root.glass
        border.width: 1
        border.color: root.fg(0.09)
      }

      Item {
        id: keyCatcher
        anchors.fill: parent
        focus: true
        Keys.priority: Keys.BeforeItem
        Keys.onPressed: function(event) { event.accepted = root.handleKey(event) }
      }

      Column {
        id: body
        x: Style.space(22); y: Style.space(20)
        width: parent.width - Style.space(44)
        spacing: Style.space(14)

        // header
        Item {
          width: parent.width
          height: Style.space(40)
          Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(2)
            Text { font.capitalization: Font.AllLowercase; text: "Displays"; color: root.foreground; font.family: "Inter"; font.pixelSize: Style.font.title; font.weight: Font.DemiBold }
            Text { font.capitalization: Font.AllLowercase;
              text: root.selected
                ? root.nice(root.selected) + "  ·  " + root.selected.width + "×" + root.selected.height + " @ " + Math.round(root.selected.refresh) + " Hz  ·  " + root.selected.name
                : "No displays found"
              color: root.fg(0.5); font.family: "Inter"; font.pixelSize: Style.font.caption
            }
          }
          Text { font.capitalization: Font.AllLowercase;
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            text: root.flash !== "" ? root.flash : "esc  close"
            color: root.flash !== "" ? root.accent : root.fg(0.3)
            font.family: "Inter"; font.pixelSize: Style.font.caption
          }
        }

        // arrangement
        Rectangle {
          id: arrange
          width: parent.width
          height: Style.space(150)
          radius: Style.space(12)
          color: root.fg(0.035)
          border.width: 1; border.color: root.fg(0.06)

          readonly property var boxes: {
            var list = [], minX = 1e9, minY = 1e9, maxX = -1e9, maxY = -1e9
            for (var i = 0; i < root.monitors.length; i++) {
              var m = root.monitors[i]
              var w = m.width / m.scale, h = m.height / m.scale
              if (m.transform % 2 === 1) { var t = w; w = h; h = t }
              list.push({ m: m, x: m.x, y: m.y, w: w, h: h })
              if (m.disabled) continue
              minX = Math.min(minX, m.x); minY = Math.min(minY, m.y)
              maxX = Math.max(maxX, m.x + w); maxY = Math.max(maxY, m.y + h)
            }
            if (minX > maxX) { minX = 0; minY = 0; maxX = 1; maxY = 1 }
            // park switched-off screens to the right
            var parkX = maxX + 120
            for (var j = 0; j < list.length; j++) if (list[j].m.disabled) { list[j].x = parkX; list[j].y = minY; parkX += list[j].w + 120; maxX = parkX }
            var pad = 22
            var s = Math.min((width - pad * 2) / (maxX - minX), (height - pad * 2) / (maxY - minY))
            var offX = (width - (maxX - minX) * s) / 2, offY = (height - (maxY - minY) * s) / 2
            for (var k = 0; k < list.length; k++) {
              list[k].px = offX + (list[k].x - minX) * s; list[k].py = offY + (list[k].y - minY) * s
              list[k].pw = Math.max(30, list[k].w * s - 4); list[k].ph = Math.max(20, list[k].h * s - 4)
            }
            return list
          }

          Repeater {
            model: arrange.boxes
            Rectangle {
              required property var modelData
              readonly property bool sel: modelData.m.name === root.selectedName
              x: modelData.px; y: modelData.py; width: modelData.pw; height: modelData.ph
              radius: Style.space(8)
              color: sel ? Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.16) : root.fg(0.06)
              border.width: sel ? 2 : 1
              border.color: sel ? root.accent : root.fg(0.14)
              opacity: modelData.m.disabled ? 0.45 : 1
              Behavior on x { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
              Behavior on width { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
              Column {
                anchors.centerIn: parent
                spacing: Style.space(2)
                Text { font.capitalization: Font.AllLowercase; anchors.horizontalCenter: parent.horizontalCenter; text: root.nice(modelData.m); color: root.foreground; font.family: "Inter"; font.pixelSize: Style.font.body; font.weight: Font.DemiBold }
                Text { font.capitalization: Font.AllLowercase;
                  anchors.horizontalCenter: parent.horizontalCenter
                  text: modelData.m.disabled ? "off" : (modelData.m.mirrorOf && modelData.m.mirrorOf !== "none" ? "mirrors " + modelData.m.mirrorOf : Math.round(modelData.m.refresh) + " Hz · ×" + (Math.round(modelData.m.scale * 100) / 100))
                  color: root.fg(0.55); font.family: "Inter"; font.pixelSize: Style.font.caption
                }
              }
              MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.selectedName = modelData.m.name }
            }
          }
        }

        // settings
        Column {
          width: parent.width
          spacing: Style.space(8)
          visible: !!root.selected

          SettingRow {
            label: "Resolution"
            Repeater {
              model: root.resolutions
              Chip {
                required property var modelData
                label: modelData.label
                on: root.selected && modelData.w === root.selected.width && modelData.h === root.selected.height
                onPicked: root.change({ mode: modelData.w + "x" + modelData.h + "@" + root.hz(root.bestRateFor(modelData.w, modelData.h)) }, true)
              }
            }
          }
          SettingRow {
            label: "Refresh rate"
            hint: root.rates.length < 2 ? "this screen has one" : ""
            Repeater {
              model: root.rates
              Chip {
                required property var modelData
                label: Math.round(modelData) + " Hz"
                on: root.selected && Math.round(modelData) === Math.round(root.selected.refresh)
                onPicked: root.change({ mode: root.selected.width + "x" + root.selected.height + "@" + root.hz(modelData) }, true)
              }
            }
          }
          SettingRow {
            label: "Scale"
            hint: "bigger = larger text & UI"
            Repeater {
              model: root.scales
              Chip {
                required property var modelData
                label: "×" + modelData
                on: root.selected && Math.abs(root.selected.scale - modelData) < 0.01
                onPicked: root.change({ scale: modelData }, true)
              }
            }
          }
          SettingRow {
            label: "Rotation"
            Repeater {
              model: [{ t: 0, l: "0°" }, { t: 1, l: "90°" }, { t: 2, l: "180°" }, { t: 3, l: "270°" }]
              Chip {
                required property var modelData
                label: modelData.l
                on: root.selected && root.selected.transform === modelData.t
                onPicked: root.change({ transform: modelData.t }, true)
              }
            }
          }
          SettingRow {
            label: "Position"
            hint: "next to your other screen"
            visible: root.monitors.length > 1
            Repeater {
              model: [{ p: "auto-left", l: "Left" }, { p: "auto-right", l: "Right" }, { p: "auto-up", l: "Above" }, { p: "auto-down", l: "Below" }]
              Chip {
                required property var modelData
                label: modelData.l
                on: root.selected && (root.rules[root.selected.name] || {}).position === modelData.p
                onPicked: root.change({ position: modelData.p, mirror: "" }, false)
              }
            }
          }
          SettingRow {
            label: "Mirror"
            visible: root.monitors.length > 1
            Chip {
              label: "Off"
              on: root.selected && (!root.selected.mirrorOf || root.selected.mirrorOf === "none")
              onPicked: root.change({ mirror: "" }, true)
            }
            Repeater {
              model: root.others
              Chip {
                required property var modelData
                label: modelData
                on: root.selected && root.selected.mirrorOf === modelData
                onPicked: root.change({ mirror: modelData }, true)
              }
            }
          }
          SettingRow {
            label: "Adaptive sync"
            hint: "VRR · smoother games & video"
            Chip { label: "Off"; on: root.selected && !root.selected.vrr; onPicked: root.change({ vrr: 0 }, false) }
            Chip { label: "On"; on: root.selected && root.selected.vrr; onPicked: root.change({ vrr: 1 }, false) }
          }
          SettingRow {
            label: "Screen"
            visible: root.monitors.length > 1
            Chip { label: "On"; on: root.selected && !root.selected.disabled; onPicked: root.change({ disabled: false }, false) }
            Chip {
              label: "Off"
              on: root.selected && root.selected.disabled
              onPicked: if (root.enabledCount > 1) root.change({ disabled: true }, true); else root.say("Can't turn off your only screen")
            }
          }
        }

        Rectangle { width: parent.width; height: 1; color: root.fg(0.07) }

        // brightness + night light
        Item {
          width: parent.width
          height: Style.space(36)

          Text { font.capitalization: Font.AllLowercase;
            id: sunGlyph
            anchors.verticalCenter: parent.verticalCenter
            text: "󰃠"; color: root.foreground
            font.family: Style.font.menuFamily; font.pixelSize: Style.font.title
            opacity: root.brightness === null ? 0.3 : 1
          }
          Item {
            id: track
            anchors.left: sunGlyph.right; anchors.leftMargin: Style.space(12)
            anchors.right: nightChip.left; anchors.rightMargin: Style.space(16)
            anchors.verticalCenter: parent.verticalCenter
            height: Style.space(24)
            enabled: root.brightness !== null
            readonly property real frac: root.brightness === null ? 0 : root.brightness / 100
            Rectangle {
              anchors.verticalCenter: parent.verticalCenter
              width: parent.width; height: Style.space(6); radius: height / 2
              color: root.fg(0.1)
              Rectangle { width: parent.width * track.frac; height: parent.height; radius: parent.radius; color: root.accent }
            }
            Rectangle {
              x: track.width * track.frac - width / 2
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(16); height: width; radius: width / 2
              color: root.foreground
            }
            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              function pick(mx) { root.setBright(Math.max(1, Math.min(100, Math.round(mx / width * 100)))) }
              onPressed: function(mouse) { pick(mouse.x) }
              onPositionChanged: function(mouse) { if (pressed) pick(mouse.x) }
            }
          }
          Chip {
            id: nightChip
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            label: "󰖔  Night light"
            on: root.night
            onPicked: root.runOnce(["omarchy-toggle-nightlight"])
          }
        }

        // keep-or-revert
        Rectangle {
          width: parent.width
          height: root.pendingPrevious ? Style.space(46) : 0
          visible: height > 0
          clip: true
          radius: Style.space(12)
          color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.12)
          border.width: 1; border.color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.35)
          Behavior on height { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
          Text { font.capitalization: Font.AllLowercase;
            anchors.left: parent.left; anchors.leftMargin: Style.space(14); anchors.verticalCenter: parent.verticalCenter
            text: "Keep these settings?  Reverting in " + root.countdown + " s"
            color: root.foreground; font.family: "Inter"; font.pixelSize: Style.font.body
          }
          Row {
            anchors.right: parent.right; anchors.rightMargin: Style.space(9); anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(6)
            Chip { label: "Revert  esc"; onPicked: root.revert() }
            Chip { label: "Keep  ↵"; on: true; onPicked: root.keep() }
          }
        }
      }
    }
  }
}
