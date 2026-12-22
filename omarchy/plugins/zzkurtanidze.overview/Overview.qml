pragma ComponentBehavior: Bound
// Overview: every workspace of this screen as a live picture, in a flat grid.
// Look and jump, nothing else. h j k l or the arrows move, enter goes, 1 to 0 go
// straight to a workspace, esc goes back. Opening it, the screen you are on shrinks
// into its place; going somewhere, that picture grows back into the screen.
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import qs.Commons
import qs.Commons as Commons
import "Layout.js" as Layout

Item {
  id: root
  property var shell: null
  property var manifest: null
  readonly property string pluginId: (manifest && manifest.id) || "zzkurtanidze.overview"

  // opened is what the shell asks about, and when the keys are ours. mapped is the
  // window being on screen, which lasts a little longer: until the way out is drawn.
  property bool opened: false
  property bool mapped: false
  property bool started: false   // the pictures have arrived and may be seen
  property bool animate: false   // changes glide instead of jumping
  property bool shown: false     // in the grid. false: the one in `target` fills the screen
  property bool opening: false
  property bool leaving: false
  property bool fading: false
  property int index: 0          // picked
  property int target: 0         // fills the screen while not shown
  property int home: -1          // the workspace we were on when this took the keyboard
  property int wanted: -1        // the workspace we are leaving for
  property string errand: ""     // what to ask of Hyprland once the keyboard is let go
  property bool errandDue: false
  property var spaces: []        // this monitor's workspaces, by number
  property var monitor: null
  property string screenName: ""
  property string wallpaper: ""
  property int rounding: 14
  // The pointer picks only once it has really moved, so opening this with the keys
  // doesn't pick whatever happens to lie under it.
  property bool pointerLive: false
  property real pointerX: -1
  property real pointerY: -1

  readonly property color ink: Commons.Color.foreground
  readonly property color accent: Commons.Color.accent
  readonly property color dark: Qt.darker(Commons.Color.background, 1.4)
  // The theme's own dark over the wallpaper, so the desk is sage rather than a black hole.
  readonly property color dim: Qt.alpha(Commons.Color.background, 0.6)
  readonly property int inMs: Style.duration(220)
  readonly property int outMs: Style.duration(170)
  readonly property int fadeMs: Style.duration(90)
  readonly property int moveMs: shown ? inMs : outMs
  // While the pictures are being fetched everything is already drawn, at one part in
  // 255, which no eye sees. Whatever is slow the first time (textures, shaders, glyphs)
  // happens then, and not in the first frames of the glide.
  readonly property real ghost: mapped && !started ? 0.004 : 0

  // Bar and such, as [left, top, right, bottom]. Windows live in what is left.
  readonly property var reserved: monitor && monitor.lastIpcObject && monitor.lastIpcObject.reserved
    ? monitor.lastIpcObject.reserved : [0, 0, 0, 0]
  readonly property var usable: ({
    x: reserved[0], y: reserved[1],
    w: Math.max(1, panel.width - reserved[0] - reserved[2]),
    h: Math.max(1, panel.height - reserved[1] - reserved[3])
  })
  readonly property real originX: monitor ? monitor.x : 0
  readonly property real originY: monitor ? monitor.y : 0
  readonly property int activeId: monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1
  readonly property var slots: Layout.slots(spaces.length, {
    x: usable.x + Style.space(48), y: usable.y + Style.space(22),
    w: usable.w - Style.space(96), h: usable.h - Style.space(92)
  }, usable.w, usable.h, Style.space(30), Style.space(34), 0.44)

  // Which ten workspaces are this monitor's own, from the file Hyprland keeps that in.
  // Until it is written, the workspace the monitor shows is one of its own.
  property var blocks: ({})
  readonly property int block: {
    var own = blocks[screenName]
    if (own !== undefined) return own
    return activeId > 0 ? Math.floor((activeId - 1) / 10) : 0
  }

  function readBlocks(text) {
    var next = {}, lines = String(text || "").split("\n")
    for (var i = 0; i < lines.length; i++) {
      var fields = lines[i].split("\t")
      if (fields.length >= 3 && fields[1] !== "") next[fields[1]] = parseInt(fields[0], 10)
    }
    root.blocks = next
  }

  FileView {
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/omarchy/monitor-workspaces"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.readBlocks(text())
    onLoadFailed: root.readBlocks("")
  }

  // --- what the shell calls ----------------------------------------------------

  function open(payloadJson) {
    if (root.opened) return
    leaveTimer.stop()
    fadeTimer.stop()
    followSoon.stop()
    root.runErrand()
    root.wanted = -1
    Hyprland.refreshMonitors()
    Hyprland.refreshWorkspaces()
    Hyprland.refreshToplevels()
    wallpaperProbe.running = true
    roundingProbe.running = true
    root.monitor = Hyprland.focusedMonitor
    root.screenName = root.monitor ? root.monitor.name : ""
    root.animate = false
    root.started = false
    root.shown = false
    root.leaving = false
    root.fading = false
    root.spaces = root.listSpaces()
    root.target = root.currentIndex()
    root.index = root.target
    root.pointerLive = false
    root.pointerX = -1
    root.opening = true
    root.opened = true
    root.mapped = true
    startGate.restart()
    Qt.callLater(function() { keys.forceActiveFocus(); root.maybeBegin() })
  }

  function close() { root.leave(root.currentIndex()) }

  function toggle() {
    if (root.opened) root.close()
    else root.open("{}")
  }

  // --- workspaces --------------------------------------------------------------

  function listSpaces() {
    var out = [], all = Hyprland.workspaces.values
    for (var i = 0; i < all.length; i++) {
      var w = all[i]
      if (!w || w.id <= 0) continue
      if (root.monitor && w.monitor && w.monitor.id !== root.monitor.id) continue
      out.push(w)
    }
    out.sort(function(a, b) { return a.id - b.id })
    return out
  }

  function indexOfId(id) {
    for (var i = 0; i < root.spaces.length; i++) if (root.spaces[i] && root.spaces[i].id === id) return i
    return -1
  }

  function currentIndex() { return Math.max(0, root.indexOfId(root.activeId)) }

  // The workspace under us can change in the very moment this opens, a swipe still
  // finishing for one. Until the pictures show, follow it.
  onActiveIdChanged: {
    if (!root.opened) return
    if (!root.started) { root.target = root.currentIndex(); root.index = root.target }
    else followSoon.restart()
  }

  // Someone went to a workspace directly while this was up (super and a number, a
  // swipe): that is where they want to be, so go along with it.
  function follow() {
    if (!root.opened || !root.started || root.activeId === root.home) return
    if (root.indexOfId(root.activeId) < 0) root.spaces = root.listSpaces()
    var at = root.indexOfId(root.activeId)
    if (at >= 0) root.leave(at)
  }

  // Go to a workspace of this monitor, unless it is the one already shown.
  function goLua(id) {
    var n = Number(id), name = root.screenName.replace(/[^A-Za-z0-9_.:-]/g, "")
    return 'function() local m = hl.get_monitor("' + name + '"); local a = m and m.active_workspace; '
      + 'if not (a and a.id == ' + n + ') then hl.dispatch(hl.dsp.focus({ workspace = ' + n + ' })) end end'
  }

  // Windows came or went while this was open: keep the same workspace picked.
  function relist() {
    if (!root.opened) return
    var picked = root.spaces[root.index] ? root.spaces[root.index].id : -1
    root.spaces = root.listSpaces()
    var at = root.indexOfId(picked)
    root.index = at >= 0 ? at : root.currentIndex()
    if (root.shown) root.target = root.currentIndex()
  }

  function appName(id) {
    if (!id) return ""
    var entry = DesktopEntries.heuristicLookup(id)
    return String(entry && entry.name ? entry.name : id.split(".").pop()).substring(0, 40)
  }

  // --- in and out --------------------------------------------------------------

  // Start once the screen we are on has its pictures, so what shrinks is the real thing.
  function maybeBegin() {
    if (!root.opened || root.started || panel.width < 2) return
    if (root.wallpaper && paper.status === Image.Loading) return
    var tile = tiles.itemAt(root.target)
    if (root.spaces.length && (!tile || !tile.ready())) return
    root.begin()
  }

  function begin() {
    if (!root.opened || root.started) return
    if (panel.width < 2) { startGate.restart(); return }
    startGate.stop()
    root.home = root.activeId
    root.started = true   // the one we are on appears, filling the screen
    root.animate = true
    root.shown = true     // and from there everything glides to the grid
    settle.restart()
  }

  // Out, with picture `i` growing into the screen.
  //
  // Hyprland hands the keyboard to no window while this holds it, and when this lets
  // go it returns to the window it remembers, workspace and all. Asked to switch first,
  // it would switch and then come straight back. So: let go, and only then go. Letting
  // go takes a frame or several, and Hyprland says when it is done: the focused window
  // changes. That is the moment to ask (see runErrand). Asking for the workspace even
  // when it seems to be the one shown costs nothing, and puts right a switch made under
  // us that Hyprland then took back.
  function leave(i) {
    if (!root.opened) return
    i = Number(i)
    root.opened = false
    startGate.stop()
    followSoon.stop()
    settle.stop()
    root.opening = false
    var space = root.spaces[i]
    if (!root.started || !space) { root.finish(); return }
    root.target = i
    root.index = i
    root.leaving = true
    root.wanted = space.id
    root.errand = root.goLua(space.id)
    root.errandDue = true
    goSoon.restart()
    root.shown = false
    // Going somewhere, the picture stays a moment longer, until the windows under it
    // have stopped sliding into place.
    leaveTimer.interval = root.outMs + (space.id !== root.home ? 130 : 20)
    leaveTimer.restart()
  }

  // A workspace by its number. One with nothing on it has no picture to grow, so the
  // grid just fades.
  function jump(number) {
    if (!root.opened) return
    var at = root.indexOfId(root.block * 10 + number)
    if (at >= 0) { root.leave(at); return }
    root.opened = false
    startGate.stop()
    followSoon.stop()
    settle.stop()
    root.opening = false
    root.wanted = -1
    root.errand = "o.workspaces.focus(" + Number(number) + ")"
    root.errandDue = true
    goSoon.restart()
    root.leaving = true
    root.fading = true
    fadeTimer.restart()
  }

  function runErrand() {
    if (!root.errandDue) return
    root.errandDue = false
    goSoon.stop()
    if (root.errand) Hyprland.dispatch(root.errand)
  }

  function finish() {
    root.runErrand()
    // Should the switch have been taken back all the same, ask once more now that
    // nothing of this is left on screen.
    if (root.wanted > 0 && root.activeId !== root.wanted) Hyprland.dispatch(root.goLua(root.wanted))
    root.wanted = -1
    root.errand = ""
    root.mapped = false
    root.animate = false
    root.leaving = false
    root.started = false
    root.shown = false
    root.fading = false
    root.spaces = []
    if (root.shell && typeof root.shell.hide === "function") root.shell.hide(root.pluginId)
  }

  // --- keys and pointer ----------------------------------------------------------

  // By where the key sits rather than what it types, so h j k l work in any layout.
  function key(event) {
    if (!root.opened || (event.modifiers & Qt.MetaModifier)) return
    var k = event.key, code = event.nativeScanCode
    if (k === Qt.Key_Left || code === 43) root.index = Layout.move(root.slots, root.index, -1, 0)
    else if (k === Qt.Key_Right || code === 46) root.index = Layout.move(root.slots, root.index, 1, 0)
    else if (k === Qt.Key_Down || code === 44) root.index = Layout.move(root.slots, root.index, 0, 1)
    else if (k === Qt.Key_Up || code === 45) root.index = Layout.move(root.slots, root.index, 0, -1)
    else if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space) root.leave(root.index)
    else if (k === Qt.Key_Escape || code === 24) root.close()
    else if (code >= 10 && code <= 19) root.jump(code - 9)
    else return
    event.accepted = true
  }

  function pointerAt(i, x, y) {
    if (!root.opened || !root.shown || root.opening) return
    if (root.pointerX < 0) { root.pointerX = x; root.pointerY = y; return }
    if (!root.pointerLive && Math.abs(x - root.pointerX) + Math.abs(y - root.pointerY) < 8) return
    root.pointerLive = true
    root.index = i
  }

  // --- helpers that run beside the window ----------------------------------------------

  // The pictures take about a tenth of a second. This is for a window that never sends one.
  Timer { id: startGate; interval: 240; onTriggered: root.begin() }
  Timer { id: settle; interval: root.inMs + 220; onTriggered: root.opening = false }
  // Only if Hyprland never says the keyboard was let go.
  Timer { id: goSoon; interval: 150; onTriggered: root.runErrand() }
  Timer { id: followSoon; interval: 40; onTriggered: root.follow() }
  Timer { id: leaveTimer; onTriggered: { root.fading = true; fadeTimer.restart() } }
  Timer { id: fadeTimer; interval: root.fadeMs + 20; onTriggered: root.finish() }
  Timer { id: relistSoon; interval: 30; onTriggered: root.relist() }
  Timer { id: refreshSoon; interval: 60; onTriggered: Hyprland.refreshToplevels() }

  Connections {
    target: Hyprland.workspaces
    function onValuesChanged() { if (root.opened) relistSoon.restart() }
  }
  // Where windows are is only known after asking, so ask again when one comes, goes or moves.
  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = String(event.name)
      // The keyboard has gone back to a window (or to none): now a switch will hold.
      if (root.errandDue && (name === "activewindow" || name === "activewindowv2")) root.runErrand()
      if (!root.opened) return
      if (name === "openwindow" || name === "closewindow" || name === "movewindowv2"
          || name === "changefloatingmode" || name === "fullscreen") refreshSoon.restart()
    }
  }

  Process {
    id: wallpaperProbe
    command: ["readlink", "-f", Quickshell.env("HOME") + "/.local/state/omarchy/current/background"]
    stdout: StdioCollector {
      onStreamFinished: {
        var path = String(text).trim()
        root.wallpaper = /\.(jpe?g|png|webp)$/i.test(path) ? "file://" + encodeURI(path) : ""
      }
    }
  }
  Process {
    id: roundingProbe
    command: ["hyprctl", "-j", "getoption", "decoration:rounding"]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var value = Number(JSON.parse(String(text)).int)
          if (value >= 0 && value <= 60) root.rounding = value
        } catch (e) {}
      }
    }
  }
  Component.onCompleted: wallpaperProbe.running = true

  // The wallpaper, kept decoded so the pictures have it from their first frame.
  Image {
    id: paper
    visible: false
    source: root.wallpaper
    sourceSize.width: 1920
    asynchronous: true
    onStatusChanged: root.maybeBegin()
  }

  Region { id: noInput }

  component Word: Text {
    textFormat: Text.PlainText
    color: root.ink
    font.family: "Inter"
    font.pixelSize: Style.space(13)
    font.capitalization: Font.AllLowercase
  }

  component Glide: SequentialAnimation {
    id: glide
    property int wait: 0
    PauseAnimation { duration: glide.wait }
    NumberAnimation { duration: root.moveMs; easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
  }

  component Fade: NumberAnimation {
    duration: Math.round(root.moveMs * 0.7)
    easing.type: Easing.OutCubic
  }

  // --- the window -----------------------------------------------------------------

  PanelWindow {
    id: panel
    visible: root.mapped
    screen: {
      for (var i = 0; i < Quickshell.screens.length; i++)
        if (Quickshell.screens[i].name === root.screenName) return Quickshell.screens[i]
      return Quickshell.screens[0]
    }
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    WlrLayershell.namespace: "zzkurtanidze-overview"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.opened ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    // On the way out the pointer goes through this. Handing the keyboard back, Hyprland
    // then finds nothing of ours under the pointer, which is what made it return to the
    // workspace of the window it remembered.
    mask: root.opened ? null : noInput
    onVisibleChanged: if (visible) Qt.callLater(function() { keys.forceActiveFocus() })
    onWidthChanged: root.maybeBegin()

    Item {
      id: stage
      anchors.fill: parent
      opacity: root.fading ? 0 : 1
      // Drawn as one picture while it dissolves. Faded piece by piece, the dark desk
      // would show through the pictures for a moment.
      layer.enabled: root.fading
      Behavior on opacity {
        enabled: root.leaving
        NumberAnimation { duration: root.fadeMs; easing.type: Easing.OutCubic }
      }

      // The bar steps back while this is up.
      Rectangle {
        anchors.fill: parent
        color: root.dim
        opacity: root.shown ? 1 : 0
        Behavior on opacity { enabled: root.animate; Fade {} }
      }

      // The desk the pictures lie on: the wallpaper, out of focus and dark, drawn here
      // once so no blurring is asked of Hyprland while things move. It comes in under
      // the screen that is about to shrink, and not a frame sooner: the first time after
      // the shell starts, the picture takes a frame or two to arrive, and a desk without
      // it would be a dark flash.
      Item {
        x: root.usable.x
        y: root.usable.y
        width: root.usable.w
        height: root.usable.h
        opacity: root.started && (root.shown || root.leaving) ? 1 : root.ghost
        clip: true

        Rectangle { anchors.fill: parent; color: root.dark }
        Image {
          id: deskPaper
          x: -root.usable.x
          y: -root.usable.y
          width: panel.width
          height: panel.height
          source: root.wallpaper
          sourceSize.width: 480
          fillMode: Image.PreserveAspectCrop
          asynchronous: true
          visible: false
        }
        MultiEffect {
          anchors.fill: deskPaper
          source: deskPaper
          autoPaddingEnabled: false
          blurEnabled: deskPaper.status === Image.Ready
          blur: 1
          blurMax: 64
          saturation: -0.15
        }
        Rectangle { anchors.fill: parent; color: root.dim }
      }

      MouseArea { anchors.fill: parent; onClicked: root.close() }

      Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onPressed: function(event) { root.key(event) }
      }

      Repeater {
        id: tiles
        model: ScriptModel { values: root.spaces }

        // One workspace: its name on the desk, and over that its picture.
        delegate: Item {
          id: cell
          required property var modelData
          required property int index
          readonly property var space: modelData
          readonly property var slot: root.slots[index] || root.usable
          readonly property bool isTarget: index === root.target
          readonly property bool picked: root.shown && index === root.index
          readonly property bool full: root.started && !root.shown && isTarget
          readonly property bool away: !root.started || (!root.shown && !isTarget)
          // Picked comes forward a little; on the way in and out the others hang back.
          readonly property real lift: picked ? Style.space(10) / Math.max(1, slot.w) : away ? -0.06 : 0
          readonly property int wait: root.opening && !isTarget ? Math.min(index, 9) * 14 : 0
          readonly property string names: {
            var list = space && space.toplevels ? space.toplevels.values : [], out = []
            for (var i = 0; i < list.length; i++) {
              var name = root.appName(list[i] && list[i].wayland ? String(list[i].wayland.appId || "") : "")
              if (name && out.indexOf(name) === -1) out.push(name)
            }
            return out.join(", ")
          }

          function ready() {
            for (var i = 0; i < wins.count; i++) {
              var win = wins.itemAt(i)
              if (win && win.live && !win.has) return false
            }
            return true
          }

          z: !root.shown && isTarget ? 3 : picked ? 2 : 1
          Component.onCompleted: Qt.callLater(root.maybeBegin)

          // The name lies where the picture comes to rest, so the picture uncovers it
          // on the way in and it never shifts when the picture is picked.
          Row {
            x: Math.round(cell.slot.x + (cell.slot.w - width) / 2)
            y: cell.slot.y + cell.slot.h + Style.space(15)
            spacing: Style.space(8)
            opacity: root.shown ? 1 : root.ghost
            Behavior on x { enabled: root.animate; Glide {} }
            Behavior on y { enabled: root.animate; Glide {} }
            Behavior on opacity { enabled: root.animate; Fade {} }
            Word {
              text: cell.space ? Layout.label(cell.space.id) : ""
              color: cell.space && cell.space.id === root.activeId ? root.accent : root.ink
              font.weight: Font.DemiBold
            }
            Word {
              width: Math.min(implicitWidth, Math.max(0, cell.slot.w - Style.space(30)))
              text: cell.names
              opacity: cell.picked ? 0.8 : 0.55
              elide: Text.ElideRight
            }
          }

          Item {
            id: tile
            readonly property real k: width / root.usable.w
            x: cell.full ? root.usable.x : cell.slot.x - cell.slot.w * cell.lift / 2
            y: cell.full ? root.usable.y : cell.slot.y - cell.slot.h * cell.lift / 2
            width: cell.full ? root.usable.w : cell.slot.w * (1 + cell.lift)
            height: cell.full ? root.usable.h : cell.slot.h * (1 + cell.lift)
            opacity: cell.away ? root.ghost : 1

            Behavior on x { enabled: root.animate; Glide { wait: cell.wait } }
            Behavior on y { enabled: root.animate; Glide { wait: cell.wait } }
            Behavior on width { enabled: root.animate; Glide { wait: cell.wait } }
            Behavior on height { enabled: root.animate; Glide { wait: cell.wait } }
            // The one that fills the screen is simply there: it must not fade over the desktop.
            Behavior on opacity {
              enabled: root.animate && !cell.isTarget
              SequentialAnimation {
                PauseAnimation { duration: cell.wait }
                Fade {}
              }
            }

            RectangularShadow {
              anchors.fill: frame
              radius: frame.radius
              blur: Style.space(34)
              offset: Qt.vector2d(0, Style.space(12))
              color: Qt.rgba(0, 0, 0, 0.5)
              opacity: root.shown ? 1 : root.ghost
              Behavior on opacity { enabled: root.animate; Fade {} }
            }

            ClippingRectangle {
              id: frame
              anchors.fill: parent
              radius: cell.full ? 0 : Style.space(14)
              // Nothing of its own to show: until the wallpaper and the windows are drawn,
              // a picture is clear glass over the real screen.
              color: root.wallpaper !== "" ? "transparent" : root.dark
              Behavior on radius { enabled: root.animate; NumberAnimation { duration: root.moveMs } }

              // The wallpaper, cut the way the screen cuts it.
              Image {
                x: -root.usable.x * tile.k
                y: -root.usable.y * tile.k
                width: panel.width * tile.k
                height: panel.height * tile.k
                source: root.wallpaper
                sourceSize.width: 1920
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                smooth: true
              }

              Repeater {
                id: wins
                // The model itself, not its list of values: that way a window that stays
                // keeps its picture when another comes or goes.
                model: cell.space ? cell.space.toplevels : null

                delegate: ClippingRectangle {
                  id: win
                  required property var modelData
                  readonly property var ipc: modelData ? modelData.lastIpcObject : null
                  readonly property bool placed: !!(ipc && ipc.at && ipc.size)
                  // A window tucked behind another in a group has nothing to show.
                  readonly property bool live: !!(modelData && modelData.wayland) && !(ipc && ipc.hidden)
                  readonly property bool has: view.hasContent
                  visible: live
                  x: (placed ? ipc.at[0] - root.originX - root.usable.x : root.usable.w * 0.1) * tile.k
                  y: (placed ? ipc.at[1] - root.originY - root.usable.y : root.usable.h * 0.1) * tile.k
                  width: Math.max(4, (placed ? ipc.size[0] : root.usable.w * 0.8) * tile.k)
                  height: Math.max(4, (placed ? ipc.size[1] : root.usable.h * 0.8) * tile.k)
                  z: placed && ipc.fullscreen ? 2 : placed && ipc.floating ? 1 : 0
                  radius: placed && ipc.fullscreen ? 0 : root.rounding * tile.k
                  color: "transparent"

                  ScreencopyView {
                    id: view
                    anchors.fill: parent
                    captureSource: root.mapped && win.live ? win.modelData.wayland : null
                    live: true
                    onHasContentChanged: if (hasContent) root.maybeBegin()
                  }
                }
              }
            }

            // Picked: a sage line around it.
            Rectangle {
              anchors.fill: parent
              anchors.margins: -Style.space(6)
              radius: Style.space(20)
              color: "transparent"
              border.width: 2
              border.color: root.accent
              opacity: cell.picked ? 1 : 0
              Behavior on opacity { NumberAnimation { duration: Style.duration(110) } }
            }

            MouseArea {
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onPositionChanged: function(mouse) {
                var at = mapToItem(stage, mouse.x, mouse.y)
                root.pointerAt(cell.index, at.x, at.y)
              }
              onClicked: root.leave(cell.index)
            }
          }
        }
      }

      // The keys, quietly, along the bottom.
      Row {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.reserved[3] + Style.space(22)
        spacing: Style.space(24)
        opacity: root.shown ? 1 : root.ghost
        Behavior on opacity { enabled: root.animate; Fade {} }

        Repeater {
          model: [["h j k l", "move"], ["enter", "go"], ["1 to 0", "straight there"], ["esc", "back"]]
          delegate: Row {
            id: hint
            required property var modelData
            spacing: Style.space(7)
            Rectangle {
              width: cap.implicitWidth + Style.space(14)
              height: cap.implicitHeight + Style.space(4)
              radius: Style.space(5)
              color: Qt.alpha(root.ink, 0.09)
              Word { id: cap; anchors.centerIn: parent; text: hint.modelData[0]; font.pixelSize: Style.space(12) }
            }
            Word { anchors.verticalCenter: parent.verticalCenter; text: hint.modelData[1]; font.pixelSize: Style.space(12); opacity: 0.55 }
          }
        }
      }
    }
  }
}
