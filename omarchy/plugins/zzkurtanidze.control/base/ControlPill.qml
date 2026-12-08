import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Rectangle {
  id: root
  property string text: ""
  property string iconText: ""
  property string tooltipText: ""
  property bool selected: false
  property bool active: false
  property bool hasCursor: false
  property color foreground: Commons.Color.foreground
  property color accent: Commons.Color.accent
  property string fontFamily: Style.font.family
  readonly property bool on: active || selected
  signal clicked()
  signal hovered(bool isHovered)

  implicitWidth: row.implicitWidth + Style.space(20)
  implicitHeight: Style.space(32)
  radius: Style.space(9)
  color: on ? Util.alpha(accent, 0.2) : Util.alpha(foreground, 0.06)
  border.width: 1
  border.color: Util.alpha(accent, hasCursor ? 0.5 : 0)
  Behavior on color { ColorAnimation { duration: Style.duration(120) } }

  Row {
    id: row
    anchors.centerIn: parent
    spacing: Style.space(7)
    Repeater {
      model: [root.iconText, root.text]
      delegate: Text {
        required property string modelData
        required property int index
        visible: modelData !== ""
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        textFormat: Text.PlainText
        text: modelData
        color: root.on ? root.accent : Util.alpha(root.foreground, 0.8)
        font.family: root.fontFamily
        font.pixelSize: Style.space(index ? 12 : 14)
      }
    }
  }
  MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onContainsMouseChanged: root.hovered(containsMouse); onClicked: root.clicked() }
  PanelToolTip { visible: root.tooltipText !== "" && mouse.containsMouse; text: root.tooltipText; fontFamily: root.fontFamily }
}
