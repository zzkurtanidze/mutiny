import QtQuick

// A row that is on or off.
Line {
  id: flip
  property bool on: false
  signal flipped(bool on)
  onActivated: if (!faded) flipped(!on)
  Item {
    width: 38; height: parent.height
    Rectangle {
      anchors.verticalCenter: parent.verticalCenter
      width: 38; height: 22; radius: 11
      color: flip.on ? theme.accent : Qt.alpha(theme.foreground, 0.16)
      Rectangle {
        width: 16; height: 16; radius: 8; y: 3
        x: flip.on ? 19 : 3
        color: flip.on ? theme.background : Qt.alpha(theme.foreground, 0.9)
        Behavior on x { NumberAnimation { duration: 100 } }
      }
    }
  }
}
