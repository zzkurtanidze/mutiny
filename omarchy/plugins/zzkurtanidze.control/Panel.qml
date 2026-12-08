// One section in the bar and one panel: a list, and behind each row a page with everything
// Omarchy's own panel has. The pages are made from those panels by make-pages.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "pages/network"
import "pages/bluetooth"
import "pages/audio"
import "pages/power"

Panel {
  id: root
  moduleName: "zzkurtanidze.control"
  ipcTarget: "zzkurtanidze.control"
  manageIpc: false

  readonly property string script: Qt.resolvedUrl("control.py").toString().replace("file://", "")
  property var now: ({})
  // Changes not sent yet, newest value per thing.
  property var waiting: ({})
  property double touched: 0

  // --- pages ---------------------------------------------------------------

  property string page: ""  // empty: the list
  property real pageHeight: 0
  readonly property var pages: ({ wifi: wifiPage, bluetooth: bluetoothPage, sound: soundPage, battery: batteryPage })
  readonly property var pageOrder: ["wifi", "bluetooth", "sound", "battery"]
  readonly property Item pageHolder: holder
  readonly property real pageRoom: panel.availableCardHeight > 0 ? panel.availableCardHeight - panel.verticalContentInset - Style.space(6) : 800

  function showPage(name) {
    if (!pages[name]) return
    var last = page
    page = name
    if (last && last !== name) pages[last].close()
    pages[name].controller.show()
    if (!opened) controller.show()
  }
  // A page that closes itself, as on escape, goes back to the list.
  function pageClosed(name) {
    if (page !== name) return
    page = ""
    list.current = Math.max(0, list.rows.findIndex(function(r) { return r.id === name }))
    if (opened) { reader.running = true; list.forceActiveFocus() }
  }
  function nextPage(d) {
    showPage(pageOrder[(pageOrder.indexOf(page) + d + pageOrder.length) % pageOrder.length])
    return true
  }
  function siblingPages(name) {
    return bar && typeof bar.moduleWidgets === "function" ? bar.moduleWidgets(moduleName).map(function(w) { return w.pages ? w.pages[name] : null }) : []
  }
  function open() { page = ""; list.current = 0; controller.show() }
  function close() { controller.hide() }

  // What the bar hands out when something asks for one of Omarchy's panels by its id.
  readonly property var routes: ({ "omarchy.network": wifiRoute, "omarchy.bluetooth": bluetoothRoute, "omarchy.audio": soundRoute, "omarchy.power": batteryRoute })
  component Route: QtObject {
    required property string name
    readonly property bool opened: root.opened && root.page === name
    function open() { root.showPage(name) }
    function close() { root.close() }
  }
  Route { id: wifiRoute; name: "wifi" }
  Route { id: bluetoothRoute; name: "bluetooth" }
  Route { id: soundRoute; name: "sound" }
  Route { id: batteryRoute; name: "battery" }

  // --- changes -------------------------------------------------------------

  function change(name, value) {
    var next = Object.assign({}, now), one = Object.assign({}, now[name])
    if (value === "on" || value === "off") one.on = value === "on"
    else if (name === "battery") one.profile = value
    else { one.value = Number(value); one.on = true }
    if (name === "wifi" || name === "bluetooth" || name === "fling") one.text = value === "on" ? "" : "off"
    next[name] = one
    now = next
    waiting[name] = value
    touched = Date.now()
    send()
  }
  function send() {
    if (setter.running) return
    for (var name in waiting) {
      var value = waiting[name]
      delete waiting[name]
      setter.command = ["python3", "-I", script, "set", name, value]
      setter.running = true
      return
    }
  }
  function enter(name) {
    if (pages[name]) return showPage(name)
    root.close()
    if (name === "fling") Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/fling"])
    else if (name === "brightness") Quickshell.execDetached(["omarchy-shell", "shell", "summon", "zzkurtanidze.displays", "{}"])
  }

  // Read once at the start, so the list has its rows before it is first opened.
  Component.onCompleted: reader.running = true
  onOpenedChanged: {
    if (opened) { reader.running = true; return }
    var last = page
    page = ""
    if (last) pages[last].close()
  }

  ShellIpc {
    target: "zzkurtanidze.control"
    function open(): void { root.open() }
    function close(): void { root.close() }
    function toggle(): void { root.toggle() }
  }
  Process { id: setter; onExited: root.send() }
  Process {
    id: reader
    command: ["python3", "-I", root.script]
    stdout: StdioCollector {
      waitForEnd: true
      // Right after a change the system may still report the old value.
      onStreamFinished: if (Date.now() - root.touched > 1500) try { root.now = JSON.parse(text) } catch (e) {}
    }
  }
  Timer { interval: 2000; repeat: true; running: root.opened && root.page === ""; onTriggered: reader.running = true }

  // --- the section in the bar ----------------------------------------------

  implicitWidth: icons.implicitWidth + Style.space(8)
  implicitHeight: bar ? bar.barSize : Style.bar.sizeHorizontal

  Rectangle {
    anchors.verticalCenter: parent.verticalCenter
    width: parent.width
    height: Math.min(parent.height - 2, Style.space(22))
    radius: height / 2
    color: Qt.rgba(root.barForeground.r, root.barForeground.g, root.barForeground.b, root.opened || hover.hovered ? 0.16 : 0.08)
    Behavior on color { ColorAnimation { duration: Style.duration(120) } }
  }
  HoverHandler { id: hover }

  Row {
    id: icons
    anchors.horizontalCenter: parent.horizontalCenter
    height: parent.height

    BluetoothPage { id: bluetoothPage; control: root; pageName: "bluetooth"; bar: root.bar; width: implicitWidth; height: icons.height; onOpenedChanged: if (!opened) root.pageClosed(pageName) }
    NetworkPage { id: wifiPage; control: root; pageName: "wifi"; bar: root.bar; width: implicitWidth; height: icons.height; onOpenedChanged: if (!opened) root.pageClosed(pageName) }
    AudioPage { id: soundPage; control: root; pageName: "sound"; bar: root.bar; width: implicitWidth; height: icons.height; onOpenedChanged: if (!opened) root.pageClosed(pageName) }
    PowerPage { id: batteryPage; control: root; pageName: "battery"; moduleName: root.moduleName; settings: root.settings; bar: root.bar; width: implicitWidth; height: icons.height; onOpenedChanged: if (!opened) root.pageClosed(pageName) }
  }

  // --- the panel -----------------------------------------------------------

  KeyboardPanel {
    id: panel
    anchorItem: icons
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: root.page === "" ? list : null
    padding: Style.space(8)
    contentWidth: panel.fittedContentWidth(Style.space(420))
    contentHeight: panel.fittedContentHeight(root.page === "" ? list.implicitHeight : root.pageHeight + Style.space(6))

    Item {
      anchors.fill: parent

      List {
        id: list
        anchors.left: parent.left
        anchors.right: parent.right
        visible: root.page === ""
        now: root.now
        unit: Style.space(100) / 100
        ink: root.bar ? root.bar.foreground : Commons.Color.foreground
        accent: Commons.Color.accent
        family: root.bar ? root.bar.fontFamily : "sans"
        onChanged: function(name, value) { root.change(name, value) }
        onOpened: function(name) { root.enter(name) }
        onClosed: root.close()
        onTabbed: function(d) { root.switchPanel(d) }
      }

      Item {
        id: holder
        width: parent.width
        height: root.pageHeight
      }

      // Back to the list, in front of the page's title.
      Text {
        visible: root.page !== ""
        x: Style.space(11)
        width: Style.space(20)
        height: Style.space(40)
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        text: "󰅁"
        color: root.bar ? root.bar.foreground : Commons.Color.foreground
        opacity: back.containsMouse ? 1 : 0.5
        font.family: root.bar ? root.bar.fontFamily : "sans"
        font.pixelSize: Style.space(16)
        MouseArea { id: back; anchors.fill: parent; anchors.leftMargin: -Style.space(11); hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (root.page) root.pages[root.page].close() }
      }
    }
  }
}
