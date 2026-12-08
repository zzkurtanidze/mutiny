// A row in the columns on either side.
import QtQuick

Rectangle {
  id: row
  required property var modelData
  readonly property bool here: modelData.path === files.path
  signal picked()
  height: 36; radius: 9
  color: here ? theme.selection : mouse.containsMouse ? Qt.alpha(theme.foreground, 0.04) : "transparent"
  Text { x: 12; height: parent.height; verticalAlignment: Text.AlignVCenter; text: row.modelData.icon || root.icon(row.modelData.kind); font.family: root.mono; font.pixelSize: 17; color: row.modelData.dir ? theme.accent : theme.dim }
  Text { x: 42; width: parent.width - 66; height: parent.height; verticalAlignment: Text.AlignVCenter; text: row.modelData.name; textFormat: Text.PlainText; elide: Text.ElideMiddle; font.family: "Inter"; font.pixelSize: 14; color: theme.foreground }
  Text { anchors.right: parent.right; anchors.rightMargin: 10; height: parent.height; verticalAlignment: Text.AlignVCenter; visible: row.modelData.dir; text: "󰅂"; font.family: root.mono; font.pixelSize: 14; color: theme.dim }
  MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: row.picked() }
}
