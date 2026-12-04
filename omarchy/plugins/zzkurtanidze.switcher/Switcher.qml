// Simple Alt+Tab. Hyprland (bindings.lua) sends zzswitch:next / previous on
// Alt+Tab and zzswitch:release when Alt is let go, so this never needs the
// keyboard. A quick Alt+Tab tap jumps straight to the previous window.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons

Item {
  id: root
  property var shell: null
  property var manifest: null

  property bool opened: false
  property bool holding: false
  property bool loading: false
  property bool releasedEarly: false
  property int pendingSteps: 0
  property var windows: []
  property int index: 0

  readonly property color fg: Commons.Color.menu.text
  readonly property color accent: Commons.Color.accent
  readonly property color glass: Qt.rgba(Commons.Color.menu.background.r, Commons.Color.menu.background.g, Commons.Color.menu.background.b, 0.82)
  readonly property int tile: Style.space(64)
  readonly property int iconSize: Style.space(42)
  readonly property int gap: Style.space(6)
  readonly property int maxVisible: 10
  readonly property var current: windows.length ? windows[Math.min(index, windows.length - 1)] : null

  // Overlay plugin contract
  function open(payloadJson) { step(1) }
  function close() { root.opened = false; root.holding = false }
  function toggle() { step(1) }

  function step(dir) {
    if (!root.holding) {
      root.holding = true
      root.releasedEarly = false
      root.pendingSteps = dir
      root.loading = true
      clients.running = true
      return
    }
    if (root.loading) { root.pendingSteps += dir; return }
    move(dir)
  }

  function move(dir) {
    if (!root.windows.length) return
    root.index = ((root.index + dir) % root.windows.length + root.windows.length) % root.windows.length
  }

  function release() {
    if (!root.holding) return
    if (root.loading) { root.releasedEarly = true; return }
    commit()
  }

  function commit() {
    var w = root.current
    root.holding = false
    root.opened = false
    if (!w || root.index === 0) return
    if (!/^0x[0-9a-fA-F]+$/.test(String(w.address))) return
    Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.focus({ window = \"address:" + w.address + "\" })"])
  }

  function cancel() { root.holding = false; root.opened = false }

  function loaded(raw) {
    var list = []
    try { list = JSON.parse(raw) } catch (e) { list = [] }
    var out = []
    for (var i = 0; i < list.length; i++) {
      var c = list[i]
      if (!c || !c.mapped || c.hidden || !c.workspace || c.workspace.id < 0) continue
      var cls = String(c.class || c.initialClass || "")
      if (!cls) continue
      out.push({
        address: String(c.address),
        cls: cls,
        title: String(c.title || cls).substring(0, 200),
        workspace: String(c.workspace.name || c.workspace.id),
        order: Number(c.focusHistoryID),
        icon: iconFor(cls)
      })
    }
    out.sort(function(a, b) { return a.order - b.order })
    root.windows = out
    root.index = 0
    root.loading = false
    if (!root.holding) return
    if (out.length < 2) { root.holding = false; return }
    move(root.pendingSteps)
    if (root.releasedEarly) { commit(); return }
    root.opened = true
  }

  function iconFor(cls) {
    var entry = DesktopEntries.heuristicLookup(cls)
    var name = entry && entry.icon ? entry.icon : cls.toLowerCase()
    return Quickshell.iconPath(name, true) || ""
  }

  function appName(w) {
    if (!w) return ""
    var entry = DesktopEntries.heuristicLookup(w.cls)
    return entry && entry.name ? entry.name : w.cls
  }

  Process {
    id: clients
    command: ["hyprctl", "clients", "-j"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.loaded(String(text || "[]")) }
  }

  GlobalShortcut { appid: "zzswitch"; name: "next"; description: "Switcher: next window"; onPressed: root.step(1) }
  GlobalShortcut { appid: "zzswitch"; name: "previous"; description: "Switcher: previous window"; onPressed: root.step(-1) }
  GlobalShortcut { appid: "zzswitch"; name: "release"; description: "Switcher: Alt released"; onPressed: root.release() }

  // Safety net: never stay open if a release got lost.
  Timer { interval: 15000; running: root.opened; onTriggered: root.cancel() }

  PanelWindow {
    id: panel
    visible: root.opened
    screen: {
      var mon = Hyprland.focusedMonitor
      for (var i = 0; i < Quickshell.screens.length; i++)
        if (mon && Quickshell.screens[i].name === mon.name) return Quickshell.screens[i]
      return Quickshell.screens[0]
    }
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    WlrLayershell.namespace: "zzkurtanidze-switcher"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore

    MouseArea { anchors.fill: parent; onClicked: root.cancel() }

    Rectangle {
      id: card
      anchors.centerIn: parent
      width: Math.max(strip.width + Style.space(16) * 2, Style.space(340))
      height: strip.height + label.height + Style.space(16) * 2 + Style.space(10)
      radius: Style.space(18)
      color: root.glass
      border.width: 1
      border.color: Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.10)
      opacity: root.opened ? 1 : 0
      scale: root.opened ? 1 : 0.97
      Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
      Behavior on scale { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }

      ListView {
        id: strip
        x: Math.round((card.width - width) / 2)
        y: Style.space(16)
        orientation: ListView.Horizontal
        spacing: root.gap
        interactive: false
        width: Math.min(root.windows.length, root.maxVisible) * (root.tile + root.gap) - root.gap
        height: root.tile
        model: root.windows
        currentIndex: root.index
        highlightMoveDuration: 0
        preferredHighlightBegin: width / 2 - root.tile / 2
        preferredHighlightEnd: width / 2 + root.tile / 2
        highlightRangeMode: root.windows.length > root.maxVisible ? ListView.ApplyRange : ListView.NoHighlightRange

        delegate: Rectangle {
          id: t
          required property var modelData
          required property int index
          readonly property bool sel: index === root.index
          width: root.tile
          height: root.tile
          radius: Style.space(14)
          color: sel ? Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.14) : "transparent"
          border.width: sel ? 1.5 : 0
          border.color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.55)

          Image {
            anchors.centerIn: parent
            width: root.iconSize; height: root.iconSize
            sourceSize.width: root.iconSize * 2; sourceSize.height: root.iconSize * 2
            source: t.modelData.icon
            visible: t.modelData.icon !== "" && status !== Image.Error
            smooth: true
            asynchronous: true
          }
          Text { font.capitalization: Font.AllLowercase;
            anchors.centerIn: parent
            visible: t.modelData.icon === ""
            textFormat: Text.PlainText
            text: t.modelData.cls.charAt(0).toUpperCase()
            color: root.fg
            font.family: "Inter"
            font.pixelSize: Style.space(26)
            font.weight: Font.DemiBold
          }
          // workspace number, small, bottom-right
          Text { font.capitalization: Font.AllLowercase;
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: Style.space(5)
            textFormat: Text.PlainText
            text: t.modelData.workspace
            color: root.fg
            opacity: t.sel ? 0.7 : 0.35
            font.family: "Inter"
            font.pixelSize: Style.font.caption
            font.weight: Font.DemiBold
          }
          MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            onEntered: root.index = t.index
            onClicked: { root.index = t.index; root.commit() }
          }
        }
      }

      Column {
        id: label
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: strip.bottom
        anchors.topMargin: Style.space(10)
        width: card.width - Style.space(32)
        spacing: Style.space(2)
        Text { font.capitalization: Font.AllLowercase;
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          textFormat: Text.PlainText
          text: root.appName(root.current)
          color: root.fg
          font.family: "Inter"
          font.pixelSize: Style.font.subtitle
          font.weight: Font.DemiBold
          elide: Text.ElideRight
        }
        Text { font.capitalization: Font.AllLowercase;
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          textFormat: Text.PlainText
          text: root.current ? root.current.title : ""
          color: root.fg
          opacity: 0.45
          font.family: "Inter"
          font.pixelSize: Style.font.bodySmall
          elide: Text.ElideMiddle
        }
      }
    }
  }
}
