// Stands in for Omarchy's KeyboardPanel: holds a page's content inside control's card.
import QtQuick
import qs.Commons

Item {
  id: host
  property Item anchorItem: null
  property var owner: null
  property var bar: null
  property bool open: false
  property Item focusTarget: null
  property real contentWidth: 0
  property real contentHeight: 0
  property Component content: null
  property bool wanted: false
  readonly property var control: owner ? owner.control : null
  readonly property Item loadedContent: loader.item
  readonly property real loadedContentHeight: loader.item ? loader.item.implicitHeight : 0

  function ensureContent() { wanted = true; return loader.item }
  function fittedContentWidth(w, cap) { return w }
  function fittedContentHeight(h, cap) {
    var room = control ? control.pageRoom : h
    return Math.round(Math.min(Math.max(1, Number(h) || 1), room, cap > 0 ? cap : room))
  }

  parent: control ? control.pageHolder : null
  width: parent ? parent.width : 0
  height: contentHeight
  visible: open
  onOpenChanged: {
    if (!open) return
    wanted = true
    Qt.callLater(function() { if (host.open && host.loadedContent) host.loadedContent.forceActiveFocus() })
  }
  onContentHeightChanged: if (open && control) control.pageHeight = contentHeight
  onVisibleChanged: if (visible && control) control.pageHeight = contentHeight

  opacity: open ? 1 : 0
  Behavior on opacity { NumberAnimation { duration: Style.duration(140) } }

  Loader {
    id: loader
    anchors.fill: parent
    active: host.wanted
    sourceComponent: host.content
  }
}
