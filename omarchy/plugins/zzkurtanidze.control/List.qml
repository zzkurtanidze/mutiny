// The list itself: rows, keys and mouse. It knows nothing about the system, so it can be
// drawn without the shell.
import QtQuick

FocusScope {
  id: list

  property var now: ({})
  property int current: 0
  property color ink: "#d4d8d2"
  property color accent: "#9ccfa0"
  property string family: "Inter"
  property string icons: family
  property real unit: 1

  signal changed(string name, string value)
  signal opened(string name)
  signal closed()
  signal tabbed(int direction)

  // fling is a program of its own. Where it is not installed its state is null, the row
  // is left out, and bluetooth ends the first group.
  readonly property bool flings: now.fling !== null
  readonly property var rows: [
    { id: "wifi", icon: "󰖩", title: "wi-fi", kind: "switch" },
    { id: "bluetooth", icon: "󰂯", title: "bluetooth", kind: "switch", line: !flings },
    { id: "fling", icon: "󰄙", title: "fling", kind: "switch", line: true },
    { id: "sound", icon: "󰕾", title: "sound", kind: "slider" },
    { id: "brightness", icon: "󰃠", title: "brightness", kind: "slider", line: true },
    { id: "night", icon: "󰖔", title: "night light", kind: "switch" },
    { id: "quiet", icon: "󰂛", title: "do not disturb", kind: "switch" },
    { id: "battery", icon: "󰁹", title: "battery", kind: "profile" }
  ].filter(function(r) { return flings || r.id !== "fling" })
  onRowsChanged: current = Math.min(current, rows.length - 1)
  readonly property var profiles: ["power-saver", "balanced", "performance"]

  function faded(a) { return Qt.rgba(ink.r, ink.g, ink.b, a) }
  function of(id) { return now[id] || {} }
  function step(row, d) {
    var s = of(row.id)
    if (row.kind === "switch") {
      if ((d > 0) !== (s.on === true)) changed(row.id, d > 0 ? "on" : "off")
    } else if (row.kind === "slider") {
      // Never quite dark from the keyboard.
      changed(row.id, String(Math.max(row.id === "brightness" ? 5 : 0, Math.min(100, (s.value || 0) + d * 5))))
    } else {
      var i = profiles.indexOf(s.profile)
      var next = Math.max(0, Math.min(2, (i < 0 ? 1 : i) + d))
      if (next !== i) changed(row.id, profiles[next])
    }
  }
  function flip(row) {
    var s = of(row.id)
    if (row.kind === "switch" || row.id === "sound") changed(row.id, s.on ? "off" : "on")
    else opened(row.id)
  }
  function enter(row) {
    if (row.id === "night" || row.id === "quiet") flip(row)
    else opened(row.id)
  }

  implicitHeight: column.implicitHeight
  focus: true
  Keys.onPressed: function(e) {
    var row = rows[current]
    e.accepted = true
    if (e.key === Qt.Key_Down || e.text === "j") current = (current + 1) % rows.length
    else if (e.key === Qt.Key_Up || e.text === "k") current = (current + rows.length - 1) % rows.length
    else if (e.key === Qt.Key_Right || e.text === "l") step(row, 1)
    else if (e.key === Qt.Key_Left || e.text === "h") step(row, -1)
    else if (e.key === Qt.Key_Space) { if (!e.isAutoRepeat) flip(row) }
    else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) enter(row)
    else if (e.key === Qt.Key_Escape || e.text === "q") closed()
    else if (e.key === Qt.Key_Tab) tabbed(1)
    else if (e.key === Qt.Key_Backtab) tabbed(-1)
    else e.accepted = false
  }

  component Word: Text {
    color: list.ink
    font.family: list.family
    font.pixelSize: 13 * list.unit
    font.capitalization: Font.AllLowercase
    textFormat: Text.PlainText
    elide: Text.ElideRight
    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
  }

  Column {
    id: column
    width: parent.width

    Repeater {
      model: list.rows
      delegate: Item {
        id: cell
        required property var modelData
        required property int index
        readonly property var s: list.of(modelData.id)
        readonly property bool picked: list.current === index
        width: column.width
        height: (modelData.line ? 53 : 40) * list.unit

        Rectangle {
          id: row
          width: parent.width
          height: 40 * list.unit
          radius: 9 * list.unit
          color: cell.picked ? Qt.rgba(list.accent.r, list.accent.g, list.accent.b, 0.14) : "transparent"

          MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPositionChanged: list.current = cell.index
            onClicked: list.enter(cell.modelData)
          }

          Word {
            id: icon
            x: 11 * list.unit
            width: 20 * list.unit
            horizontalAlignment: Text.AlignHCenter
            font.family: list.icons
            font.pixelSize: 16 * list.unit
            text: cell.modelData.id === "sound" && cell.s.on === false ? "󰝟" : cell.modelData.icon
          }
          Word { id: title; anchors.left: icon.right; anchors.leftMargin: 11 * list.unit; text: cell.modelData.title }
          Word {
            anchors.left: title.right
            anchors.leftMargin: 10 * list.unit
            anchors.right: end.left
            anchors.rightMargin: 10 * list.unit
            color: list.faded(0.55)
            font.pixelSize: 12 * list.unit
            // Names of networks and devices stay as they are.
            font.capitalization: Font.MixedCase
            text: cell.modelData.kind === "slider" ? "" : cell.modelData.kind === "profile" || cell.modelData.id === "wifi" || cell.modelData.id === "bluetooth" || cell.modelData.id === "fling" ? (cell.s.text || "") : ""
          }

          Item {
            id: end
            anchors.right: parent.right
            anchors.rightMargin: 11 * list.unit
            height: parent.height
            width: (cell.modelData.kind === "switch" ? 32 : cell.modelData.kind === "slider" ? 196 : 140) * list.unit

            Rectangle {
              visible: cell.modelData.kind === "switch"
              anchors.verticalCenter: parent.verticalCenter
              width: 32 * list.unit; height: 19 * list.unit; radius: height / 2
              color: cell.s.on ? Qt.darker(list.accent, 1.28) : list.faded(0.13)
              Behavior on color { ColorAnimation { duration: 120 } }
              Rectangle {
                y: 2 * list.unit
                x: (cell.s.on ? 15 : 2) * list.unit
                width: 15 * list.unit; height: width; radius: width / 2
                color: "#eef1ec"
                Behavior on x { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
              }
              MouseArea { anchors.fill: parent; anchors.margins: -8 * list.unit; cursorShape: Qt.PointingHandCursor; onClicked: list.flip(cell.modelData) }
            }

            Item {
              id: slider
              visible: cell.modelData.kind === "slider"
              width: 150 * list.unit
              height: parent.height
              Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width; height: 5 * list.unit; radius: height / 2
                color: list.faded(0.13)
                Rectangle {
                  width: parent.width * Math.max(0, Math.min(100, cell.s.value || 0)) / 100
                  height: parent.height; radius: height / 2
                  color: cell.s.on === false ? list.faded(0.35) : list.accent
                }
              }
              MouseArea {
                anchors.fill: parent
                preventStealing: true
                cursorShape: Qt.PointingHandCursor
                function set(x) { list.changed(cell.modelData.id, String(Math.round(Math.max(cell.modelData.id === "brightness" ? 5 : 0, Math.min(100, x / width * 100))))) }
                onPressed: function(m) { list.current = cell.index; set(m.x) }
                onPositionChanged: function(m) { if (pressed) set(m.x) }
                onWheel: function(w) { list.step(cell.modelData, w.angleDelta.y > 0 ? 1 : -1) }
              }
            }

            Word {
              visible: cell.modelData.kind !== "switch"
              anchors.right: parent.right
              color: list.faded(0.65)
              text: cell.modelData.kind === "profile"
                ? (cell.s.profile || "").replace("-", " ") + (cell.s.on ? "   " + cell.s.value + "%" : "")
                : cell.modelData.id === "sound" && cell.s.on === false ? "off" : String(cell.s.value || 0)
            }
          }
        }

        Rectangle {
          visible: cell.modelData.line === true
          x: 11 * list.unit; y: 46 * list.unit
          width: parent.width - 22 * list.unit; height: 1
          color: list.faded(0.09)
        }
      }
    }
  }
}
