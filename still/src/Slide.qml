import QtQuick

Item {
    id: slide
    property real from: 0
    property real to: 1
    property real value
    signal moved(real v)
    height: 26
    readonly property real part: Math.max(0, Math.min(1, (value - from) / (to - from)))
    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 4; radius: 2; color: Qt.rgba(1, 1, 1, 0.14) }
    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: slide.part * parent.width; height: 4; radius: 2; color: theme.accent }
    Rectangle { x: slide.part * (parent.width - 14); anchors.verticalCenter: parent.verticalCenter; width: 14; height: 14; radius: 7; color: theme.foreground }
    MouseArea {
        anchors.fill: parent
        function go(e) { slide.moved(slide.from + Math.max(0, Math.min(1, e.x / width)) * (slide.to - slide.from)) }
        onPressed: e => go(e)
        onPositionChanged: e => go(e)
    }
}
