import QtQuick
import QtQuick.Window

Window {
  id: root
  width: 1080; height: 680
  minimumWidth: 420; minimumHeight: 300
  visible: true
  title: root.picking ? (root.pick.title || "choose a file") : "files"
  color: theme.background

  property bool help: false
  property bool peeking: false
  property string asking: ""   // filter, find, rename, folder, file
  property bool gPressed: false
  property bool leaving: false
  readonly property var pick: files.pick
  readonly property bool picking: !!pick.mode
  readonly property bool saving: pick.mode === "save"
  readonly property string chooseText: saving ? "save" : pick.mode === "open" ? (files.marks > 1 ? "choose " + files.marks : "choose")
    : (pick.mode === "savemany" ? "save in " : "choose ") + (files.marks ? files.marks + " marked" : "\u201c" + (files.title.split("/").pop() || "/") + "\u201d")
  function choose() { files.choose(saving ? saveName.text : "", false) }
  // Enter: in to a folder, or take the file when an app is asking for one.
  function enter() {
    var row = files.isDir()
    if (!picking || row) files.open()
    else if (saving) { saveName.text = files.currentName().split("/").pop(); saveName.forceActiveFocus() }
    else choose()
  }
  readonly property string mono: "JetBrainsMono Nerd Font"

  function icon(kind) {
    return { folder: "󰉋", image: "󰋩", office: "󰈬", html: "󰖟", video: "󰕧", audio: "󰎈", pdf: "󰈦", archive: "󰗄", text: "󰈙" }[kind] || "󰈔"
  }
  function ask(what) {
    asking = what
    input.text = what === "rename" ? files.currentName().split("/").pop() : what === "filter" ? files.filter : ""
    input.forceActiveFocus()
    if (what === "rename") { var dot = input.text.lastIndexOf("."); input.select(0, dot > 0 ? dot : input.text.length) }
  }
  function answered() {
    var t = input.text, what = asking
    if (what === "empty") files.emptyTrash()
    if (what === "replace") files.choose(saveName.text, true)
    if (what === "rename" && !files.rename(t)) return
    if ((what === "folder" || what === "file") && !files.make(t, what === "folder")) return
    asking = ""
    keys.forceActiveFocus()
    if (what === "find") files.find(t)
  }
  function cancelled() { if (asking === "filter") files.filter = ""; asking = ""; keys.forceActiveFocus() }

  // Closing never cuts a copy in half: the window hides, and files ends when it is done.
  onClosing: function(e) { if (picking) files.cancel(); if (files.busy) { e.accepted = false; leaving = true; hide() } }
  Connections {
    target: files
    function onChanged() { if (root.leaving && !files.busy) Qt.quit() }
    function onFinished() { root.close() }
    function onReplaceAsked(name) { root.ask("replace") }
    function onSaid(text) { toast.text = text; toastTime.restart() }
    function onCurrentChanged() { list.positionViewAtIndex(files.current, ListView.Contain) }
  }

  component Label: Text {
    color: theme.foreground
    textFormat: Text.PlainText
    font.family: "Inter"
    font.pixelSize: 14
    elide: Text.ElideRight
    verticalAlignment: Text.AlignVCenter
  }

  Item {
    id: keys
    anchors.fill: parent
    focus: true
    Keys.onPressed: function(e) {
      e.accepted = true
      var k = e.key, t = e.text, ctrl = e.modifiers & Qt.ControlModifier
      var g = root.gPressed
      root.gPressed = false
      if (k === Qt.Key_Escape || (t === "?" && root.help)) {
        if (root.help) root.help = false
        else if (root.peeking) root.peeking = false
        else if (files.marks) files.clearMarks()
        else if (files.filter) files.filter = ""
        else if (files.found) files.go(files.path)
        else if (root.picking) root.close()
        return
      }
      if (t === "q" || (ctrl && k === Qt.Key_W)) { if (root.peeking) root.peeking = false; else root.close(); return }
      if (root.help) return
      if (k === Qt.Key_Space) { if (!e.isAutoRepeat && files.count) root.peeking = !root.peeking; return }
      if (k === Qt.Key_Down || t === "j") { files.current++; return }
      if (k === Qt.Key_Up || t === "k") { files.current--; return }
      if (root.peeking) {
        if (k === Qt.Key_Right || t === "l") peek.turn(1)
        else if (k === Qt.Key_Left || t === "h") peek.turn(-1)
        else if (k === Qt.Key_Return || k === Qt.Key_Enter) { root.peeking = false; root.enter() }
        return
      }
      if (root.picking && ctrl && (k === Qt.Key_Return || k === Qt.Key_Enter)) { root.choose(); return }
      if (root.saving && (k === Qt.Key_Tab || k === Qt.Key_Backtab)) { saveName.forceActiveFocus(); return }
      if (root.picking && k === Qt.Key_Tab) { files.nextFilter(); return }
      if (ctrl) {
        if (k === Qt.Key_C) files.copy(false)
        else if (k === Qt.Key_X) files.copy(true)
        else if (k === Qt.Key_V) files.paste()
        else if (k === Qt.Key_A) files.markAll()
        else if (k === Qt.Key_Z) files.undo()
        else if (k === Qt.Key_F) root.ask("find")
        else if (k === Qt.Key_D) files.current += 10
        else if (k === Qt.Key_U) files.current -= 10
        else if (k === Qt.Key_O) files.back()
        return
      }
      if (e.modifiers & Qt.AltModifier) { if (k === Qt.Key_Left) files.back(); else if (k === Qt.Key_Up) files.up(); return }
      if (k === Qt.Key_Right || t === "l" || k === Qt.Key_Return || k === Qt.Key_Enter) { if (!e.isAutoRepeat && (k === Qt.Key_Return || k === Qt.Key_Enter || !root.picking || files.isDir())) root.enter() }
      else if (k === Qt.Key_Left || t === "h" || k === Qt.Key_Backspace) files.up()
      else if (k === Qt.Key_PageDown) files.current += 10
      else if (k === Qt.Key_PageUp) files.current -= 10
      else if (t === "G" || k === Qt.Key_End) files.current = files.count
      else if (k === Qt.Key_Home || (t === "g" && g)) files.current = 0
      else if (t === "g") root.gPressed = true
      else if (t === "v") files.mark()
      else if (e.isAutoRepeat) return
      else if (t === "f") finder.show("jump")
      else if (t === "o" && files.count) finder.show("apps")
      else if (t === "z") files.zip()
      else if (t === "e") files.unzip()
      else if (t === "b") files.putBack()
      else if (t === "D") { if (files.inTrash && files.count) root.ask("empty") }
      else if (t === "E") files.eject()
      else if (t === "y") files.copy(false)
      else if (t === "x") files.copy(true)
      else if (t === "p") files.paste()
      else if (t === "d" || k === Qt.Key_Delete) files.trash()
      else if (t === "u") files.undo()
      else if ((t === "r" || k === Qt.Key_F2) && files.count) root.ask("rename")
      else if (t === "a") root.ask("folder")
      else if (t === "A") root.ask("file")
      else if (t === "/") root.ask("filter")
      else if (t === "s") root.ask("find")
      else if (t === ",") files.nextSort()
      else if (t === ".") files.toggleHidden()
      else if (t === "t") files.terminal()
      else if (t === "c") files.copyPath()
      else if (t === "~") files.go(files.places[0].path)
      else if (t >= "1" && t <= "9") { var place = files.places[Number(t) - 1]; if (place) files.go(place.path) }
      else if (t === "?") root.help = true
      else e.accepted = false
    }

    component Edge: Rectangle { width: 1; color: Qt.alpha(theme.foreground, 0.07) }

    // What another app is asking for
    Item {
      id: head
      width: parent.width
      height: root.picking ? 60 : 0
      visible: root.picking
      Label { id: wish; x: 20; height: parent.height; width: root.saving ? Math.min(implicitWidth, 260) : parent.width - done.width - kind.width - 70; text: (root.pick.title || (root.saving ? "save as" : root.pick.mode === "folder" || root.pick.mode === "savemany" ? "choose a folder" : "choose a file")).toLowerCase(); font.pixelSize: 16; font.weight: Font.DemiBold }
      Rectangle {
        visible: root.saving
        anchors { left: wish.right; leftMargin: 16; right: kind.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
        height: 36; radius: 9
        color: theme.raised
        border.color: Qt.alpha(theme.accent, saveName.activeFocus ? 0.5 : 0)
        TextInput {
          id: saveName
          anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
          verticalAlignment: TextInput.AlignVCenter
          clip: true
          text: root.pick.name || ""
          color: theme.foreground
          selectionColor: Qt.alpha(theme.accent, 0.35)
          selectedTextColor: theme.foreground
          font.family: "Inter"; font.pixelSize: 14
          Component.onCompleted: if (root.saving) { forceActiveFocus(); var dot = text.lastIndexOf("."); select(0, dot > 0 ? dot : text.length) }
          Keys.onReturnPressed: root.choose()
          Keys.onEnterPressed: root.choose()
          Keys.onEscapePressed: root.close()
          Keys.onTabPressed: keys.forceActiveFocus()
          Keys.onDownPressed: keys.forceActiveFocus()
        }
      }
      Label {
        id: kind
        anchors { right: done.left; rightMargin: text ? 16 : 0 }
        height: parent.height
        width: Math.min(implicitWidth, 200)
        text: root.pick.kind || ""
        color: theme.dim
        font.pixelSize: 13
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: files.nextFilter() }
      }
      Rectangle {
        id: done
        anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
        width: doneText.width + 28; height: 36; radius: 9
        color: Qt.alpha(theme.accent, press.containsMouse ? 0.3 : 0.2)
        Label { id: doneText; anchors.centerIn: parent; width: Math.min(implicitWidth, 240); text: root.chooseText; color: theme.accent; elide: Text.ElideMiddle }
        MouseArea { id: press; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.choose() }
      }
      Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Qt.alpha(theme.foreground, 0.07) }
    }

    // The folder around this one
    ListView {
      id: side
      visible: root.width > 860
      width: visible ? 214 : 0
      anchors { left: parent.left; leftMargin: visible ? 8 : 0; top: head.bottom; topMargin: 12; bottom: foot.top; bottomMargin: 8 }
      clip: true
      spacing: 2
      boundsBehavior: Flickable.StopAtBounds
      model: files.beside
      onModelChanged: Qt.callLater(function() { var i = files.beside.findIndex(function(r) { return r.path === files.path }); if (i >= 0) side.positionViewAtIndex(i, ListView.Contain) })
      delegate: ColumnRow { width: side.width; onPicked: modelData.dir ? files.go(modelData.path) : files.go(modelData.path.replace(/\/[^\/]*$/, "") || "/", modelData.path) }
    }
    Edge { visible: side.visible; anchors { left: side.right; leftMargin: 8; top: head.bottom; bottom: foot.top } }

    ListView {
      id: list
      anchors { left: side.right; leftMargin: side.visible ? 17 : 8; top: head.bottom; topMargin: 12; bottom: foot.top; bottomMargin: 8 }
      width: beside.visible ? Math.max(274, Math.min(420, root.width * 0.31)) : root.width - x - 8
      spacing: 2
      clip: true
      model: files
      currentIndex: files.current
      boundsBehavior: Flickable.StopAtBounds
      reuseItems: true
      delegate: Rectangle {
        id: row
        required property int index
        required property string name
        required property bool dir
        required property string size
        required property string date
        required property string kind
        required property bool marked
        required property bool cut
        width: list.width; height: 36; radius: 9
        opacity: cut ? 0.45 : 1
        color: index === files.current ? theme.selection : mouse.containsMouse ? Qt.alpha(theme.foreground, 0.04) : "transparent"
        Rectangle { visible: row.marked; x: 3; anchors.verticalCenter: parent.verticalCenter; width: 3; height: 18; radius: 2; color: theme.accent }
        Label { x: 12; height: parent.height; text: root.icon(row.kind); font.family: root.mono; font.pixelSize: 17; color: row.dir || row.marked ? theme.accent : theme.dim }
        Label { id: name; anchors.left: parent.left; anchors.leftMargin: 42; anchors.right: size.left; anchors.rightMargin: 12; height: parent.height; text: row.name; elide: Text.ElideMiddle }
        Label { id: size; anchors.right: date.left; width: list.width > 430 ? 84 : 0; visible: width > 0; height: parent.height; horizontalAlignment: Text.AlignRight; text: row.size; font.pixelSize: 12; color: theme.dim }
        Label { id: date; anchors.right: parent.right; anchors.rightMargin: 12; width: list.width > 430 ? 96 : 14; height: parent.height; horizontalAlignment: Text.AlignRight; text: list.width > 430 ? row.date : row.dir ? "󰅂" : ""; font.family: list.width > 430 ? "Inter" : root.mono; font.pixelSize: list.width > 430 ? 12 : 14; color: theme.dim }
        Item { id: ghost; Drag.dragType: Drag.Automatic; Drag.supportedActions: Qt.CopyAction }
        MouseArea {
          id: mouse
          anchors.fill: parent
          hoverEnabled: true
          preventStealing: true
          property point from
          onPressed: function(m) { from = Qt.point(m.x, m.y); files.current = row.index; if (m.modifiers & Qt.ControlModifier) files.mark() }
          onDoubleClicked: root.enter()
          // Dragging a row hands the file to another window.
          onPositionChanged: function(m) {
            if (!pressed || ghost.Drag.active || Math.abs(m.x - from.x) + Math.abs(m.y - from.y) < 12) return
            ghost.Drag.mimeData = { "text/uri-list": files.uris(row.index) }
            ghost.Drag.active = true
            ghost.Drag.active = false
          }
          onWheel: function(w) { w.accepted = false }
        }
      }
      Label { anchors.centerIn: parent; visible: !files.count; text: files.filter || files.found ? "nothing here by that name" : "empty"; color: theme.dim }
    }
    DropArea {
      anchors.fill: list
      keys: ["text/uri-list"]
      onDropped: function(d) { if (!d.source) { files.drop(d.urls); d.accept(Qt.CopyAction) } }
      Rectangle { anchors.fill: parent; visible: parent.containsDrag && !parent.drag.source; radius: 12; color: Qt.alpha(theme.accent, 0.06); border.color: Qt.alpha(theme.accent, 0.5) }
    }

    Edge { visible: beside.visible; anchors { left: list.right; leftMargin: 8; top: head.bottom; bottom: foot.top } }

    // What it is, or what is in it
    Item {
      id: beside
      readonly property bool folder: small.it.kind === "folder"
      visible: root.width > 620
      anchors { left: list.right; leftMargin: folder ? 17 : 29; right: parent.right; rightMargin: folder ? 8 : 20; top: head.bottom; topMargin: folder ? 12 : 20; bottom: foot.top; bottomMargin: 12 }
      Preview {
        id: small
        width: parent.width
        height: beside.folder ? parent.height : Math.min(parent.height - 130, written ? textHeight : sheet ? width * 1.35 : it.w ? Math.min(it.h, width * it.h / it.w) : width * 0.66)
        clip: true
        path: { files.count; files.current; return files.currentPath() }
      }
      Column {
        visible: !beside.folder && files.count > 0
        anchors { top: small.bottom; topMargin: 14 }
        width: parent.width
        spacing: 7
        Label { width: parent.width; text: small.it.name || ""; font.pixelSize: 18; font.weight: Font.DemiBold; elide: Text.ElideMiddle; bottomPadding: 4 }
        Repeater {
          model: [["size", small.it.size], [small.it.kind === "folder" ? "inside" : "picture", small.it.note], ["changed", small.it.date]].filter(function(r) { return !!r[1] })
          delegate: Item {
            required property var modelData
            width: parent.width; height: 18
            Label { text: parent.modelData[0]; font.pixelSize: 13; color: theme.dim }
            Label { anchors.right: parent.right; text: parent.modelData[1]; font.pixelSize: 13 }
          }
        }
      }
    }

    // Bottom line: a question, what is going on, or a hint
    Item {
      id: foot
      anchors { left: parent.left; leftMargin: 20; right: parent.right; rightMargin: 20; bottom: parent.bottom }
      height: 44
      Rectangle { x: -20; width: root.width; height: 1; color: Qt.alpha(theme.foreground, 0.07) }
      Rectangle { x: -20; width: root.width * Math.max(0, files.progress); height: 2; color: theme.accent; visible: files.progress >= 0 }
      Label {
        id: question
        height: parent.height
        visible: root.asking !== ""
        color: theme.accent
        text: ({ filter: "filter", find: "search in here", rename: "rename", folder: "new folder", file: "new file", empty: "empty the trash for good?   enter  yes     esc  no", replace: "\u201c" + saveName.text + "\u201d is already here. replace it?   enter  yes     esc  no" })[root.asking] || ""
      }
      TextInput {
        id: input
        anchors { left: question.right; leftMargin: 12; right: parent.right }
        height: parent.height
        visible: root.asking !== ""
        opacity: root.asking === "empty" || root.asking === "replace" ? 0 : 1
        clip: true
        verticalAlignment: TextInput.AlignVCenter
        color: theme.foreground
        selectionColor: Qt.alpha(theme.accent, 0.35)
        selectedTextColor: theme.foreground
        font.family: "Inter"; font.pixelSize: 14
        onTextEdited: if (root.asking === "filter") files.filter = text
        Keys.onEscapePressed: root.cancelled()
        Keys.onReturnPressed: root.answered()
        Keys.onEnterPressed: root.answered()
        Keys.onDownPressed: if (root.asking === "filter") files.current++
        Keys.onUpPressed: if (root.asking === "filter") files.current--
      }
      Label {
        height: parent.height
        width: parent.width - (hints.visible ? hints.width + 16 : 0)
        elide: Text.ElideLeft
        visible: root.asking === ""
        font.pixelSize: 12
        color: toast.text || files.busy ? theme.foreground : theme.dim
        text: files.busy ? files.busy + (files.progress >= 0 ? "   " + Math.floor(files.progress * 100) + "%" : "") : toast.text ? toast.text
          : files.title + (files.found ? "   \u201c" + files.found + "\u201d" : "") + (files.filter ? "   filter: " + files.filter : "") + "   " + (files.marks ? files.marks + " marked" : files.count === 1 ? "1 thing" : files.count + " things")
      }
      Hints {
        id: hints
        visible: !root.picking && root.asking === "" && root.width > 620
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        keys: ["space", "peek", "enter", "open", "f", "jump", "/", "filter", "?", "keys"]
      }
      QtObject { id: toast; property string text: "" }
      Timer { id: toastTime; interval: 3500; onTriggered: toast.text = "" }
    }

    // Peek
    Rectangle {
      anchors.fill: parent
      visible: root.peeking
      color: theme.background
      MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: root.peeking = false }
      Label { x: 28; y: 18; width: parent.width - 56; horizontalAlignment: Text.AlignHCenter; text: peek.it.name || ""; font.weight: Font.DemiBold; elide: Text.ElideMiddle }
      Preview { id: peek; big: true; visible: root.peeking; anchors.fill: parent; anchors.margins: 56; anchors.leftMargin: 40; anchors.rightMargin: 40; path: { files.count; files.current; return files.currentPath() } }
      Label {
        anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 18
        font.pixelSize: 12; color: theme.dim
        text: [peek.sheet && peek.it.kind !== "html" ? "page " + peek.page : peek.it.note, "j k  next file", peek.sheet ? "h l  read on" : peek.it.kind === "video" || peek.it.kind === "audio" ? "h l  5 seconds" : peek.written ? "h l  scroll" : "", root.picking ? "enter  choose" : "enter  open", "space  close"].filter(Boolean).join("      ")
      }
    }

    Finder {
      id: finder
      onClosed: keys.forceActiveFocus()
      onPicked: function(id, always) { if (id.startsWith("/")) files.go(id); else files.openWith(id, always) }
    }

    // Keys
    Rectangle {
      anchors.fill: parent
      visible: root.help
      color: theme.background
      MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: root.help = false }
      Grid {
        anchors.centerIn: parent
        columns: root.width > 760 ? 4 : 2
        columnSpacing: 22; rowSpacing: 9
        Repeater {
          model: ["j k", "move", "y", "copy", "h l", "out, in", "x", "cut", "space", "peek", "p", "paste", "enter", "open", "d", "to the trash", "gg G", "top, bottom", "u", "undo", "/", "filter", "r", "rename", "s", "search in here", "a", "new folder", "v", "mark", "A", "new file", "ctrl a", "mark all", "c", "copy the path", ",", "sort", "t", "terminal here", ".", "hidden files", "ctrl o", "go back", "1 - 9", "places", "o", "open with", "f", "jump anywhere", "z", "zip", "b", "put back from trash", "e", "unzip", "D", "empty the trash", "E", "eject the drive", "ctrl enter", "choose this folder", "q", "close"]
          delegate: Label { required property string modelData; required property int index; width: index % 2 ? 150 : 60; horizontalAlignment: index % 2 ? Text.AlignLeft : Text.AlignRight; text: modelData; color: index % 2 ? Qt.alpha(theme.foreground, 0.8) : theme.accent }
        }
      }
    }
  }
}
