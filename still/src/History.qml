import QtQuick
import QtQuick.Window

Window {
    id: win
    color: Qt.rgba(0, 0, 0, 0.55)
    flags: Qt.FramelessWindowHint
    Component.onCompleted: shell.readyHistory(win)
    Shortcut { sequences: ["Escape", "Q"]; onActivated: shell.cancel() }
    Shortcut { sequences: ["Return", "Enter", "Ctrl+C"]; onActivated: if (grid.currentIndex >= 0) shell.copyFile(shell.history[grid.currentIndex]) }
    Shortcut { sequence: "E"; onActivated: if (grid.currentIndex >= 0) shell.editFile(shell.history[grid.currentIndex]) }
    Shortcut { sequence: "Delete"; onActivated: if (grid.currentIndex >= 0) shell.removeFile(shell.history[grid.currentIndex]) }
    MouseArea { anchors.fill: parent; onClicked: shell.cancel() }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(win.width - 80, 4 * 204 + 32)
        height: Math.min(win.height - 80, 560)
        radius: theme.radius
        color: theme.background
        border.color: Qt.rgba(1, 1, 1, 0.08)
        MouseArea { anchors.fill: parent }
        Text { x: 20; y: 18; text: "recent screenshots"; color: theme.foreground; font { family: "Inter"; pixelSize: 14; weight: Font.DemiBold } }
        Text {
            anchors { right: parent.right; rightMargin: 20 } y: 20
            property bool sure: false
            visible: grid.count > 0
            text: sure ? "click again to delete all" : "clear all"
            color: sure ? theme.accent : theme.dim
            font { family: "Inter"; pixelSize: 12 }
            MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: { if (parent.sure) shell.clearHistory(); parent.sure = !parent.sure } }
        }
        Text { anchors.centerIn: parent; visible: grid.count === 0; text: "nothing here yet"; color: theme.dim; font { family: "Inter"; pixelSize: 13 } }
        GridView {
            id: grid
            anchors { fill: parent; leftMargin: 16; rightMargin: 16; topMargin: 52; bottomMargin: 44 }
            clip: true
            focus: true
            cellWidth: 204; cellHeight: 140
            model: shell.history
            delegate: Item {
                id: cell
                required property int index
                required property string modelData
                width: 204; height: 140
                Rectangle {
                    anchors { fill: parent; margins: 4 }
                    radius: Math.min(8, theme.radius)
                    color: theme.raised
                    border.color: cell.GridView.isCurrentItem ? theme.accent : "transparent"
                    Image { anchors { fill: parent; margins: 8 } source: "file://" + cell.modelData; sourceSize.width: 400; fillMode: Image.PreserveAspectFit; asynchronous: true }
                    MouseArea { anchors.fill: parent; hoverEnabled: true; onEntered: grid.currentIndex = cell.index; onClicked: shell.copyFile(cell.modelData) }
                    Rectangle {
                        visible: cell.GridView.isCurrentItem
                        anchors { right: parent.right; bottom: parent.bottom; margins: 6 }
                        width: 72; height: 36; radius: Math.min(8, theme.radius); color: theme.background
                        Row {
                            anchors.centerIn: parent
                            Tool { icon: "pencil"; onClicked: shell.editFile(cell.modelData) }
                            Tool { icon: "trash"; onClicked: shell.removeFile(cell.modelData) }
                        }
                    }
                }
            }
        }
        Text {
            anchors { bottom: parent.bottom; bottomMargin: 16; horizontalCenter: parent.horizontalCenter }
            text: "click to copy  ·  e to draw  ·  delete to remove  ·  esc to close"
            color: theme.dim
            font { family: "Inter"; pixelSize: 11 }
        }
    }
}
