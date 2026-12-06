import QtQuick

// One button in the toolbar.
Rectangle {
    id: tool
    property string icon
    property string tip
    property bool on: false
    signal clicked
    width: 32; height: 32
    radius: Math.min(8, theme.radius)
    color: on ? theme.selection : mouse.containsMouse && enabled ? Qt.rgba(1, 1, 1, 0.07) : "transparent"
    opacity: enabled ? 1 : 0.3
    Icon { anchors.centerIn: parent; name: tool.icon; color: tool.on ? theme.accent : theme.foreground }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        onClicked: tool.clicked()
        onContainsMouseChanged: tipTimer.running = containsMouse
    }
    Timer { id: tipTimer; interval: 350 }
    Rectangle {
        visible: mouse.containsMouse && !tipTimer.running && tool.tip !== ""
        z: 10
        anchors { bottom: parent.top; bottomMargin: 8; horizontalCenter: parent.horizontalCenter }
        width: label.width + 16; height: 24
        radius: Math.min(6, theme.radius)
        color: theme.background
        border.color: Qt.rgba(1, 1, 1, 0.1)
        Text { id: label; anchors.centerIn: parent; text: tool.tip; color: theme.foreground; font { family: "Inter"; pixelSize: 11 } }
    }
}
