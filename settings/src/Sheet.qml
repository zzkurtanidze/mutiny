import QtQuick

// A page: its name on top, then cards of rows the keys can walk through.
Item {
  id: sheet
  readonly property bool isSheet: true
  property string title
  property string note
  default property alias content: body.data
  property Item currentLine: null
  property int index: -1
  property string currentKey: ""
  readonly property bool focused: root.zone === "page" && root.shown === sheet
  readonly property var page: { for (var i = 0; i < root.pages.length; i++) if (root.pages[i].name === title) return root.pages[i]; return ({}) }
  // Rows stay a comfortable width however wide the window is, in the middle of it.
  readonly property real column: Math.max(200, Math.min(width - 48, 720))

  // Every row that can be selected, top to bottom, with the card it sits in.
  function entries() {
    var out = [], group = ""
    function walk(item) {
      var kids = item.children
      for (var i = 0; i < kids.length; i++) {
        var c = kids[i]
        if (!c.visible) continue
        if (c.isLine) { if (c.selectable) out.push({ line: c, group: group }) }
        else if (c.isGroup) { group = c.title; walk(c); group = "" }
        else walk(c)
      }
    }
    walk(body)
    return out
  }
  function lines() { return entries().map(function(e) { return e.line }) }
  function pick(line) {
    currentLine = line
    if (!line) return
    index = lines().indexOf(line)
    currentKey = line.key
    var y = line.mapToItem(body, 0, 0).y
    if (y < flick.contentY + 8) flick.contentY = Math.max(0, y - 56)
    else if (y + line.height > flick.contentY + flick.height - 8)
      flick.contentY = Math.min(Math.max(0, flick.contentHeight - flick.height), y + line.height - flick.height + 32)
  }
  function arrive() { var l = lines(); if (l.indexOf(currentLine) < 0) pick(l[0] || null) }
  function move(by) {
    var l = lines()
    if (!l.length) return
    var i = l.indexOf(currentLine)
    pick(l[Math.max(0, Math.min(l.length - 1, i < 0 ? 0 : i + by))])
  }
  function activate() { if (currentLine) currentLine.activated() }
  function adjust(by) { if (currentLine && currentLine.adjustable) { currentLine.adjusted(by); return true } return false }
  function remove() { if (currentLine) currentLine.removed() }
  function copy() { if (currentLine && currentLine.value) app.copy(currentLine.value) }
  // Rows come and go as the system changes; the selection stays on the same thing.
  function settle() {
    var l = lines()
    if (currentLine && l.indexOf(currentLine) >= 0) return
    if (index < 0) { arrive(); return }
    for (var i = 0; i < l.length; i++) if (l[i].key === currentKey) { pick(l[i]); return }
    pick(l[Math.min(index, l.length - 1)] || null)
  }
  Timer { interval: 200; repeat: true; running: sheet.focused; onTriggered: sheet.settle() }

  // The page's name, with its sign and a word on how things stand
  Item {
    id: head
    x: (parent.width - sheet.column) / 2
    width: sheet.column
    height: 92
    Rectangle {
      id: tile
      y: 26; width: 40; height: 40
      radius: Math.min(10, theme.radius)
      color: Qt.alpha(theme.accent, 0.14)
      Txt { anchors.centerIn: parent; text: sheet.page.icon || ""; font.family: root.mono; font.pixelSize: 22; color: theme.accent }
    }
    Txt {
      x: 54; y: sheet.note !== "" ? 24 : 32; width: parent.width - 54; height: 28
      text: sheet.title
      font.pixelSize: 22; font.weight: Font.DemiBold
    }
    Txt {
      x: 54; y: 51; width: parent.width - 54; height: 18
      text: sheet.note
      color: theme.dim; font.pixelSize: 13
    }
  }

  Flickable {
    id: flick
    anchors { fill: parent; topMargin: head.height }
    clip: true
    contentHeight: body.height + 40
    boundsBehavior: Flickable.StopAtBounds
    Column { id: body; x: head.x; width: sheet.column; spacing: 22 }
  }
  Rectangle {
    visible: flick.contentHeight > flick.height
    anchors { right: parent.right; rightMargin: 4 }
    y: head.height + flick.contentY / flick.contentHeight * flick.height
    width: 4; radius: 2
    height: Math.max(24, flick.height / flick.contentHeight * flick.height)
    color: Qt.alpha(theme.foreground, 0.14)
  }
}
