import QtQuick
import QtQuick.Window

// A screenshot that stays on top. Only the picture takes clicks.
Window {
    id: win
    color: "transparent"
    flags: Qt.FramelessWindowHint
    property real zoom: 1
    readonly property rect start: shell.pinArea
    function mask() { shell.setPinMask(win, Qt.rect(pin.x, pin.y, pin.width, pin.height)) }
    Component.onCompleted: { pin.x = start.x; pin.y = start.y; shell.readyPin(win) }

    Rectangle {
        id: pin
        width: Math.max(24, win.start.width * win.zoom)
        height: Math.max(24, win.start.height * win.zoom)
        color: "transparent"
        onXChanged: win.mask()
        onYChanged: win.mask()
        onWidthChanged: win.mask()
        onHeightChanged: win.mask()
        Image { anchors.fill: parent; source: "image://pin/shot"; cache: false; smooth: win.zoom !== 1; mipmap: win.zoom < 1 }
        Rectangle { anchors.fill: parent; color: "transparent"; border.color: mouse.containsMouse ? theme.accent : Qt.rgba(1, 1, 1, 0.15) }
        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            drag.target: pin
            onClicked: e => { if (e.button === Qt.MiddleButton) shell.cancel(); else menu.visible = e.button === Qt.RightButton && !menu.visible }
            onDoubleClicked: shell.cancel()
            onWheel: w => {
                const up = w.angleDelta.y > 0
                if (w.modifiers & Qt.ControlModifier) pin.opacity = Math.max(0.2, Math.min(1, pin.opacity + (up ? 0.1 : -0.1)))
                else win.zoom = Math.max(0.15, Math.min(5, win.zoom * (up ? 1.08 : 1 / 1.08)))
            }
        }
        Rectangle {
            id: menu
            visible: false
            anchors.centerIn: parent
            width: 112; height: 40
            // Small pins shrink the menu, because clicks only count inside the picture.
            scale: Math.min(1, pin.width / 120, pin.height / 44)
            radius: theme.radius
            color: theme.background
            border.color: Qt.rgba(1, 1, 1, 0.1)
            Row {
                anchors.centerIn: parent
                spacing: 4
                Tool { icon: "copy"; onClicked: { menu.visible = false; shell.copyPin() } }
                Tool { icon: "save"; onClicked: { menu.visible = false; shell.savePin() } }
                Tool { icon: "close"; onClicked: shell.cancel() }
            }
        }
    }
}
