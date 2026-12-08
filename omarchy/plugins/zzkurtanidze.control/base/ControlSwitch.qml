import QtQuick
import qs.Commons
import qs.Commons as Commons

Item {
  id: root
  property bool checked: false
  property bool busy: false
  property bool hasCursor: false
  property int cursorPad: Style.space(6)
  property color foreground: Commons.Color.foreground
  property color accent: Commons.Color.accent
  property real trackHeight: Style.space(19)
  readonly property real unit: trackHeight / 19
  readonly property alias containsMouse: mouse.containsMouse
  signal toggled()
  signal hovered(bool isHovered)

  implicitWidth: 32 * unit + cursorPad * 2
  implicitHeight: trackHeight + cursorPad * 2

  Rectangle { anchors.fill: parent; radius: height / 2; color: Util.alpha(root.accent, root.hasCursor ? 0.18 : 0) }
  Rectangle {
    anchors.centerIn: parent
    width: 32 * root.unit; height: root.trackHeight; radius: height / 2
    color: root.checked ? Qt.darker(root.accent, 1.28) : Util.alpha(root.foreground, 0.13)
    Behavior on color { ColorAnimation { duration: Style.duration(120) } }
    Rectangle {
      y: 2 * root.unit
      x: (root.checked ? 15 : 2) * root.unit
      width: 15 * root.unit; height: width; radius: width / 2
      color: "#eef1ec"
      Behavior on x { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
    }
  }
  MouseArea {
    id: mouse
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onContainsMouseChanged: root.hovered(containsMouse)
    onClicked: if (!root.busy) root.toggled()
  }
}
