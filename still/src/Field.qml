import QtQuick

// A small text box. It reports its text on enter or when left.
Rectangle {
    id: field
    property string value
    signal entered(string text)
    height: 26
    radius: Math.min(6, theme.radius)
    color: theme.raised
    border.color: input.activeFocus ? theme.accent : "transparent"
    onValueChanged: if (!input.activeFocus) input.text = value
    TextInput {
        id: input
        anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
        verticalAlignment: TextInput.AlignVCenter
        clip: true
        selectByMouse: true
        color: theme.foreground
        selectionColor: theme.selection
        font { family: "Inter"; pixelSize: 11 }
        onEditingFinished: field.entered(text)
        Component.onCompleted: text = field.value
    }
}
