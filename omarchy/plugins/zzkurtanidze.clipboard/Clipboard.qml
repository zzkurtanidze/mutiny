import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "ClipboardHistory.js" as ClipboardHistory

Item {
  id: root

  property string omarchyPath: Quickshell.env("OMARCHY_PATH")
  property bool opened: false
  property string filterText: ""
  property int selectedIndex: 0
  property bool cursorActive: false
  property bool clearConfirmOpen: false
  property var history: []
  // vim: "normal" moves/acts, "search" types into the filter
  property string mode: "normal"
  property string pendingKey: ""
  property real rise: 0
  property string flash: ""

  property string historyPath: Quickshell.env("HOME") + "/.local/state/omarchy/clipboard-history.json"
  property string captureScript: root.omarchyPath + "/shell/plugins/clipboard/capture.sh"
  // Shares the [menu] surface tokens — themes that style the menu also
  // style the clipboard. Selected-row colors composed in the
  // singleton so consumers drop them straight into Rectangle bindings.
  property color background: Commons.Color.menu.background
  property color foreground: Commons.Color.menu.text
  property color border: Commons.Color.menu.border
  property var borderSpec: Border.surfaceSpec("menu", "border", border, Math.max(1, Style.space(2)))
  property color scrim: Commons.Color.menu.scrim
  property color selectedBackground: Commons.Color.menu.selectedBackground
  property color selectedText: Commons.Color.menu.selectedText
  readonly property int cornerRadius: Style.cornerRadius
  property string fontFamily: Style.font.menuFamily
  property int contentMargin: Style.spacing.panelPadding
  property int headerHeight: Math.max(Style.space(34), Style.font.title + Style.spacing.controlPaddingY * 2)
  property int contentSpacing: Style.spacing.md
  property int cardWidth: Math.min(Style.space(875), panel.width - Style.gapsOut * 2)
  property int cardHeight: Math.min(Style.space(600), panel.height - Style.gapsOut * 2)
  property int rowHeight: Math.max(Style.space(50), Style.font.body + Style.font.caption + Style.spacing.rowPaddingX * 2)
  property int historyLimit: 500

  function open(payloadJson) {
    root.opened = true
    root.mode = "normal"
    root.pendingKey = ""
    root.rise = 0
    riseAnim.restart()
    root.filterText = ""
    root.selectedIndex = 0
    root.cursorActive = true
    root.disarmPointer()
    root.rebuildDisplay()
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  function close() {
    root.cancelClearHistory()
    root.opened = false
  }

  function toggle() {
    if (root.opened) root.close()
    else root.open("{}")
  }

  function normalizeEntry(value) {
    return ClipboardHistory.normalizeEntry(value)
  }

  function entryKey(entry) {
    return ClipboardHistory.entryKey(entry)
  }

  function loadHistory(raw) {
    root.history = ClipboardHistory.parseHistory(raw)
    if (root.opened) root.rebuildDisplay()
  }

  function saveHistory() {
    historyFile.setText(JSON.stringify(root.history.slice(0, root.historyLimit), null, 2) + "\n")
  }

  function addClipboardEntry(entry) {
    var normalized = ClipboardHistory.normalizeEntry(entry)
    if (!normalized) return

    root.history = ClipboardHistory.addEntry(root.history, normalized, root.historyLimit)
    root.saveHistory()
    if (root.opened) root.rebuildDisplay()
  }

  function addClipboardJson(line) {
    root.addClipboardEntry(ClipboardHistory.parseEntryJson(line))
  }

  function requestClearHistory() {
    if (root.history.length === 0) return
    clearConfirm.selectedIndex = 1
    root.clearConfirmOpen = true
  }

  function cancelClearHistory() {
    root.clearConfirmOpen = false
    root.disarmPointer()
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  function confirmClearHistory() {
    root.history = ClipboardHistory.clearHistory()
    root.saveHistory()
    root.selectedIndex = 0
    root.cursorActive = false
    root.disarmPointer()
    root.clearConfirmOpen = false
    root.rebuildDisplay()
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  function removeDisplayIndex(index) {
    if (index < 0 || index >= displayModel.count) return

    var row = displayModel.get(index)
    root.history = ClipboardHistory.removeEntryAt(root.history, row.historyIndex)
    root.saveHistory()

    if (displayModel.count <= 1) {
      root.selectedIndex = 0
      root.cursorActive = false
    } else if (root.selectedIndex >= displayModel.count - 1) {
      root.selectedIndex = displayModel.count - 2
    }

    root.disarmPointer()
    root.rebuildDisplay()
  }

  function rebuildDisplay() {
    var rows = ClipboardHistory.displayRows(root.history, root.filterText, 120, Commons.I18n.t, Commons.I18n.tn, Commons.I18n.formatNumber)

    displayModel.clear()
    for (var i = 0; i < rows.length; i++) {
      var row = rows[i]
      displayModel.append({
        entryType: row.entryType,
        fullText: row.fullText,
        previewText: row.previewText,
        previewImage: row.previewImage ? Util.fileUrl(row.previewImage) : "",
        path: row.path,
        mime: row.mime,
        historyIndex: row.index
      })
    }

    if (displayModel.count === 0) selectedIndex = 0
    else if (selectedIndex >= displayModel.count) selectedIndex = displayModel.count - 1
    else if (selectedIndex < 0) selectedIndex = 0

    Qt.callLater(function() {
      if (displayModel.count > 0) resultList.positionViewAtIndex(root.selectedIndex, ListView.Contain)
    })
  }

  // Preview text is composed imperatively, so rebuild it when the
  // language (and with it the string catalog) changes under an open panel.
  Connections {
    target: Commons.I18n
    function onStringsChanged() { if (root.opened) root.rebuildDisplay() }
  }

  function select(delta) {
    if (displayModel.count === 0) return
    root.disarmPointer()
    if (!cursorActive) {
      cursorActive = true
      selectedIndex = delta < 0 ? displayModel.count - 1 : 0
    } else {
      selectedIndex = Math.max(0, Math.min(displayModel.count - 1, selectedIndex + delta))
    }
    resultList.positionViewAtIndex(selectedIndex, ListView.Contain)
  }

  function selectAbsolute(index) {
    if (displayModel.count === 0) return
    root.disarmPointer()
    root.cursorActive = true
    root.selectedIndex = Math.max(0, Math.min(index, displayModel.count - 1))
    resultList.positionViewAtIndex(root.selectedIndex, ListView.Contain)
  }

  function setFilter(nextFilter) {
    root.filterText = nextFilter
    root.selectedIndex = 0
    root.cursorActive = true
    root.disarmPointer()
    root.rebuildDisplay()
  }

  function disarmPointer() {
    pointerGate.reset()
  }

  function selectFromPointer(index, item, mouse) {
    if (!pointerGate.moved(item, mouse)) return
    root.cursorActive = true
    root.selectedIndex = index
  }

  function activateIndex(index) {
    if (index < 0 || index >= displayModel.count) return
    var row = displayModel.get(index)
    root.applySelected(row)
  }

  function copyIndex(index) {
    if (index < 0 || index >= displayModel.count) return
    var row = displayModel.get(index)
    root.copySelected(row)
  }

  function openIndex(index) {
    if (index < 0 || index >= displayModel.count) return
    var row = displayModel.get(index)
    root.openSelected(row)
  }

  function applySelected(row) {
    if (!row) return
    root.opened = false
    if (row.entryType === "image") {
      Quickshell.execDetached([root.omarchyPath + "/bin/omarchy-clipboard-paste-file", row.mime, row.path])
    } else if (row.fullText) {
      Quickshell.execDetached([root.omarchyPath + "/bin/omarchy-clipboard-paste-text", "--shift-insert", "--history-index", String(row.historyIndex)])
    }
  }

  function copySelected(row) {
    if (!row) return
    root.opened = false
    if (row.entryType === "image") {
      Quickshell.execDetached([root.omarchyPath + "/bin/omarchy-clipboard-paste-file", "--copy-only", row.mime, row.path])
    } else if (row.fullText) {
      Quickshell.execDetached([root.omarchyPath + "/bin/omarchy-clipboard-paste-text", "--copy-only", "--history-index", String(row.historyIndex)])
    }
  }

  function openSelected(row) {
    if (!row) return
    root.opened = false
    Quickshell.execDetached([root.omarchyPath + "/bin/omarchy-clipboard-open", "--history-index", String(row.historyIndex)])
  }

  Component.onCompleted: initProc.running = true

  ListModel { id: displayModel }

  PointerMoveGate {
    id: pointerGate
    referenceItem: card
  }

  FileView {
    id: historyFile
    path: root.historyPath
    watchChanges: true
    atomicWrites: true
    printErrors: false
    onLoaded: root.loadHistory(text())
    onLoadFailed: root.loadHistory("[]")
    onFileChanged: reload()
  }

  // Reap watchers left behind by a previous shell instance, then start our
  // own. The pdeathsig on the watchers makes the kernel kill them whenever
  // the shell exits, however it exits, so no further lifecycle management.
  Process {
    id: initProc
    command: ["pkill", "-f", "wl-paste .*--watch .*/shell/plugins/clipboard/capture\\.sh"]
    onExited: {
      currentProc.running = true
      textWatchProc.running = true
      imageWatchProc.running = true
    }
  }

  Process {
    id: currentProc
    command: [root.captureScript]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.addClipboardJson(text)
    }
  }

  Process {
    id: textWatchProc
    command: ["setpriv", "--pdeathsig", "TERM", "wl-paste", "--type", "text", "--watch", root.captureScript, "text"]
    onExited: watchRestartTimer.restart()
    stdout: SplitParser {
      onRead: function(data) { root.addClipboardJson(data) }
    }
  }

  Process {
    id: imageWatchProc
    command: ["setpriv", "--pdeathsig", "TERM", "wl-paste", "--type", "image/png", "--watch", root.captureScript, "image/png"]
    onExited: watchRestartTimer.restart()
    stdout: SplitParser {
      onRead: function(data) { root.addClipboardJson(data) }
    }
  }

  // A watcher that dies takes clipboard history with it, silently: copying still
  // works, the picker still opens, and the old entries are all still there, so
  // nothing recorded until the next shell reload. Bring it back instead.
  Timer {
    id: watchRestartTimer
    interval: 1000
    repeat: false
    onTriggered: {
      if (!textWatchProc.running) textWatchProc.running = true
      if (!imageWatchProc.running) imageWatchProc.running = true
    }
  }


  // ------------------------------------------------------------ helpers (shelf)

  readonly property color accent: Commons.Color.accent
  readonly property color glass: Qt.rgba(root.background.r, root.background.g, root.background.b, 0.84)
  readonly property int shelfHeight: Style.space(316)
  readonly property int tileW: Style.space(232)
  readonly property int tileH: Style.space(224)
  readonly property int gapS: Style.space(4)
  readonly property int gapM: Style.space(8)
  readonly property int gapL: Style.space(12)

  function kindOf(type, text) {
    if (type === "image") return "Image"
    if (type === "file") return "File"
    var t = String(text || "").trim()
    if (/^https?:\/\/\S+$/.test(t)) return "Link"
    if (/^#?[0-9a-fA-F]{6}$/.test(t) || /^rgba?\(/.test(t)) return "Color"
    if (/[{};]\s*$/m.test(t) || /^\s*(import|const|let|def|function|class|SELECT|<\w)/m.test(t)) return "Code"
    return "Text"
  }
  function glyphOf(kind) {
    return ({ Image: "󰋩", File: "󰈔", Link: "󰌹", Color: "󰏘", Code: "󰅩", Text: "󰦨" })[kind] || "󰦨"
  }
  function sizeOf(type, text) {
    if (type === "image") return ""
    var n = String(text || "").length
    var lines = String(text || "").split("\n").length
    return lines > 1 ? lines + " lines" : n + (n === 1 ? " char" : " chars")
  }
  function say(t) { root.flash = t; flashTimer.restart() }

  NumberAnimation { id: riseAnim; target: root; property: "rise"; from: 0; to: 1; duration: Style.duration(220); easing.type: Easing.OutCubic }
  Timer { id: flashTimer; interval: 1400; onTriggered: root.flash = "" }
  Timer { id: pendingTimer; interval: 900; onTriggered: root.pendingKey = "" }

  // Vim keys. Returns true when handled.
  function normalKey(event) {
    var k = event.key, t = event.text, shift = event.modifiers & Qt.ShiftModifier
    var ctrl = event.modifiers & Qt.ControlModifier
    var p = root.pendingKey
    root.pendingKey = ""
    if (t === "q") { root.close(); return true }
    if (k === Qt.Key_Escape) { if (root.filterText) root.setFilter(""); else root.close(); return true }
    if (ctrl && (k === Qt.Key_D)) { root.select(5); return true }
    if (ctrl && (k === Qt.Key_U)) { root.select(-5); return true }
    if (t === "h" || t === "k" || k === Qt.Key_Left || k === Qt.Key_Up) { root.select(-1); return true }
    if (t === "l" || t === "j" || k === Qt.Key_Right || k === Qt.Key_Down) { root.select(1); return true }
    if (t === "w") { root.select(5); return true }
    if (t === "b") { root.select(-5); return true }
    if (t === "0" || t === "^") { root.selectAbsolute(0); return true }
    if (t === "$" || t === "G") { root.selectAbsolute(displayModel.count - 1); return true }
    if (t === "g") { if (p === "g") root.selectAbsolute(0); else { root.pendingKey = "g"; pendingTimer.restart() } return true }
    if (t === "d") { if (p === "d") root.removeDisplayIndex(root.selectedIndex); else { root.pendingKey = "d"; pendingTimer.restart() } return true }
    if (t === "x" || k === Qt.Key_Delete) { root.removeDisplayIndex(root.selectedIndex); return true }
    if (t === "D") { root.requestClearHistory(); return true }
    if (t === "/" || t === "i") { root.mode = "search"; return true }
    if (t === "y") { root.copyIndex(root.selectedIndex); return true }
    if (t === "o") { root.openIndex(root.selectedIndex); return true }
    if (t === "p" || k === Qt.Key_Return || k === Qt.Key_Enter) {
      if (shift || t === "P") root.copyIndex(root.selectedIndex)
      else root.activateIndex(root.selectedIndex)
      return true
    }
    if (t >= "1" && t <= "9" && t.length === 1) { root.selectAbsolute(parseInt(t, 10) - 1); return true }
    return k !== Qt.Key_Tab   // swallow other keys in normal mode
  }

  function searchKey(event) {
    var k = event.key
    if (k === Qt.Key_Escape) { root.mode = "normal"; return true }
    if (k === Qt.Key_Return || k === Qt.Key_Enter) {
      root.mode = "normal"
      if (event.modifiers & Qt.ControlModifier) root.activateIndex(root.selectedIndex)
      return true
    }
    if (k === Qt.Key_Down || k === Qt.Key_Right) { root.select(1); return true }
    if (k === Qt.Key_Up || k === Qt.Key_Left) { root.select(-1); return true }
    if (Util.editsFilter(event, root.filterText)) { root.setFilter(Util.editedFilter(event, root.filterText)); return true }
    if (event.text && event.text.length === 1 && event.text.charCodeAt(0) >= 32 && event.text.charCodeAt(0) !== 127) {
      root.setFilter(root.filterText + event.text); return true
    }
    return false
  }

  OverlayWindow {
    id: panel
    shown: root.opened
    WlrLayershell.namespace: "zzkurtanidze-clipboard"

    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.18 * root.rise) }
    MouseArea { anchors.fill: parent; onClicked: root.close() }

    // ---------------------------------------------------------------- shelf
    Item {
      id: card
      width: parent.width - Style.space(24)
      height: root.shelfHeight
      anchors.horizontalCenter: parent.horizontalCenter
      y: parent.height - (height + Style.space(12)) * root.rise
      opacity: root.rise

      MouseArea { anchors.fill: parent; onClicked: {} }

      Rectangle {
        anchors.fill: parent
        radius: Style.space(18)
        color: root.glass
        border.width: 1
        border.color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.09)
      }

      Item {
        id: keyCatcher
        anchors.fill: parent
        focus: true
        z: root.clearConfirmOpen ? 20 : 0
        Keys.priority: Keys.BeforeItem
        Keys.onPressed: function(event) {
          if (root.clearConfirmOpen) { if (clearConfirm.handleKey(event)) event.accepted = true; return }
          if (root.mode === "search") event.accepted = root.searchKey(event)
          else event.accepted = root.normalKey(event)
        }
        ConfirmDialog {
          id: clearConfirm
          anchors.fill: parent
          opened: root.clearConfirmOpen
          z: 10
          message: Commons.I18n.t("clipboard.deleteHistory")
          confirmText: Commons.I18n.t("common.delete")
          background: root.background
          foreground: root.foreground
          scrim: root.scrim
          selectedBackground: root.selectedBackground
          selectedText: root.selectedText
          fontFamily: root.fontFamily
          cornerRadius: root.cornerRadius
          onCanceled: root.cancelClearHistory()
          onConfirmed: root.confirmClearHistory()
        }
      }

      // ---- top strip: mode pill · search · count / help
      Item {
        id: strip
        x: root.gapL + root.gapS
        y: root.gapL
        width: parent.width - 2 * (root.gapL + root.gapS)
        height: Style.space(30)

        Rectangle {
          id: modePill
          anchors.verticalCenter: parent.verticalCenter
          width: modeText.implicitWidth + Style.space(14)
          height: Style.space(20)
          radius: height / 2
          color: root.mode === "search" ? root.accent : Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.14)
          Text { font.capitalization: Font.AllLowercase;
            id: modeText
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: root.mode === "search" ? "SEARCH" : (root.pendingKey ? root.pendingKey : "NORMAL")
            color: root.mode === "search" ? root.background : root.accent
            font.family: "Inter"; font.pixelSize: Style.font.caption; font.weight: Font.Bold
            font.letterSpacing: 0.6
          }
        }

        Text {
          id: searchText
          anchors.left: modePill.right
          anchors.leftMargin: root.gapM + root.gapS
          anchors.right: rightInfo.left
          anchors.rightMargin: root.gapL
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: root.filterText !== "" ? root.filterText : (root.mode === "search" ? "" : "clipboard")
          color: root.foreground
          opacity: root.filterText !== "" || root.mode === "search" ? 1 : 0.9
          font.family: "Inter"; font.pixelSize: Style.font.subtitle; font.weight: Font.DemiBold
          elide: Text.ElideRight
          Rectangle {   // caret
            visible: root.mode === "search"
            x: Math.min(parent.contentWidth + 2, parent.width); anchors.verticalCenter: parent.verticalCenter
            width: 2; height: parent.font.pixelSize + 2; radius: 1; color: root.accent
            SequentialAnimation on opacity { running: root.mode === "search"; loops: Animation.Infinite
              NumberAnimation { to: 0; duration: 500 } NumberAnimation { to: 1; duration: 500 } }
          }
        }

        Text { font.capitalization: Font.AllLowercase;
          id: rightInfo
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: root.flash !== "" ? root.flash
            : (root.mode === "search" ? "enter done · esc normal"
            : "h l move · ↵ paste · y copy · dd delete · / search · q quit")
          color: root.foreground
          opacity: 0.42
          font.family: "Inter"; font.pixelSize: Style.font.caption
        }
      }

      // ---- cards
      ListView {
        id: resultList
        x: root.gapL
        anchors.top: strip.bottom
        anchors.topMargin: root.gapL
        width: parent.width - 2 * root.gapL
        height: root.tileH + Style.space(16)
        orientation: ListView.Horizontal
        model: displayModel
        spacing: root.gapL
        clip: true
        leftMargin: root.gapS
        rightMargin: root.gapS
        topMargin: Style.space(6)
        boundsBehavior: Flickable.StopAtBounds
        highlightMoveDuration: Style.duration(140)
        currentIndex: root.selectedIndex
        preferredHighlightBegin: width / 2 - root.tileW / 2
        preferredHighlightEnd: width / 2 + root.tileW / 2
        highlightRangeMode: ListView.ApplyRange

        delegate: Item {
          id: tile
          required property int index
          required property string entryType
          required property string previewText
          required property string fullText
          required property string previewImage
          readonly property bool sel: root.cursorActive && index === root.selectedIndex
          readonly property string kind: root.kindOf(entryType, fullText)
          width: root.tileW
          height: root.tileH
          scale: sel ? 1.0 : 0.965
          Behavior on scale { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

          Rectangle {
            id: face
            anchors.fill: parent
            radius: Style.space(12)
            color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, tile.sel ? 0.075 : 0.045)
            border.width: tile.sel ? 2 : 1
            border.color: tile.sel ? root.accent : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.07)
            clip: true

            // header
            Item {
              id: hdr
              x: root.gapM + root.gapS; y: root.gapM
              width: parent.width - 2 * (root.gapM + root.gapS)
              height: Style.space(22)
              Text { font.capitalization: Font.AllLowercase;
                id: hdrGlyph
                anchors.verticalCenter: parent.verticalCenter
                text: root.glyphOf(tile.kind)
                color: tile.sel ? root.accent : root.foreground
                opacity: tile.sel ? 1 : 0.6
                font.family: Style.font.menuFamily; font.pixelSize: Style.font.body
              }
              Text { font.capitalization: Font.AllLowercase;
                anchors.left: hdrGlyph.right; anchors.leftMargin: root.gapS + 2
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: tile.kind
                color: root.foreground
                opacity: tile.sel ? 0.95 : 0.6
                font.family: "Inter"; font.pixelSize: Style.font.caption; font.weight: Font.DemiBold
              }
              Text { font.capitalization: Font.AllLowercase;
                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: tile.index < 9 ? String(tile.index + 1) : ""
                color: root.foreground; opacity: 0.32
                font.family: "Inter"; font.pixelSize: Style.font.caption; font.weight: Font.DemiBold
              }
            }

            // body: image
            Image {
              visible: tile.previewImage !== ""
              x: root.gapM; y: hdr.y + hdr.height + root.gapS
              width: parent.width - 2 * root.gapM
              height: parent.height - y - foot.height - root.gapM
              source: tile.previewImage
              sourceSize.width: root.tileW * 2
              fillMode: Image.PreserveAspectFit
              asynchronous: true; smooth: true; mipmap: true
            }

            // body: text
            Text {
              visible: tile.previewImage === ""
              x: root.gapM + root.gapS; y: hdr.y + hdr.height + root.gapS
              width: parent.width - 2 * (root.gapM + root.gapS)
              height: parent.height - y - foot.height - root.gapM
              textFormat: Text.PlainText
              text: (tile.fullText || tile.previewText).substring(0, 700)
              color: root.foreground
              opacity: tile.sel ? 0.95 : 0.78
              font.family: tile.kind === "Code" ? Style.font.menuFamily : "Inter"
              readonly property int len: (tile.fullText || tile.previewText).length
              font.pixelSize: tile.kind === "Code" ? Style.font.bodySmall : (len <= 40 ? Style.font.heading : (len <= 140 ? Style.font.subtitle : Style.font.bodySmall))
              font.weight: len <= 40 ? Font.Medium : Font.Normal
              lineHeight: 1.12
              wrapMode: Text.WrapAnywhere
              elide: Text.ElideRight
              maximumLineCount: 9
            }

            // color swatch
            Rectangle {
              visible: tile.kind === "Color"
              anchors.right: parent.right; anchors.bottom: foot.top
              anchors.margins: root.gapM + root.gapS
              width: Style.space(28); height: width; radius: Style.space(6)
              color: { var t = tile.fullText.trim(); return /^[0-9a-fA-F]{6}$/.test(t) ? "#" + t : t }
            }

            // footer
            Text { font.capitalization: Font.AllLowercase;
              id: foot
              x: root.gapM + root.gapS
              anchors.bottom: parent.bottom; anchors.bottomMargin: root.gapM
              width: parent.width - 2 * (root.gapM + root.gapS)
              textFormat: Text.PlainText
              text: tile.entryType === "image" ? "" : root.sizeOf(tile.entryType, tile.fullText)
              color: root.foreground; opacity: 0.34
              font.family: "Inter"; font.pixelSize: Style.font.caption
              elide: Text.ElideRight
            }
          }

          MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPositionChanged: function(mouse) { root.selectFromPointer(tile.index, tile, mouse) }
            onClicked: { root.cursorActive = true; root.selectedIndex = tile.index; root.activateIndex(tile.index) }
          }
        }
      }

      // empty state
      Text { font.capitalization: Font.AllLowercase;
        anchors.centerIn: resultList
        visible: displayModel.count === 0
        textFormat: Text.PlainText
        text: root.history.length === 0 ? "Nothing copied yet" : "No matches for “" + root.filterText + "”"
        color: root.foreground; opacity: 0.5
        font.family: "Inter"; font.pixelSize: Style.font.body
      }
    }
  }
}
