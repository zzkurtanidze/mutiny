// Super + P display picker, like Windows / macOS / GNOME:
// hold Super and tap P to move along the options, let go of Super to switch.
// Arrow keys or P move too, Enter or a click picks, Esc cancels.
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Item {
  id: root

  property var shell: null
  property var manifest: null

  property bool opened: false
  property int selectedIndex: 0
  property string currentMode: ""
  property bool superSeen: false
  readonly property string script: Quickshell.env("HOME") + "/.local/bin/display-mode"

  readonly property var modes: [
    { id: "external", title: "External only", hint: "Laptop screen off" },
    { id: "extend",   title: "Extend",        hint: "Side by side" },
    { id: "mirror",   title: "Duplicate",     hint: "Same picture on both" },
    { id: "laptop",   title: "Laptop only",   hint: "External monitor off" }
  ]

  // Theme tokens shared with the Omarchy menu, so it follows every theme.
  property color background: Commons.Color.menu.background
  property color foreground: Commons.Color.menu.text
  property color accent: Commons.Color.accent
  property color scrim: Commons.Color.menu.scrim
  property color selectedBackground: Commons.Color.menu.selectedBackground
  property var borderSpec: Border.surfaceSpec("menu", "border", Commons.Color.menu.border, Math.max(1, Style.space(2)))
  readonly property int cornerRadius: Style.cornerRadius
  property string fontFamily: Style.font.menuFamily

  readonly property int tileWidth: Style.space(150)
  readonly property int tileHeight: Style.space(150)
  readonly property int tileGap: Style.space(12)
  readonly property int pad: Style.space(22)

  function indexOfMode(id) {
    for (var i = 0; i < modes.length; i++) if (modes[i].id === id) return i
    return 0
  }

  // Every Super + P lands here: the first opens the picker on the current
  // mode, each one after that moves to the next option.
  function open(payloadJson) {
    if (root.opened) {
      root.move(1)
      return
    }
    root.superSeen = false
    root.selectedIndex = root.currentMode ? (root.indexOfMode(root.currentMode) + 1) % modes.length : 0
    root.opened = true
    modeProbe.running = true
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  function close() { root.opened = false }

  function dismiss() {
    root.opened = false
    if (root.shell && typeof root.shell.hide === "function")
      root.shell.hide((root.manifest && root.manifest.id) || "zzkurtanidze.display")
  }

  function toggle() { if (root.opened) root.dismiss(); else root.open("{}") }

  function move(delta) {
    root.selectedIndex = (root.selectedIndex + delta + modes.length) % modes.length
  }

  function apply() {
    var mode = modes[root.selectedIndex].id
    root.dismiss()
    if (mode !== root.currentMode) {
      root.currentMode = mode
      Quickshell.execDetached([root.script, mode])
    }
  }

  // Ask the script which mode is active; the first press highlights the next one.
  Process {
    id: modeProbe
    command: [root.script]
    stdout: StdioCollector {
      onStreamFinished: {
        var m = this.text.trim()
        if (m && m !== root.currentMode) {
          root.currentMode = m
          if (root.opened) root.selectedIndex = (root.indexOfMode(m) + 1) % root.modes.length
        }
      }
    }
  }

  Component.onCompleted: modeProbe.running = true

  OverlayWindow {
    id: panel
    shown: root.opened
    WlrLayershell.namespace: "zzkurtanidze-display"

    Rectangle { anchors.fill: parent; color: root.scrim }
    MouseArea { anchors.fill: parent; onClicked: root.dismiss() }

    BorderSurface {
      id: card
      anchors.centerIn: parent
      width: root.tileWidth * root.modes.length + root.tileGap * (root.modes.length - 1) + root.pad * 2
      height: header.implicitHeight + root.tileHeight + root.pad * 2 + Style.space(16) + footer.implicitHeight + Style.space(10)
      radius: root.cornerRadius
      color: root.background
      borderSpec: root.borderSpec

      MouseArea { anchors.fill: parent; onClicked: {} }

      Item {
        id: keyCatcher
        anchors.fill: parent
        focus: true
        Keys.priority: Keys.BeforeItem

        Keys.onPressed: function(event) {
          var k = event.key
          if (k === Qt.Key_Super_L || k === Qt.Key_Super_R || k === Qt.Key_Meta) {
            root.superSeen = true
          } else if (k === Qt.Key_Escape) {
            root.dismiss()
          } else if (k === Qt.Key_Right || k === Qt.Key_Down || k === Qt.Key_Tab || k === Qt.Key_P || k === Qt.Key_L || k === Qt.Key_J) {
            root.move(1)
          } else if (k === Qt.Key_Left || k === Qt.Key_Up || k === Qt.Key_Backtab || k === Qt.Key_H || k === Qt.Key_K) {
            root.move(-1)
          } else if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space) {
            root.apply()
          } else if (k >= Qt.Key_1 && k <= Qt.Key_4) {
            root.selectedIndex = k - Qt.Key_1
            root.apply()
          } else {
            return
          }
          event.accepted = true
        }

        // Letting go of Super picks the highlighted option, as on Windows.
        Keys.onReleased: function(event) {
          var k = event.key
          if (k === Qt.Key_Super_L || k === Qt.Key_Super_R || k === Qt.Key_Meta) {
            event.accepted = true
            root.apply()
          }
        }
      }

      Column {
        anchors.fill: parent
        anchors.margins: root.pad
        spacing: Style.space(16)

        Text { font.capitalization: Font.AllLowercase;
          id: header
          text: "Display"
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.heading
          font.weight: Font.DemiBold
        }

        Row {
          spacing: root.tileGap

          Repeater {
            model: root.modes

            delegate: Rectangle {
              id: tile
              required property var modelData
              required property int index
              readonly property bool selected: index === root.selectedIndex
              readonly property bool active: modelData.id === root.currentMode
              readonly property color ink: selected ? root.accent : root.foreground

              width: root.tileWidth
              height: root.tileHeight
              radius: root.cornerRadius
              color: selected ? root.selectedBackground : "transparent"
              border.width: selected ? Math.max(2, Style.space(2)) : 1
              border.color: selected ? root.accent : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.10)
              Behavior on color { ColorAnimation { duration: 90 } }

              // Pictogram: laptop on the left, external monitor on the right.
              Item {
                id: art
                width: Style.space(104)
                height: Style.space(56)
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: Style.space(26)

                readonly property bool laptopOn: tile.modelData.id !== "external"
                readonly property bool monitorOn: tile.modelData.id !== "laptop"
                readonly property string laptopMark: tile.modelData.id === "extend" ? "1" : (tile.modelData.id === "mirror" ? "1" : "")
                readonly property string monitorMark: tile.modelData.id === "extend" ? "2" : (tile.modelData.id === "mirror" ? "1" : "")

                // laptop
                Item {
                  x: 0; y: Style.space(16)
                  width: Style.space(42); height: Style.space(36)
                  opacity: art.laptopOn ? 1 : 0.28
                  Rectangle {
                    id: lid
                    width: parent.width - Style.space(6); height: Style.space(27)
                    anchors.horizontalCenter: parent.horizontalCenter
                    radius: Style.space(3)
                    color: art.laptopOn ? Qt.rgba(tile.ink.r, tile.ink.g, tile.ink.b, 0.22) : "transparent"
                    border.width: Math.max(1.5, Style.space(2)); border.color: tile.ink
                    Text { font.capitalization: Font.AllLowercase;
                      anchors.centerIn: parent; text: art.laptopMark; color: tile.ink
                      font.family: root.fontFamily; font.pixelSize: Style.font.body; font.weight: Font.Bold
                    }
                  }
                  Rectangle {
                    anchors.top: lid.bottom; anchors.topMargin: Style.space(2)
                    width: parent.width; height: Style.space(4); radius: Style.space(2)
                    color: tile.ink
                  }
                }

                // external monitor
                Item {
                  x: Style.space(50); y: 0
                  width: Style.space(54); height: Style.space(56)
                  opacity: art.monitorOn ? 1 : 0.28
                  Rectangle {
                    id: screen
                    width: parent.width; height: Style.space(38)
                    radius: Style.space(3)
                    color: art.monitorOn ? Qt.rgba(tile.ink.r, tile.ink.g, tile.ink.b, 0.22) : "transparent"
                    border.width: Math.max(1.5, Style.space(2)); border.color: tile.ink
                    Text { font.capitalization: Font.AllLowercase;
                      anchors.centerIn: parent; text: art.monitorMark; color: tile.ink
                      font.family: root.fontFamily; font.pixelSize: Style.font.title; font.weight: Font.Bold
                    }
                  }
                  Rectangle {
                    anchors.top: screen.bottom; anchors.horizontalCenter: screen.horizontalCenter
                    width: Style.space(4); height: Style.space(9); color: tile.ink
                  }
                  Rectangle {
                    anchors.bottom: parent.bottom; anchors.horizontalCenter: screen.horizontalCenter
                    width: Style.space(22); height: Style.space(3); radius: Style.space(2); color: tile.ink
                  }
                }
              }

              Column {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: Style.space(16)
                spacing: Style.space(3)

                Text { font.capitalization: Font.AllLowercase;
                  anchors.horizontalCenter: parent.horizontalCenter
                  text: tile.modelData.title
                  color: tile.selected ? root.accent : root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.title
                  font.weight: tile.selected ? Font.DemiBold : Font.Normal
                }
                Text { font.capitalization: Font.AllLowercase;
                  anchors.horizontalCenter: parent.horizontalCenter
                  text: tile.active ? "● current" : tile.modelData.hint
                  color: root.foreground
                  opacity: tile.active ? 0.75 : 0.45
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  width: root.tileWidth - Style.space(12)
                  horizontalAlignment: Text.AlignHCenter
                  elide: Text.ElideRight
                }
              }

              MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onContainsMouseChanged: if (containsMouse) root.selectedIndex = tile.index
                onClicked: { root.selectedIndex = tile.index; root.apply() }
              }
            }
          }
        }

        Text { font.capitalization: Font.AllLowercase;
          id: footer
          text: "Hold Super, tap P to move · release Super to switch · Esc to cancel"
          color: root.foreground
          opacity: 0.4
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
        }
      }
    }
  }
}
