// Bar pill: "󰒍 2" (how many ports; the list is in the dropdown) — hidden while nothing is listening.
// Click opens the list, middle-click refreshes.
import QtQuick
import qs.Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "zzkurtanidze.ports"

  function injectPanel() {
    var target = panelLoader.item
    if (!target) return
    target.bar = root.bar
    target.settings = root.settings
    target.anchorItem = button
    target.hostWidget = root
  }

  readonly property bool opened: panelLoader.item ? panelLoader.item.opened === true : false
  readonly property bool popoutSwitchClosing: panelLoader.item ? panelLoader.item.popoutSwitchClosing === true : false
  function open() { if (panelLoader.item) panelLoader.item.openFromHotkey() }
  function close() { if (panelLoader.item) panelLoader.item.close() }
  function closeForPopoutSwitch() { if (panelLoader.item) panelLoader.item.closeForPopoutSwitch() }

  readonly property var ports: panelLoader.item ? panelLoader.item.ports : []
  readonly property int maxShown: Math.max(0, parseInt(setting("maxShown", 0), 10) || 0)

  function pillText() {
    var list = root.ports
    if (!list || list.length === 0) return ""
    var shown = []
    for (var i = 0; i < list.length && i < root.maxShown; i++) shown.push(String(list[i].port))
    var rest = list.length - shown.length
    var text = "󰒍"
    if (shown.length) text += "  " + shown.join(" · ")
    if (rest > 0) text += (shown.length ? "  +" : "  ") + rest
    return text
  }

  visible: ports.length > 0 || opened
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  onBarChanged: injectPanel()
  onSettingsChanged: injectPanel()

  Loader {
    id: panelLoader
    active: true
    source: Qt.resolvedUrl("Panel.qml")
    visible: false
    onLoaded: { root.injectPanel(); Qt.callLater(root.injectPanel) }
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.pillText()
    labelVisible: true
    tooltipText: ""
    onPressed: function(b) {
      if (!panelLoader.item) return
      if (b === Qt.MiddleButton) panelLoader.item.refresh()
      else panelLoader.item.toggle()
    }
  }
}
