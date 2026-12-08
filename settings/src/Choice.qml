import QtQuick

// A row with things to pick from. A few short ones sit side by side and are
// switched with h and l; a longer list shows what is chosen and opens on enter.
Line {
  id: choice
  property var options: []
  property var current
  property string fallback: ""
  signal chosen(var value)

  function norm(o) { return o !== null && typeof o === "object" ? o : { value: o, label: String(o) } }
  function same(a, b) { return typeof a === "number" && typeof b === "number" ? Math.abs(a - b) < 0.005 : a === b }
  readonly property var list: (options || []).map(norm)
  readonly property int at: { for (var i = 0; i < list.length; i++) if (same(list[i].value, current)) return i; return -1 }
  // true: always the button that opens a list, for choices that come from the
  // system and may be many on another day
  property bool asList: false
  readonly property bool few: {
    if (asList || list.length < 2 || list.length > 4) return false
    var n = 0
    for (var i = 0; i < list.length; i++) n += String(list[i].label).length
    return n <= 36
  }
  readonly property string shown: at >= 0 ? String(list[at].label) : fallback !== "" ? fallback : current === undefined || current === null || current === "" ? "choose" : String(current)

  adjustable: list.length > 1
  onAdjusted: function(by) {
    var i = (at < 0 ? (by > 0 ? -1 : list.length) : at) + by
    if (i >= 0 && i < list.length && !faded) chosen(list[i].value)
  }
  onActivated: {
    if (faded || !list.length) return
    if (few) chosen(list[(at + 1) % list.length].value)
    else root.pick(title, list, current, function(v) { choice.chosen(v) })
  }

  // a few: all in view, the chosen one lit
  Rectangle {
    visible: choice.few
    anchors.verticalCenter: parent.verticalCenter
    width: pills.width + 6; height: 30
    radius: root.rowRadius
    color: Qt.alpha(theme.background, 0.75)
    border.color: Qt.alpha(theme.foreground, 0.07)
    Row {
      id: pills
      x: 3; y: 3
      spacing: 2
      Repeater {
        model: choice.few ? choice.list.length : 0
        Rectangle {
          id: pill
          required property int index
          readonly property var o: choice.list[index] || ({})
          readonly property bool on: index === choice.at
          width: word.implicitWidth + 22; height: 24
          radius: Math.max(0, root.rowRadius - 2)
          color: on ? (choice.selected ? theme.accent : Qt.alpha(theme.accent, 0.2)) : over.containsMouse ? Qt.alpha(theme.foreground, 0.07) : "transparent"
          Txt {
            id: word
            anchors.centerIn: parent
            text: pill.o.label || ""
            font.pixelSize: 13
            font.weight: pill.on ? Font.Medium : Font.Normal
            color: pill.on ? (choice.selected ? theme.background : theme.accent) : Qt.alpha(theme.foreground, 0.72)
          }
          MouseArea {
            id: over
            anchors.fill: parent
            hoverEnabled: true
            onClicked: { choice.choose(); if (!choice.faded) choice.chosen(pill.o.value) }
          }
        }
      }
    }
  }
  // many: what is chosen now, on a button that opens the list
  Rectangle {
    visible: !choice.few
    anchors.verticalCenter: parent.verticalCenter
    width: Math.min(label.implicitWidth, Math.max(120, choice.width * 0.42)) + 44; height: 30
    radius: root.rowRadius
    color: choice.selected ? Qt.alpha(theme.accent, 0.16) : choice.hovered ? Qt.alpha(theme.foreground, 0.13) : Qt.alpha(theme.foreground, 0.08)
    border.color: choice.selected ? Qt.alpha(theme.accent, 0.55) : Qt.alpha(theme.foreground, 0.1)
    Txt { id: label; x: 12; width: parent.width - 44; height: parent.height; text: choice.shown; font.pixelSize: 13 }
    Txt {
      anchors { right: parent.right; rightMargin: 8 }
      width: 16; height: parent.height
      horizontalAlignment: Text.AlignHCenter
      text: root.ic.unfold
      font.family: root.mono; font.pixelSize: 15
      color: choice.selected ? theme.accent : theme.dim
    }
  }
}
