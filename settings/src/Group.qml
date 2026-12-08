import QtQuick

// Rows that belong together, in one card under a heading.
Item {
  id: group
  readonly property bool isGroup: true
  property string title
  property string note
  // false hides the whole card; it also hides itself when no row is showing
  property bool when: true
  default property alias rows: inner.data
  readonly property int lift: title !== "" ? 30 : 0

  width: parent ? parent.width : 0
  height: lift + card.height
  visible: when && inner.height > 0

  Txt { id: caption; x: 4; height: 22; text: group.title; font.pixelSize: 13; font.weight: Font.DemiBold; color: Qt.alpha(theme.foreground, 0.92) }
  Txt {
    anchors { left: caption.right; leftMargin: 10; right: parent.right; rightMargin: 4 }
    height: 22
    visible: group.title !== ""
    text: group.note
    font.pixelSize: 12
    color: theme.dim
  }
  Rectangle {
    id: card
    y: group.lift
    width: parent.width
    height: inner.height
    radius: root.cardRadius
    color: theme.raised
    border.color: Qt.alpha(theme.foreground, 0.06)
    Column { id: inner; width: parent.width }
  }
}
