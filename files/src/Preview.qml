// Shows one file: small beside the list, or big as a peek.
import QtQuick

Item {
  id: view
  property string path: ""
  property bool big: false
  property int page: 1
  property var it: ({})
  property url drawn: ""
  property string html: ""
  readonly property bool sheet: it.kind === "pdf" || it.kind === "office" || it.kind === "html"
  readonly property bool written: it.kind === "text" || (it.kind === "archive" && html !== "")
  readonly property real textHeight: html ? rich.height : words.implicitHeight

  function turn(d) {
    var f = sheet ? paper : text, end = Math.max(0, f.contentHeight - f.height)
    if (player.item) player.item.seek(d * 5)
    // Through the page, then on to the next one.
    else if (sheet && it.kind !== "html" && (d > 0 ? f.contentY >= end - 2 : f.contentY <= 2)) { if (page + d >= 1) files.picture(path, page + d) }
    else f.contentY = Math.max(0, Math.min(end, f.contentY + d * f.height * 0.8))
  }
  function load() { page = 1; drawn = ""; html = ""; text.contentY = 0; it = visible && path ? files.look(path, big, text.width) : ({}); if (it.html) html = it.html }
  onPathChanged: wait.restart()
  onVisibleChanged: load()
  // Holding j runs past files without reading each one.
  Timer { id: wait; interval: view.big ? 1 : 70; onTriggered: view.load() }
  Connections {
    target: files
    function onPictured(path, page, url) { if (path === view.path && path === view.it.path) { paper.contentY = 0; view.page = page; view.drawn = url } }
    function onDressed(path, big, html) { if (path === view.path && path === view.it.path && big === view.big) view.html = html }
  }

  Image {
    id: image
    readonly property bool used: view.it.kind === "image" || (view.sheet && !view.big) || (view.it.kind === "video" && !view.big)
    // Small pictures keep their size.
    width: Math.min(view.width, view.it.w || view.width)
    height: Math.min(view.height, view.it.h || view.height)
    x: view.big ? (view.width - width) / 2 : 0
    y: view.big ? (view.height - height) / 2 : 0
    visible: used
    asynchronous: true
    autoTransform: true
    source: view.it.kind === "image" ? view.it.url : view.drawn
    sourceSize: view.big ? Qt.size(2400, 2400) : Qt.size(700, 700)
    fillMode: Image.PreserveAspectFit
    horizontalAlignment: view.big ? Image.AlignHCenter : Image.AlignLeft
    verticalAlignment: view.big ? Image.AlignVCenter : Image.AlignTop
  }
  // Rounds the corners, by drawing the background over them.
  Rectangle {
    visible: image.visible && image.status === Image.Ready
    x: image.x + (view.big ? (image.width - image.paintedWidth) / 2 : 0) - 12
    y: image.y + (image.height - image.paintedHeight) / 2 - 12
    width: image.paintedWidth + 24; height: image.paintedHeight + 24
    radius: 24; color: "transparent"; border.width: 12; border.color: theme.background
  }
  // A page, big enough to read.
  Flickable {
    id: paper
    anchors.fill: parent
    visible: view.big && view.sheet
    clip: true
    contentHeight: leaf.height
    boundsBehavior: Flickable.StopAtBounds
    Behavior on contentY { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
    Image {
      id: leaf
      anchors.horizontalCenter: parent.horizontalCenter
      width: Math.min(paper.width, 900)
      height: implicitWidth > 0 ? width * implicitHeight / implicitWidth : 0
      asynchronous: true
      source: paper.visible ? view.drawn : ""
    }
    Text { anchors.horizontalCenter: parent.horizontalCenter; y: 200; visible: !view.drawn.toString(); text: "opening it"; color: theme.dim; font.family: "Inter"; font.pixelSize: 14 }
  }
  Flickable {
    id: text
    anchors.fill: parent
    visible: view.written
    clip: true
    contentHeight: view.textHeight
    boundsBehavior: Flickable.StopAtBounds
    TextEdit {
      id: rich
      visible: view.html !== ""
      width: view.big && view.it.html ? Math.min(text.width, 800) : text.width
      x: (text.width - width) / 2
      height: implicitHeight
      readOnly: true
      activeFocusOnPress: false
      textFormat: TextEdit.RichText
      wrapMode: TextEdit.Wrap
      color: theme.foreground
      text: view.html
    }
    Text {
      id: words
      visible: !rich.visible
      width: text.width
      text: view.it.kind === "text" ? (view.html ? "" : view.it.text.slice(0, view.big ? 200000 : 3000)) : ""
      textFormat: Text.PlainText
      wrapMode: Text.WrapAnywhere
      color: Qt.alpha(theme.foreground, view.big ? 0.9 : 0.6)
      font.family: "JetBrainsMono Nerd Font"
      font.pixelSize: view.big ? 14 : 11
      lineHeight: 1.3
    }
  }
  // A folder shows what is in it, as the next column.
  ListView {
    anchors.fill: parent
    visible: !view.big && view.it.kind === "folder"
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    model: visible ? files.inside(view.it.path) : []
    delegate: ColumnRow { width: ListView.view.width; onPicked: files.go(view.it.path, modelData.path) }
  }
  Loader {
    id: player
    anchors.fill: parent
    active: view.big && view.visible && (view.it.kind === "video" || view.it.kind === "audio")
    source: active ? "Player.qml" : ""
    onLoaded: item.source = view.it.url
    Connections { target: view; function onItChanged() { if (player.item && view.it.url) player.item.source = view.it.url } }
  }
  Text {
    anchors.centerIn: parent
    visible: !!view.it.kind && (view.big || view.it.kind !== "folder") && !image.used && !view.written && !view.sheet && !(view.big && view.it.kind === "video")
    text: root.icon(view.it.kind || "other")
    color: Qt.alpha(theme.accent, 0.5)
    font.family: "JetBrainsMono Nerd Font"
    font.pixelSize: view.big ? 110 : 64
  }
}
