import QtQuick

// A question: something to type, or a yes or no.
Rectangle {
  id: ask
  anchors.fill: parent
  visible: false
  color: Qt.alpha(theme.background, 0.8)
  property string title
  property var how: ({})
  property var done: null

  function open(title, how, done) {
    ask.title = title
    ask.how = how
    ask.done = done
    input.text = how.text || ""
    visible = true
    input.forceActiveFocus()
    input.selectAll()
  }
  function close() { visible = false; done = null; keys.forceActiveFocus() }
  function answer() {
    var then = done, text = input.text
    if (!how.yesNo && !how.optional && text.trim() === "") return
    close()
    if (then) then(text)
  }

  MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: ask.close(); onWheel: function(w) { w.accepted = true } }
  Rectangle {
    anchors.centerIn: parent
    width: Math.min(440, parent.width - 48)
    height: ask.how.yesNo ? 112 : ask.how.hint ? 162 : 142
    radius: root.cardRadius
    color: theme.raised
    border.color: Qt.alpha(theme.foreground, 0.12)
    MouseArea { anchors.fill: parent }
    Txt { x: 18; y: 16; width: parent.width - 36; height: 22; text: ask.title; font.weight: Font.DemiBold; font.pixelSize: 15 }
    Rectangle {
      visible: !ask.how.yesNo
      x: 14; y: 50; width: parent.width - 28; height: 36
      radius: root.rowRadius
      color: theme.background
      border.color: Qt.alpha(theme.accent, 0.6)
    }
    TextInput {
      id: input
      x: 26; y: 50; width: parent.width - 52; height: 36
      // Still takes the keys for a yes or no, without showing a box.
      opacity: ask.how.yesNo ? 0 : 1
      readOnly: ask.how.yesNo === true
      verticalAlignment: TextInput.AlignVCenter
      clip: true
      echoMode: ask.how.secret ? TextInput.Password : TextInput.Normal
      color: theme.foreground
      selectionColor: Qt.alpha(theme.accent, 0.35)
      selectedTextColor: theme.foreground
      font.family: "Inter"; font.pixelSize: 14
      Keys.onEscapePressed: ask.close()
      Keys.onReturnPressed: ask.answer()
      Keys.onEnterPressed: ask.answer()
      Keys.onPressed: function(e) {
        if (!ask.how.yesNo) return
        if (e.text === "y") ask.answer()
        else if (e.text === "n" || e.text === "q") ask.close()
        e.accepted = true
      }
    }
    Txt {
      visible: !ask.how.yesNo && !!ask.how.hint
      x: 18; y: 92; width: parent.width - 36; height: 20
      font.pixelSize: 12; color: theme.dim
      text: ask.how.hint || ""
    }
    Row {
      anchors { right: parent.right; rightMargin: 14; bottom: parent.bottom; bottomMargin: 14 }
      spacing: 8
      Repeater {
        model: ask.how.yesNo ? [{ label: "no", yes: false }, { label: "yes", yes: true }] : [{ label: "cancel", yes: false }, { label: "ok", yes: true }]
        Rectangle {
          required property var modelData
          width: 84; height: 32; radius: root.rowRadius
          color: modelData.yes ? theme.accent : Qt.alpha(theme.foreground, 0.08)
          border.color: modelData.yes ? "transparent" : Qt.alpha(theme.foreground, 0.1)
          Txt { anchors.centerIn: parent; text: parent.modelData.label; font.pixelSize: 13; font.weight: Font.Medium; color: parent.modelData.yes ? theme.background : theme.foreground }
          MouseArea { anchors.fill: parent; onClicked: parent.modelData.yes ? ask.answer() : ask.close() }
        }
      }
    }
  }
}
