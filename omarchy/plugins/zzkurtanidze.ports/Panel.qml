// The dropdown: every port your apps listen on, what runs it and where.
//   click / Enter   open http://localhost:<port> in the browser
//   c               copy the URL
//   x / Delete      stop it (kills the process, or `docker stop` for containers)
//   j k / arrows    move, Esc closes
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Panel {
  id: root
  moduleName: "zzkurtanidze.ports"
  ipcTarget: "zzkurtanidze.ports"
  manageIpc: false

  property var anchorItem: null
  property var hostWidget: null
  readonly property var barIdentity: hostWidget || root

  property var ports: []
  property int cursor: 0
  property string flash: ""

  readonly property string helper: Quickshell.env("HOME") + "/.config/omarchy/plugins/zzkurtanidze.ports/ports.py"
  readonly property int refreshSec: Math.max(2, parseInt(setting("refreshIntervalSec", 5), 10) || 5)
  readonly property color fg: root.bar ? root.bar.foreground : Commons.Color.foreground
  readonly property color accent: Commons.Color.accent
  readonly property color dim: Qt.rgba(fg.r, fg.g, fg.b, 0.5)
  readonly property string family: root.bar ? root.bar.fontFamily : Style.font.family

  function openFromHotkey() { root.controller.show(); root.refresh() }
  function open() { root.controller.show(); root.refresh() }
  function close() { root.controller.hide() }
  function toggle() { if (root.opened) root.close(); else root.open() }
  function switchPanel(direction) {
    if (root.bar && typeof root.bar.switchPanelFrom === "function")
      return root.bar.switchPanelFrom(root.barIdentity, direction)
    return false
  }

  function refresh() {
    if (scan.running) return
    scan.running = true
  }

  function clean(list) {
    var out = []
    if (!Array.isArray(list)) return out
    for (var i = 0; i < list.length && i < 40; i++) {
      var p = list[i] || {}
      var port = parseInt(p.port, 10)
      if (!(port > 0 && port < 65536)) continue
      out.push({
        port: port,
        pid: parseInt(p.pid, 10) || 0,
        kind: String(p.kind || "").substring(0, 24),
        project: String(p.project || "").substring(0, 48),
        path: String(p.path || "").substring(0, 120),
        command: String(p.command || "").substring(0, 160),
        isPublic: p.public === true,
        docker: p.docker === true
      })
    }
    return out
  }

  function url(p) { return "http://localhost:" + p.port }
  function current() { return root.ports.length ? root.ports[Math.min(root.cursor, root.ports.length - 1)] : null }

  function openPort(p) {
    if (!p) return
    Qt.openUrlExternally(url(p))
    root.close()
  }

  function copyPort(p) {
    if (!p) return
    Quickshell.execDetached(["wl-copy", url(p)])
    root.say("Copied " + url(p))
  }

  function stopPort(p) {
    if (!p) return
    if (p.docker) Quickshell.execDetached(["docker", "stop", p.project])
    else if (p.pid > 0) Quickshell.execDetached(["kill", String(p.pid)])
    else return
    root.say("Stopped :" + p.port)
    settle.restart()
  }

  function say(text) { root.flash = text; flashTimer.restart() }

  Process {
    id: scan
    command: ["python3", "-I", root.helper]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var parsed = []
        try { parsed = JSON.parse(String(text || "[]")) } catch (e) { return }
        root.ports = root.clean(parsed)
        if (root.cursor >= root.ports.length) root.cursor = Math.max(0, root.ports.length - 1)
      }
    }
  }

  Timer { interval: root.refreshSec * 1000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.refresh() }
  Timer { id: settle; interval: 700; onTriggered: root.refresh() }
  Timer { id: flashTimer; interval: 1800; onTriggered: root.flash = "" }

  ShellIpc {
    target: root.ipcTarget
    function open(): void { root.openFromHotkey() }
    function close(): void { root.close() }
    function toggle(): void { root.toggle() }
    function refresh(): void { root.refresh() }
  }

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.barIdentity
    bar: root.bar
    open: root.opened
    centerOnBar: false
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(460))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    content: PanelKeyCatcher {
      anchors.fill: parent
      implicitHeight: body.implicitHeight
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onMoveRequested: function(dx, dy) {
        if (dy !== 0 && root.ports.length)
          root.cursor = (root.cursor + dy + root.ports.length) % root.ports.length
      }
      onActivateRequested: root.openPort(root.current())
      onDeleteRequested: root.stopPort(root.current())
      onTextKey: function(t) {
        if (t === "c") root.copyPort(root.current())
        else if (t === "r") root.refresh()
      }

      Column {
        id: body
        width: parent.width
        spacing: Style.space(10)

        // Header: title + live count
        Item {
          width: parent.width
          height: title.implicitHeight

          Text { font.capitalization: Font.AllLowercase;
            id: title
            textFormat: Text.PlainText
            text: "󰒍  Open ports"
            color: root.fg
            font.family: root.family
            font.pixelSize: Style.font.title
            font.bold: true
          }

          Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(6)
            Rectangle {
              width: Style.space(7); height: width; radius: width / 2
              anchors.verticalCenter: parent.verticalCenter
              color: root.ports.length ? root.accent : root.dim
              SequentialAnimation on opacity {
                running: root.opened && root.ports.length > 0
                loops: Animation.Infinite
                NumberAnimation { to: 0.35; duration: Style.duration(900); easing.type: Easing.InOutSine }
                NumberAnimation { to: 1; duration: Style.duration(900); easing.type: Easing.InOutSine }
              }
            }
            Text { font.capitalization: Font.AllLowercase;
              textFormat: Text.PlainText
              text: root.flash !== "" ? root.flash : (root.ports.length + " live")
              color: root.dim
              font.family: root.family
              font.pixelSize: Style.font.caption
              font.bold: true
            }
          }
        }

        PanelSeparator { width: parent.width }

        Text { font.capitalization: Font.AllLowercase;
          visible: root.ports.length === 0
          width: parent.width
          textFormat: Text.PlainText
          horizontalAlignment: Text.AlignHCenter
          topPadding: Style.space(10); bottomPadding: Style.space(10)
          text: "Nothing listening right now"
          color: root.dim
          font.family: root.family
          font.pixelSize: Style.font.body
        }

        Column {
          width: parent.width
          spacing: Style.space(4)

          Repeater {
            model: root.ports

            delegate: Rectangle {
              id: row
              required property var modelData
              required property int index
              readonly property bool hot: index === root.cursor
              width: parent ? parent.width : 0
              height: rowContent.implicitHeight + Style.space(14)
              radius: Style.cornerRadius
              color: hot ? Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.07) : "transparent"
              Behavior on color { ColorAnimation { duration: Style.duration(90) } }

              MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onContainsMouseChanged: if (containsMouse) root.cursor = row.index
                onClicked: root.openPort(row.modelData)
              }

              // accent bar on the selected row
              Rectangle {
                visible: row.hot
                width: Style.space(3); radius: width / 2
                height: parent.height - Style.space(16)
                anchors.left: parent.left
                anchors.leftMargin: Style.space(3)
                anchors.verticalCenter: parent.verticalCenter
                color: root.accent
              }

              Item {
                id: rowContent
                anchors.fill: parent
                anchors.leftMargin: Style.space(14)
                anchors.rightMargin: Style.space(8)
                implicitHeight: Math.max(portText.implicitHeight, info.implicitHeight)

                Text { font.capitalization: Font.AllLowercase;
                  id: portText
                  textFormat: Text.PlainText
                  width: Style.space(78)
                  anchors.verticalCenter: parent.verticalCenter
                  text: String(row.modelData.port)
                  color: row.hot ? root.accent : root.fg
                  font.family: root.family
                  font.pixelSize: Style.font.display
                  font.bold: true
                  font.features: { "tnum": 1 }
                }

                Column {
                  id: info
                  anchors.left: portText.right
                  anchors.right: actions.left
                  anchors.rightMargin: Style.space(8)
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: Style.space(3)

                  Row {
                    spacing: Style.space(8)
                    width: parent.width

                    Text { font.capitalization: Font.AllLowercase;
                      textFormat: Text.PlainText
                      text: row.modelData.project
                      color: root.fg
                      font.family: root.family
                      font.pixelSize: Style.font.body
                      font.bold: true
                      elide: Text.ElideRight
                      width: Math.min(implicitWidth, parent.width - kindPill.width - scope.width - Style.space(16))
                    }

                    Rectangle {
                      id: kindPill
                      anchors.verticalCenter: parent.verticalCenter
                      width: kindText.implicitWidth + Style.space(12)
                      height: kindText.implicitHeight + Style.space(3)
                      radius: height / 2
                      color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.14)
                      Text { font.capitalization: Font.AllLowercase;
                        id: kindText
                        anchors.centerIn: parent
                        textFormat: Text.PlainText
                        text: (row.modelData.docker ? "󰡨 " : "") + row.modelData.kind
                        color: root.accent
                        font.family: root.family
                        font.pixelSize: Style.font.caption
                        font.bold: true
                      }
                    }

                    Text { font.capitalization: Font.AllLowercase;
                      id: scope
                      anchors.verticalCenter: parent.verticalCenter
                      textFormat: Text.PlainText
                      text: row.modelData.isPublic ? "󰖟 network" : "󰌾 local"
                      color: row.modelData.isPublic ? Commons.Color.urgent : root.dim
                      font.family: root.family
                      font.pixelSize: Style.font.caption
                    }
                  }

                  Text { font.capitalization: Font.AllLowercase;
                    width: parent.width
                    textFormat: Text.PlainText
                    text: row.hot ? row.modelData.command : row.modelData.path
                    color: root.dim
                    font.family: root.family
                    font.pixelSize: Style.font.caption
                    elide: Text.ElideMiddle
                  }
                }

                Row {
                  id: actions
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: Style.space(2)
                  opacity: row.hot ? 1 : 0.35

                  PanelActionButton {
                    iconText: "󰏌"
                    tooltipText: "Open in browser (Enter)"
                    foreground: root.fg
                    hoverColor: root.accent
                    onClicked: root.openPort(row.modelData)
                  }
                  PanelActionButton {
                    iconText: "󰆏"
                    tooltipText: "Copy URL (c)"
                    foreground: root.fg
                    hoverColor: root.accent
                    onClicked: root.copyPort(row.modelData)
                  }
                  PanelActionButton {
                    iconText: "󰅖"
                    tooltipText: row.modelData.docker ? "docker stop (x)" : "Stop process (x)"
                    foreground: root.fg
                    hoverColor: Commons.Color.urgent
                    onClicked: root.stopPort(row.modelData)
                  }
                }
              }
            }
          }
        }

        Text { font.capitalization: Font.AllLowercase;
          width: parent.width
          textFormat: Text.PlainText
          horizontalAlignment: Text.AlignHCenter
          text: "enter open · c copy · x stop · r refresh"
          color: Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.3)
          font.family: root.family
          font.pixelSize: Style.font.caption
        }
      }
    }
  }
}
