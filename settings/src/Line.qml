import QtQuick

// One row of a card: a name and a quiet word about it on the left, and on the
// right the thing that changes it, drawn so it is plain what can be pressed:
// a switch, a slider, a list, a button, or an arrow for "this opens something".
Item {
  id: line
  readonly property bool isLine: true
  property string title
  property string note
  property string value
  property color valueColor: Qt.alpha(theme.foreground, 0.62)
  property int valueWidth: 0
  property string icon
  property color iconColor: Qt.alpha(theme.foreground, 0.7)
  // room kept free at the left, for a page that puts a picture there
  property int lead: 0
  // a small sign at the far right, like a lock on a network
  property string mark
  // a word on a button; the row then only acts through it or through enter
  property string button
  // the button does something that is not undone with another press
  property bool danger: false
  // an arrow: pressing the row opens something
  property bool opens: false
  // only to read: nothing to press
  property bool quiet: false
  property bool selectable: true
  property bool adjustable: false
  property bool faded: false
  // d removes the row; the × does the same for a hand on the mouse
  property bool removable: false
  property string key: title
  default property alias control: slot.data
  readonly property Item sheet: { var p = parent; while (p && !p.isSheet) p = p.parent; return p }
  readonly property bool selected: sheet !== null && sheet.focused && sheet.currentLine === line
  readonly property bool hovered: hover.containsMouse
  // a press anywhere on the row does what the row is for
  property bool pressable: selectable && !quiet && button === ""
  signal activated()
  signal adjusted(int by)
  signal removed()

  function choose() { root.zone = "page"; if (sheet) sheet.pick(line) }

  width: parent ? parent.width : 0
  height: 46

  // a hair between this row and the one above
  Rectangle { visible: line.y > 0; x: 16; width: parent.width - 32; height: 1; color: root.hairline }
  Rectangle {
    anchors { fill: parent; margins: 3 }
    radius: Math.max(0, root.cardRadius - 3)
    color: line.selected ? theme.selection : hover.containsMouse && line.pressable ? Qt.alpha(theme.foreground, 0.04) : "transparent"
  }
  MouseArea {
    id: hover
    anchors.fill: parent
    hoverEnabled: true
    enabled: line.selectable
    onClicked: { line.choose(); if (line.pressable) line.activated() }
  }
  Txt {
    visible: line.icon !== ""
    x: 14; width: 22; height: parent.height
    horizontalAlignment: Text.AlignHCenter
    text: line.icon
    font.family: root.mono; font.pixelSize: 17
    color: line.iconColor
    opacity: line.faded ? 0.45 : 1
  }
  Txt {
    id: name
    x: (line.icon !== "" ? 46 : 16) + line.lead
    width: Math.min(implicitWidth, Math.max(60, line.width - x - right.width - 30))
    height: parent.height
    text: line.title
    opacity: line.faded ? 0.45 : 1
  }
  Txt {
    anchors { left: name.right; leftMargin: 10; right: right.left; rightMargin: 12 }
    height: parent.height
    text: line.note
    color: theme.dim
    font.pixelSize: 12
    opacity: line.faded ? 0.6 : 1
  }
  Row {
    id: right
    anchors { right: parent.right; rightMargin: 14 }
    height: parent.height
    spacing: 10
    opacity: line.faded ? 0.45 : 1
    Txt {
      visible: line.removable
      width: 18; height: parent.height
      horizontalAlignment: Text.AlignHCenter
      text: root.ic.close
      font.family: root.mono; font.pixelSize: 15
      color: cross.containsMouse ? theme.red : theme.dim
      opacity: line.selected || hover.containsMouse || cross.containsMouse ? 1 : 0.35
      MouseArea { id: cross; anchors.fill: parent; anchors.margins: -5; hoverEnabled: true; onClicked: line.removed() }
    }
    Row { id: slot; height: parent.height; spacing: 10 }
    Txt {
      visible: line.value !== ""
      width: Math.max(line.valueWidth, Math.min(implicitWidth, line.width * 0.5))
      height: parent.height
      horizontalAlignment: Text.AlignRight
      text: line.value
      color: line.valueColor
      font.pixelSize: 13
    }
    Txt {
      visible: line.mark !== ""
      width: 16; height: parent.height
      horizontalAlignment: Text.AlignHCenter
      text: line.mark
      font.family: root.mono; font.pixelSize: 14
      color: theme.dim
    }
    Rectangle {
      visible: line.button !== ""
      anchors.verticalCenter: parent.verticalCenter
      width: word.implicitWidth + 26; height: 28
      radius: root.rowRadius
      color: line.selected ? Qt.alpha(theme.accent, 0.16) : press.containsMouse ? Qt.alpha(theme.foreground, 0.15) : Qt.alpha(theme.foreground, 0.08)
      border.color: line.selected ? Qt.alpha(theme.accent, 0.55) : Qt.alpha(theme.foreground, 0.1)
      Txt {
        id: word
        anchors.centerIn: parent
        text: line.button
        font.pixelSize: 13
        color: line.danger ? theme.red : line.selected ? theme.accent : theme.foreground
      }
      MouseArea { id: press; anchors.fill: parent; hoverEnabled: true; enabled: !line.faded; onClicked: { line.choose(); line.activated() } }
    }
    Txt {
      visible: line.opens
      width: 14; height: parent.height
      horizontalAlignment: Text.AlignHCenter
      text: root.ic.chevron
      font.family: root.mono; font.pixelSize: 17
      color: line.selected ? theme.accent : theme.dim
    }
  }
}
