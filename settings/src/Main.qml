import QtQuick
import QtQuick.Window

Window {
  id: root
  width: 1100; height: 820
  minimumWidth: 560; minimumHeight: 400
  visible: true
  title: "settings"
  color: theme.background

  readonly property string mono: "JetBrainsMono Nerd Font"
  readonly property int cardRadius: Math.min(12, theme.radius)
  readonly property int rowRadius: Math.min(8, theme.radius)
  readonly property color hairline: Qt.alpha(theme.foreground, 0.07)
  // The list of pages sits a shade lower than the page itself.
  readonly property color sunken: Qt.darker(theme.background, 1.3)

  // Icons by name, so no page has to carry a glyph nobody can read in the source.
  function glyph(code) { return String.fromCodePoint(code) }
  readonly property var ic: ({
    wifi: glyph(0xf05a9), wifiOff: glyph(0xf05aa), wifi1: glyph(0xf091f), wifi2: glyph(0xf0922), wifi3: glyph(0xf0925), wifi4: glyph(0xf0928),
    network: glyph(0xf0317), ethernet: glyph(0xf0200), bluetooth: glyph(0xf00af), monitor: glyph(0xf0379), sound: glyph(0xf057e),
    power: glyph(0xf0241), battery: glyph(0xf0079), mouse: glyph(0xf037d), keyboard: glyph(0xf030c), printer: glyph(0xf042a),
    palette: glyph(0xf03d8), windows: glyph(0xf05b2), apps: glyph(0xf003b), bell: glyph(0xf009a), access: glyph(0xf02e6),
    shield: glyph(0xf099d), share: glyph(0xf0497), account: glyph(0xf0004), clock: glyph(0xf0150), language: glyph(0xf05ca),
    info: glyph(0xf02fc), chevron: glyph(0xf0142), unfold: glyph(0xf054f), check: glyph(0xf012c), close: glyph(0xf0156),
    search: glyph(0xf0349), lock: glyph(0xf033e), headphones: glyph(0xf02cb), speaker: glyph(0xf04c3), microphone: glyph(0xf036c),
    phone: glyph(0xf011c), gamepad: glyph(0xf0297), laptop: glyph(0xf0322), image: glyph(0xf02e9), vpn: glyph(0xf0582),
    brightness: glyph(0xf00df), night: glyph(0xf0594)
  })

  // group: the heading this page starts in the list on the left
  readonly property var pages: [
    { id: "wifi", name: "wi-fi", icon: ic.wifi, file: "WifiPage", uses: ["network"], group: "connections" },
    { id: "network", name: "network", icon: ic.network, file: "NetPage", uses: ["network"] },
    { id: "bluetooth", name: "bluetooth", icon: ic.bluetooth, file: "BluePage", uses: ["bluetooth"] },
    { id: "displays", name: "displays", icon: ic.monitor, file: "ScreensPage", uses: ["displays"], group: "devices" },
    { id: "sound", name: "sound", icon: ic.sound, file: "AudioPage", uses: ["sound"] },
    { id: "power", name: "power", icon: ic.power, file: "EnergyPage", uses: ["power"] },
    { id: "mouse", name: "mouse & touchpad", icon: ic.mouse, file: "MousePage", uses: ["input"] },
    { id: "keyboard", name: "keyboard", icon: ic.keyboard, file: "KeysPage", uses: ["input"] },
    { id: "printers", name: "printers", icon: ic.printer, file: "PrintPage", uses: ["printers"] },
    { id: "appearance", name: "appearance", icon: ic.palette, file: "LooksPage", uses: ["desktop"], group: "desktop" },
    { id: "windows", name: "windows", icon: ic.windows, file: "WindowsPage", uses: ["desktop"] },
    { id: "apps", name: "default apps", icon: ic.apps, file: "DefaultAppsPage", uses: ["apps"] },
    { id: "notifications", name: "notifications", icon: ic.bell, file: "NotifyPage", uses: ["privacy"] },
    { id: "accessibility", name: "accessibility", icon: ic.access, file: "AccessPage", uses: ["desktop", "input"] },
    { id: "privacy", name: "privacy & security", icon: ic.shield, file: "PrivatePage", uses: ["privacy", "power"], group: "system" },
    { id: "sharing", name: "sharing", icon: ic.share, file: "SharePage", uses: ["people", "about"] },
    { id: "accounts", name: "users & accounts", icon: ic.account, file: "AccountsPage", uses: ["people"] },
    { id: "time", name: "date & time", icon: ic.clock, file: "TimePage", uses: ["clock"] },
    { id: "language", name: "language & region", icon: ic.language, file: "LanguagePage", uses: ["clock"] },
    { id: "about", name: "about", icon: ic.info, file: "AboutPage", uses: ["about"] }
  ]
  readonly property var sections: ({ network: network, bluetooth: bluetooth, displays: displays, sound: sound, power: power, desktop: desktop,
                                     input: input, apps: apps, about: about, clock: clock, people: people, privacy: privacy, printers: printers })

  property int current: 0
  property string zone: "side"        // where the keys go: side or page
  property bool help: false
  property bool everything: false     // every page is loaded once a search needs them
  property bool gPressed: false
  property var found: []
  readonly property bool searching: search.text !== ""
  readonly property Item shown: stack.count > current && stack.itemAt(current) ? stack.itemAt(current).item : null

  function go(i) {
    current = Math.max(0, Math.min(pages.length - 1, i))
    side.positionViewAtIndex(current, ListView.Contain)
  }
  function open(id) { for (var i = 0; i < pages.length; i++) if (pages[i].id === id) { go(i); return true } return false }
  function enter() { if (!shown) return; zone = "page"; shown.arrive() }
  function wake() {
    var uses = pages[current].uses
    for (var k in sections) sections[k].active = visible && uses.indexOf(k) >= 0
  }
  function pick(title, options, now, done) { picker.open(title, options, now, done) }
  function ask(title, how, done) { asker.open(title, how || {}, done) }
  function confirm(text, done) { asker.open(text, { yesNo: true }, done) }
  function say(text) { toast.text = text; toastTime.restart() }
  // "5 minutes" for 300
  function span(seconds) {
    if (!seconds) return "never"
    if (seconds < 60) return seconds + " seconds"
    if (seconds < 3600) return seconds / 60 === 1 ? "1 minute" : Math.round(seconds / 60) + " minutes"
    return seconds / 3600 === 1 ? "1 hour" : Math.round(seconds / 360) / 10 + " hours"
  }
  function spans(now) {
    var all = [60, 120, 180, 300, 600, 900, 1800, 3600]
    if (now > 0 && all.indexOf(now) < 0) { all.push(now); all.sort(function(a, b) { return a - b }) }
    all.push(0)
    return all.map(function(s) { return { value: s, label: root.span(s) } })
  }

  function look() {
    var q = search.text.toLowerCase().trim(), out = []
    if (!q) { found = []; return }
    for (var p = 0; p < pages.length; p++) {
      if (pages[p].name.indexOf(q) >= 0) out.push({ page: p, line: null, title: pages[p].name, note: "", icon: pages[p].icon })
      var sheet = stack.itemAt(p) ? stack.itemAt(p).item : null
      if (!sheet) continue
      var rows = sheet.entries()
      for (var i = 0; i < rows.length && out.length < 60; i++) {
        var l = rows[i].line, where = pages[p].name + (rows[i].group ? "  ›  " + rows[i].group : "")
        if ((l.title + " " + l.note + " " + rows[i].group).toLowerCase().indexOf(q) >= 0)
          out.push({ page: p, line: l, title: l.title, note: where, icon: pages[p].icon })
      }
    }
    found = out
    results.currentIndex = 0
  }
  function take(i) {
    var r = found[i]
    if (!r) return
    search.text = ""
    keys.forceActiveFocus()
    go(r.page)
    if (r.line && shown) { zone = "page"; shown.pick(r.line) } else zone = "side"
  }

  function key(e) {
    var k = e.key, t = e.text, ctrl = e.modifiers & Qt.ControlModifier
    var g = gPressed
    gPressed = false
    e.accepted = true
    // A screen change waits for a yes before anything else.
    if (displays.s.pending > 0) {
      if (k === Qt.Key_Return || k === Qt.Key_Enter || t === "y") displays.keep()
      else if (k === Qt.Key_Escape || t === "n") displays.revert()
      return
    }
    if (help) { help = false; return }
    if (t === "?") { help = true; return }
    if (t === "q" || (ctrl && k === Qt.Key_W)) { root.close(); return }
    if (t === "/" || (ctrl && k === Qt.Key_F)) { everything = true; search.forceActiveFocus(); return }
    var down = k === Qt.Key_Down || t === "j", up = k === Qt.Key_Up || t === "k"
    var enterKey = k === Qt.Key_Return || k === Qt.Key_Enter
    if (zone === "side") {
      if (down) go(current + 1)
      else if (up) go(current - 1)
      else if (k === Qt.Key_PageDown || (ctrl && k === Qt.Key_D)) go(current + 6)
      else if (k === Qt.Key_PageUp || (ctrl && k === Qt.Key_U)) go(current - 6)
      else if (t === "G" || k === Qt.Key_End) go(pages.length - 1)
      else if (k === Qt.Key_Home || (t === "g" && g)) go(0)
      else if (t === "g") gPressed = true
      else if (k === Qt.Key_Right || t === "l" || enterKey || k === Qt.Key_Tab) enter()
      else e.accepted = false
      return
    }
    var sheet = shown
    if (!sheet) { zone = "side"; return }
    if (k === Qt.Key_Escape || k === Qt.Key_Tab || k === Qt.Key_Backtab) zone = "side"
    else if (down) sheet.move(1)
    else if (up) sheet.move(-1)
    else if (k === Qt.Key_PageDown || (ctrl && k === Qt.Key_D)) sheet.move(8)
    else if (k === Qt.Key_PageUp || (ctrl && k === Qt.Key_U)) sheet.move(-8)
    else if (t === "G" || k === Qt.Key_End) sheet.move(10000)
    else if (k === Qt.Key_Home || (t === "g" && g)) sheet.move(-10000)
    else if (t === "g") gPressed = true
    else if (k === Qt.Key_Left || t === "h") { if (!sheet.adjust(-1)) zone = "side" }
    else if (k === Qt.Key_Right || t === "l") { if (!sheet.adjust(1)) sheet.activate() }
    else if (enterKey || k === Qt.Key_Space) sheet.activate()
    else if (k === Qt.Key_Delete || k === Qt.Key_Backspace || t === "d" || t === "x") sheet.remove()
    else if (t === "y" || t === "c") sheet.copy()
    else e.accepted = false
  }

  onCurrentChanged: wake()
  onVisibleChanged: wake()
  Component.onCompleted: { if (app.page) open(app.page); wake() }
  Connections {
    target: app
    function onSaid(text) { root.say(text) }
    function onAsked() { if (app.page) root.open(app.page); root.zone = "side"; root.requestActivate() }
  }

  Item {
    id: keys
    anchors.fill: parent
    focus: true
    Keys.onPressed: function(e) { root.key(e) }

    // The left side: search, then every page under the heading it belongs to
    Rectangle {
      id: sidebar
      visible: root.width > 760
      width: visible ? 248 : 0
      height: parent.height
      color: root.sunken
      Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: root.hairline }

      Rectangle {
        id: finder
        x: 12; y: 12; width: parent.width - 25; height: 34
        radius: root.rowRadius
        color: search.activeFocus ? theme.raised : Qt.alpha(theme.foreground, 0.05)
        border.color: search.activeFocus ? Qt.alpha(theme.accent, 0.6) : Qt.alpha(theme.foreground, 0.06)
        Txt { x: 10; width: 18; height: parent.height; horizontalAlignment: Text.AlignHCenter; text: root.ic.search; font.family: root.mono; font.pixelSize: 15; color: Qt.alpha(theme.foreground, 0.5) }
        Txt { x: 34; height: parent.height; visible: search.text === ""; text: "search settings"; color: Qt.alpha(theme.foreground, 0.45); font.pixelSize: 13 }
        TextInput {
          id: search
          anchors { fill: parent; leftMargin: 34; rightMargin: 10 }
          verticalAlignment: TextInput.AlignVCenter
          clip: true
          color: theme.foreground
          selectionColor: Qt.alpha(theme.accent, 0.35)
          selectedTextColor: theme.foreground
          font.family: "Inter"; font.pixelSize: 13
          onTextChanged: Qt.callLater(root.look)
          Keys.onEscapePressed: { text = ""; keys.forceActiveFocus() }
          Keys.onReturnPressed: root.take(results.currentIndex)
          Keys.onEnterPressed: root.take(results.currentIndex)
          Keys.onDownPressed: results.currentIndex = Math.min(root.found.length - 1, results.currentIndex + 1)
          Keys.onUpPressed: results.currentIndex = Math.max(0, results.currentIndex - 1)
        }
        MouseArea { anchors.fill: parent; enabled: !search.activeFocus; cursorShape: Qt.IBeamCursor; onClicked: { root.everything = true; search.forceActiveFocus() } }
      }

      ListView {
        id: side
        x: 12
        width: parent.width - 25
        anchors { top: finder.bottom; topMargin: 12; bottom: parent.bottom; bottomMargin: 10 }
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.pages.length
        delegate: Item {
          id: entry
          required property int index
          readonly property var page: root.pages[index]
          readonly property bool here: root.current === index
          readonly property bool lit: here && root.zone === "side" && !root.searching
          readonly property int cap: page.group ? (index === 0 ? 20 : 30) : 0
          width: side.width
          height: 32 + cap
          Txt {
            visible: entry.cap > 0
            x: 10; y: entry.cap - 20; height: 18
            text: entry.page.group || ""
            font.pixelSize: 11; font.weight: Font.DemiBold; font.letterSpacing: 0.5
            color: Qt.alpha(theme.foreground, 0.42)
          }
          Rectangle {
            y: entry.cap; width: parent.width; height: 32
            radius: root.rowRadius
            color: entry.here ? (entry.lit ? theme.selection : Qt.alpha(theme.foreground, 0.08)) : over.containsMouse ? Qt.alpha(theme.foreground, 0.04) : "transparent"
            Rectangle {
              x: 6; anchors.verticalCenter: parent.verticalCenter
              width: 22; height: 22; radius: Math.min(6, theme.radius)
              color: entry.here ? theme.accent : Qt.alpha(theme.foreground, 0.07)
              Txt {
                anchors.centerIn: parent
                text: entry.page.icon
                font.family: root.mono; font.pixelSize: 14
                color: entry.here ? theme.background : Qt.alpha(theme.foreground, 0.8)
              }
            }
            Txt {
              x: 38; width: parent.width - 48; height: parent.height
              text: entry.page.name
              font.weight: entry.here ? Font.Medium : Font.Normal
              color: entry.here ? theme.foreground : Qt.alpha(theme.foreground, 0.82)
            }
            MouseArea { id: over; anchors.fill: parent; hoverEnabled: true; onClicked: { search.text = ""; keys.forceActiveFocus(); root.go(entry.index); root.zone = "side" } }
          }
        }
      }
    }

    // The page
    Item {
      id: content
      anchors { left: sidebar.right; right: parent.right; top: parent.top; bottom: parent.bottom }
      Repeater {
        id: stack
        model: root.pages.length
        Loader {
          required property int index
          anchors.fill: parent
          // While searching, every page counts as visible so its rows can be found.
          visible: index === root.current || root.searching
          opacity: index === root.current && !root.searching ? 1 : 0
          enabled: index === root.current && !root.searching
          active: index === root.current || root.everything
          asynchronous: index !== root.current
          source: root.pages[index].file + ".qml"
          onLoaded: if (root.searching) Qt.callLater(root.look)
        }
      }

      // What a search found
      Item {
        id: finds
        visible: root.searching
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(parent.width - 48, 720)
        height: parent.height
        Txt { x: 2; y: 26; height: 30; text: root.found.length ? "results" : "no results"; font.pixelSize: 22; font.weight: Font.DemiBold }
        Txt {
          x: 2; y: 56; height: 20
          text: root.found.length ? root.found.length + (root.found.length === 1 ? " setting" : " settings") + " for “" + search.text + "”" : "nothing matches “" + search.text + "”"
          color: theme.dim; font.pixelSize: 13
        }
        Rectangle {
          y: 96; width: parent.width
          height: Math.min(parent.height - 120, root.found.length * 46)
          visible: root.found.length > 0
          radius: root.cardRadius
          color: theme.raised
          border.color: Qt.alpha(theme.foreground, 0.06)
          ListView {
            id: results
            anchors.fill: parent
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: root.found.length
            delegate: Item {
              id: hit
              required property int index
              readonly property var r: root.found[index] || ({})
              width: results.width; height: 46
              Rectangle { visible: hit.index > 0; x: 16; width: parent.width - 32; height: 1; color: root.hairline }
              Rectangle {
                anchors { fill: parent; margins: 3 }
                radius: Math.max(0, root.cardRadius - 3)
                color: hit.index === results.currentIndex ? theme.selection : "transparent"
              }
              Txt { x: 14; width: 22; height: parent.height; horizontalAlignment: Text.AlignHCenter; text: hit.r.icon || ""; font.family: root.mono; font.pixelSize: 17; color: Qt.alpha(theme.foreground, 0.7) }
              Txt { id: hitTitle; x: 46; width: Math.min(implicitWidth, parent.width * 0.55); height: parent.height; text: hit.r.title || "" }
              Txt { anchors { left: hitTitle.right; leftMargin: 12; right: parent.right; rightMargin: 16 } height: parent.height; horizontalAlignment: Text.AlignRight; text: hit.r.note || ""; color: theme.dim; font.pixelSize: 12 }
              MouseArea { anchors.fill: parent; onClicked: root.take(hit.index) }
            }
          }
        }
      }

      // What just happened, said once and then gone
      Rectangle {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 18 }
        visible: toast.text !== ""
        width: Math.min(parent.width - 48, said.implicitWidth + 32); height: 34
        radius: 17
        color: theme.raised
        border.color: Qt.alpha(theme.foreground, 0.12)
        Txt { id: said; anchors { fill: parent; leftMargin: 16; rightMargin: 16 } horizontalAlignment: Text.AlignHCenter; text: toast.text; font.pixelSize: 13 }
        QtObject { id: toast; property string text: "" }
        Timer { id: toastTime; interval: 5000; onTriggered: toast.text = "" }
      }
    }

    // A screen change asks to be kept
    Rectangle {
      anchors.fill: parent
      visible: displays.s.pending > 0
      color: Qt.alpha(theme.background, 0.92)
      MouseArea { anchors.fill: parent; hoverEnabled: true }
      Column {
        anchors.centerIn: parent
        spacing: 14
        Txt { anchors.horizontalCenter: parent.horizontalCenter; text: "keep these display settings?"; font.pixelSize: 20; font.weight: Font.DemiBold }
        Txt { anchors.horizontalCenter: parent.horizontalCenter; text: "reverting in " + (displays.s.pending || 0) + " seconds"; color: theme.dim }
        Row {
          anchors.horizontalCenter: parent.horizontalCenter
          spacing: 10
          Repeater {
            model: [{ label: "revert", keep: false }, { label: "keep changes", keep: true }]
            Rectangle {
              required property var modelData
              width: 132; height: 34; radius: root.rowRadius
              color: modelData.keep ? theme.accent : Qt.alpha(theme.foreground, 0.08)
              Txt { anchors.centerIn: parent; text: parent.modelData.label; font.pixelSize: 13; font.weight: Font.Medium; color: parent.modelData.keep ? theme.background : theme.foreground }
              MouseArea { anchors.fill: parent; onClicked: parent.modelData.keep ? displays.keep() : displays.revert() }
            }
          }
        }
      }
    }

    // Keys
    Rectangle {
      anchors.fill: parent
      visible: root.help
      color: theme.background
      MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: root.help = false }
      Column {
        anchors.centerIn: parent
        spacing: 22
        Txt { text: "keyboard"; font.pixelSize: 22; font.weight: Font.DemiBold }
        Grid {
          columns: root.width > 760 ? 4 : 2
          columnSpacing: 22; rowSpacing: 11
          Repeater {
            model: ["j k", "move", "enter", "open, switch, press", "l", "into the page", "space", "same as enter", "h  esc", "back to the list", "h l", "change a value", "gg G", "top, bottom", "d", "forget, remove", "/", "search settings", "y", "copy a value", "ctrl d u", "jump a few rows", "q", "close"]
            delegate: Txt { required property string modelData; required property int index; width: index % 2 ? 170 : 70; horizontalAlignment: index % 2 ? Text.AlignLeft : Text.AlignRight; text: modelData; color: index % 2 ? Qt.alpha(theme.foreground, 0.8) : theme.accent }
          }
        }
      }
    }
  }

  Picker { id: picker }
  Ask { id: asker }
}
