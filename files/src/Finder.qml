// Type a few letters, pick a line. For jumping to folders and for "open with".
import QtQuick

Rectangle {
  id: finder
  property string mode: ""      // jump, apps
  property var rows: []
  property int at: 0
  signal picked(string id, bool always)
  signal closed()

  function show(what) { mode = what; box.text = ""; if (what === "jump") files.gather(); search(); box.forceActiveFocus() }
  function search() { rows = mode === "jump" ? files.jump(box.text) : files.apps(box.text); at = 0 }
  function take(always) { var r = rows[at]; mode = ""; closed(); if (r) picked(r.id, always) }

  anchors.fill: parent
  visible: mode !== ""
  color: Qt.alpha(theme.background, 0.6)
  MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: { finder.mode = ""; finder.closed() } onWheel: function(w) {} }
  Connections { target: files; function onListed() { if (finder.mode === "jump") { var keep = finder.at; finder.search(); finder.at = Math.min(keep, Math.max(0, finder.rows.length - 1)) } } }

  Rectangle {
    anchors.horizontalCenter: parent.horizontalCenter
    y: Math.max(20, (parent.height - 470) / 2.6)
    width: Math.min(580, parent.width - 40)
    height: 56 + Math.max(1, finder.rows.length) * 40 + 16
    radius: 14
    color: theme.raised
    border.color: Qt.alpha(theme.foreground, 0.1)
    MouseArea { anchors.fill: parent }

    TextInput {
      id: box
      x: 20; width: parent.width - 40; height: 56
      verticalAlignment: TextInput.AlignVCenter
      clip: true
      color: theme.foreground
      selectionColor: Qt.alpha(theme.accent, 0.35)
      font.family: "Inter"; font.pixelSize: 16
      onTextEdited: finder.search()
      Keys.onPressed: function(e) {
        var ctrl = e.modifiers & Qt.ControlModifier, n = finder.rows.length
        e.accepted = true
        if (e.key === Qt.Key_Escape) { finder.mode = ""; finder.closed() }
        else if (e.key === Qt.Key_Down || e.key === Qt.Key_Tab || (ctrl && (e.key === Qt.Key_J || e.key === Qt.Key_N))) finder.at = n ? (finder.at + 1) % n : 0
        else if (e.key === Qt.Key_Up || e.key === Qt.Key_Backtab || (ctrl && (e.key === Qt.Key_K || e.key === Qt.Key_P))) finder.at = n ? (finder.at + n - 1) % n : 0
        else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) finder.take(!!ctrl)
        else e.accepted = false
      }
      Text { anchors.fill: parent; verticalAlignment: Text.AlignVCenter; visible: !box.text; text: finder.mode === "apps" ? "open with" : "jump to a folder"; color: theme.dim; font: box.font }
    }
    Rectangle { y: 56; width: parent.width; height: 1; color: Qt.alpha(theme.foreground, 0.07) }
    Column {
      x: 8; y: 64; width: parent.width - 16
      Repeater {
        model: finder.rows
        delegate: Rectangle {
          id: line
          required property var modelData
          required property int index
          width: parent.width; height: 40; radius: 9
          color: index === finder.at ? theme.selection : "transparent"
          Text { x: 12; height: parent.height; verticalAlignment: Text.AlignVCenter; text: line.modelData.icon; font.family: root.mono; font.pixelSize: 17; color: theme.accent }
          Text { id: title; x: 42; height: parent.height; width: Math.min(implicitWidth, parent.width - 60); verticalAlignment: Text.AlignVCenter; text: line.modelData.name; textFormat: Text.PlainText; elide: Text.ElideMiddle; font.family: "Inter"; font.pixelSize: 14; color: theme.foreground }
          Text { anchors { left: title.right; leftMargin: 10; right: parent.right; rightMargin: 12 } height: parent.height; verticalAlignment: Text.AlignVCenter; text: line.modelData.note; textFormat: Text.PlainText; elide: Text.ElideLeft; font.family: "Inter"; font.pixelSize: 13; color: theme.dim }
          MouseArea { anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onPositionChanged: finder.at = line.index; onClicked: { finder.at = line.index; finder.take(false) } }
        }
      }
      Text { visible: !finder.rows.length; x: 12; height: 40; verticalAlignment: Text.AlignVCenter; text: "nothing by that name"; color: theme.dim; font.family: "Inter"; font.pixelSize: 14 }
    }
  }
}
