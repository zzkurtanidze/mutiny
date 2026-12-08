import QtQuick

// A list to choose from, narrowed by typing.
Rectangle {
  id: picker
  anchors.fill: parent
  visible: false
  color: Qt.alpha(theme.background, 0.8)
  property string title
  property var options: []
  property var matches: []
  property var now
  property var done: null

  function open(title, options, now, done) {
    picker.title = title
    picker.options = (options || []).map(function(o) { return o !== null && typeof o === "object" ? o : { value: o, label: String(o) } })
    picker.now = now
    picker.done = done
    filter.text = ""
    narrow()
    var at = 0
    for (var i = 0; i < matches.length; i++) if (matches[i].value === now) at = i
    list.currentIndex = at
    list.positionViewAtIndex(at, ListView.Center)
    visible = true
    filter.forceActiveFocus()
  }
  function close() { visible = false; done = null; keys.forceActiveFocus() }
  function choose(i) {
    var o = matches[i], then = done
    if (!o) return
    close()
    if (then) then(o.value)
  }
  function narrow() {
    var words = filter.text.toLowerCase().split(" ").filter(function(w) { return w !== "" })
    matches = options.filter(function(o) {
      var text = (o.label + " " + (o.note || "")).toLowerCase()
      for (var i = 0; i < words.length; i++) if (text.indexOf(words[i]) < 0) return false
      return true
    })
    list.currentIndex = 0
  }
  function step(by) { list.currentIndex = Math.max(0, Math.min(matches.length - 1, list.currentIndex + by)) }

  MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: picker.close(); onWheel: function(w) { w.accepted = true } }
  Rectangle {
    anchors.centerIn: parent
    width: Math.min(480, parent.width - 48)
    height: Math.min(parent.height - 80, 108 + Math.max(1, picker.matches.length) * 38)
    radius: root.cardRadius
    color: theme.raised
    border.color: Qt.alpha(theme.foreground, 0.12)
    MouseArea { anchors.fill: parent }
    Txt { x: 18; y: 14; width: parent.width - 36; height: 22; text: picker.title; font.pixelSize: 15; font.weight: Font.DemiBold }
    Rectangle {
      x: 12; y: 46; width: parent.width - 24; height: 34
      radius: root.rowRadius
      color: theme.background
      border.color: Qt.alpha(theme.foreground, 0.08)
      Txt { x: 10; width: 18; height: parent.height; horizontalAlignment: Text.AlignHCenter; text: root.ic.search; font.family: root.mono; font.pixelSize: 15; color: Qt.alpha(theme.foreground, 0.5) }
    }
    Txt { x: 46; y: 46; height: 34; visible: filter.text === ""; text: "search"; font.pixelSize: 13; color: Qt.alpha(theme.foreground, 0.45) }
    TextInput {
      id: filter
      x: 46; y: 46; width: parent.width - 68; height: 34
      verticalAlignment: TextInput.AlignVCenter
      clip: true
      color: theme.foreground
      selectionColor: Qt.alpha(theme.accent, 0.35)
      selectedTextColor: theme.foreground
      font.family: "Inter"; font.pixelSize: 13
      onTextEdited: picker.narrow()
      Keys.onEscapePressed: picker.close()
      Keys.onReturnPressed: picker.choose(list.currentIndex)
      Keys.onEnterPressed: picker.choose(list.currentIndex)
      Keys.onDownPressed: picker.step(1)
      Keys.onUpPressed: picker.step(-1)
      Keys.onPressed: function(e) {
        var ctrl = e.modifiers & Qt.ControlModifier
        if (e.key === Qt.Key_PageDown || (ctrl && e.key === Qt.Key_D)) picker.step(8)
        else if (e.key === Qt.Key_PageUp || (ctrl && e.key === Qt.Key_U)) picker.step(-8)
        else if (ctrl && (e.key === Qt.Key_N || e.key === Qt.Key_J)) picker.step(1)
        else if (ctrl && (e.key === Qt.Key_P || e.key === Qt.Key_K)) picker.step(-1)
        else if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) picker.step(e.key === Qt.Key_Tab ? 1 : -1)
        else return
        e.accepted = true
      }
    }
    ListView {
      id: list
      anchors { fill: parent; topMargin: 92; bottomMargin: 8; leftMargin: 8; rightMargin: 8 }
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      model: picker.matches.length
      delegate: Rectangle {
        id: option
        required property int index
        readonly property var o: picker.matches[index] || ({})
        width: list.width; height: 38
        radius: root.rowRadius
        color: index === list.currentIndex ? theme.selection : over.containsMouse ? Qt.alpha(theme.foreground, 0.04) : "transparent"
        // A theme shows its own colors.
        Row {
          id: dots
          x: 12; spacing: 3
          anchors.verticalCenter: parent.verticalCenter
          visible: option.o.accent !== undefined
          Repeater {
            model: option.o.accent !== undefined ? [option.o.background, option.o.accent, option.o.foreground] : []
            Rectangle { required property var modelData; width: 10; height: 10; radius: 5; color: modelData || "transparent"; border.color: Qt.alpha(theme.foreground, 0.2) }
          }
        }
        Txt { id: label; x: dots.visible ? 60 : 12; width: Math.min(implicitWidth, parent.width - x - 40); height: parent.height; text: option.o.label || "" }
        Txt { anchors { left: label.right; leftMargin: 10; right: mark.left; rightMargin: 8 } height: parent.height; text: option.o.note || ""; color: theme.dim; font.pixelSize: 12 }
        Txt { id: mark; anchors { right: parent.right; rightMargin: 12 } width: 16; height: parent.height; horizontalAlignment: Text.AlignHCenter; text: option.o.value === picker.now ? root.ic.check : ""; font.family: root.mono; font.pixelSize: 16; color: theme.accent }
        MouseArea { id: over; anchors.fill: parent; hoverEnabled: true; onClicked: picker.choose(option.index) }
      }
      Txt { anchors.centerIn: parent; visible: !picker.matches.length; text: "nothing matches"; color: theme.dim }
    }
  }
}
