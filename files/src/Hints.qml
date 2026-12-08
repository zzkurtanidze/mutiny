// Keys and what they do, side by side.
import QtQuick

Row {
  id: hints
  property var keys: []
  spacing: 7
  Repeater {
    model: hints.keys
    delegate: Rectangle {
      required property string modelData
      required property int index
      width: hint.implicitWidth + (index % 2 ? 8 : 12); height: 20; radius: 5
      color: Qt.alpha(theme.foreground, index % 2 ? 0 : 0.08)
      Text { id: hint; anchors.centerIn: parent; text: parent.modelData; font.family: "Inter"; font.pixelSize: 12; color: parent.index % 2 ? theme.dim : theme.foreground }
    }
  }
}
