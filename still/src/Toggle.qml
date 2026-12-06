import QtQuick

// A setting that is on or off.
Item {
    id: row
    property string key
    property string label
    readonly property bool on: shell.settings[key] === true
    width: parent ? parent.width : 0
    height: 28
    Text { anchors.verticalCenter: parent.verticalCenter; text: row.label; color: theme.foreground; font { family: "Inter"; pixelSize: 12 } }
    Rectangle {
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        width: 30; height: 18; radius: 9
        color: row.on ? theme.accent : Qt.rgba(1, 1, 1, 0.14)
        Rectangle {
            width: 14; height: 14; radius: 7; y: 2
            x: row.on ? 14 : 2
            color: row.on ? theme.background : theme.foreground
            Behavior on x { NumberAnimation { duration: 100 } }
        }
    }
    MouseArea { anchors.fill: parent; onClicked: shell.settings[row.key] = !row.on }
}
