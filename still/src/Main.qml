import QtQuick
import QtQuick.Window
import Still

Window {
    id: win
    color: "transparent"
    flags: Qt.FramelessWindowHint
    title: "still"

    property string popup: "" // style, settings, keys or upload
    property point popupAt
    property bool typing: false
    readonly property bool keys: !typing && !(activeFocusItem instanceof TextInput)
    property bool sure: false

    readonly property var tools: [
        ["pencil", "P", "pencil"], ["line", "D", "line"], ["arrow", "A", "arrow"], ["rect", "S", "outline"], ["box", "R", "filled box"],
        ["circle", "C", "circle"], ["marker", "M", "marker"], ["text", "T", "text"], ["counter", "N", "numbers"],
        ["pixelate", "B", "pixelate"], ["blur", "V", "blur"], ["invert", "I", "invert"], ["grab", "G", "pick a color"]]

    function open(name, at) {
        popup = popup === name ? "" : name
        popupAt = at || Qt.point(panel.x + panel.width / 2, panel.y)
    }
    function finishText() {
        if (!typing) return
        typing = false
        editor.commitText(input.text)
        root.forceActiveFocus()
    }
    function act(f) { finishText(); popup = ""; f() }
    function back() {
        if (popup !== "") popup = ""
        else if (editor.tool !== "") editor.tool = editor.tool
        else leave("esc")
    }
    // Drawings are only thrown away when asked twice.
    function leave(how) {
        if (editor.canUndo && !sure) { sure = true; say(how + " again to throw this away") }
        else shell.cancel()
    }
    function say(text) { toast.text = text; toast.visible = true; toastTimer.restart() }

    Component.onCompleted: {
        editor.color = shell.settings.color
        editor.size = shell.settings.size
        shell.ready(editor, win)
        root.forceActiveFocus()
    }
    Connections { target: shell; function onToast(text) { win.say(text) } }

    Item { id: root; anchors.fill: parent; focus: true }

    Editor {
        id: editor
        anchors.fill: parent
        accent: theme.accent
        dimming: shell.settings.dimming
        magnifier: shell.settings.magnifier
        onStyleChanged: { shell.settings.color = "" + color; shell.settings.size = size }
        onPressed: { win.popup = ""; win.sure = false; root.forceActiveFocus() }
        onAreaReleased: shell.selected()
        onDoubleClicked: win.act(shell.accept)
        onMenuWanted: at => win.open("style", at)
        onColorGrabbed: (c, copy) => {
            if (copy) shell.copyText("" + c)
            win.say(copy ? c + " copied" : "drawing in " + c)
        }
        onTextWanted: (at, text) => {
            input.x = at.x; input.y = at.y
            input.text = text
            win.typing = true
            input.forceActiveFocus()
            input.cursorPosition = text.length
        }
    }

    // While typing, a click anywhere else finishes the text.
    MouseArea { anchors.fill: parent; visible: win.typing; onPressed: win.finishText() }
    TextEdit {
        id: input
        visible: win.typing
        color: editor.color
        selectionColor: theme.selection
        font { family: "Inter"; weight: Font.DemiBold; pixelSize: Math.round(10 + editor.size * 2.5) }
        Keys.onEscapePressed: win.finishText()
        Keys.onPressed: e => {
            if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && (e.modifiers & Qt.ControlModifier)) { win.finishText(); e.accepted = true }
        }
        Rectangle { anchors { fill: parent; margins: -5 } z: -1; color: "transparent"; border.color: theme.accent; opacity: 0.6; radius: 4 }
    }

    // ---- keys ----
    Instantiator {
        model: win.tools
        delegate: Shortcut { required property var modelData; sequence: modelData[1]; enabled: win.keys; onActivated: editor.tool = modelData[0] }
    }
    Instantiator {
        model: 9
        delegate: Shortcut { required property int index; sequence: "" + (index + 1); enabled: win.keys; onActivated: editor.size = index + 1 }
    }
    Instantiator {
        model: [["Left", -1, 0], ["Right", 1, 0], ["Up", 0, -1], ["Down", 0, 1]]
        delegate: QtObject {
            id: arrow
            required property var modelData
            property Shortcut move: Shortcut { sequence: arrow.modelData[0]; enabled: win.keys; onActivated: editor.nudge(arrow.modelData[1], arrow.modelData[2], 0, 0) }
            property Shortcut grow: Shortcut { sequence: "Shift+" + arrow.modelData[0]; enabled: win.keys; onActivated: editor.nudge(0, 0, arrow.modelData[1], arrow.modelData[2]) }
        }
    }
    Shortcut { sequence: "Escape"; enabled: !win.typing; onActivated: { if (win.keys) win.back(); else root.forceActiveFocus() } }
    Shortcut { sequences: ["Q", "Ctrl+Q"]; enabled: win.keys; onActivated: win.leave("q") }
    Shortcut { sequences: ["Return", "Enter", "Space"]; enabled: win.keys; onActivated: win.act(shell.accept) }
    Shortcut { sequence: "Ctrl+C"; enabled: win.keys; onActivated: win.act(shell.copy) }
    Shortcut { sequence: "Ctrl+S"; onActivated: win.act(shell.save) }
    Shortcut { sequence: "Ctrl+Shift+S"; onActivated: win.act(shell.saveAs) }
    Shortcut { sequence: "Ctrl+P"; onActivated: win.act(shell.pin) }
    Shortcut { sequence: "Ctrl+O"; onActivated: win.act(shell.openWith) }
    Shortcut { sequence: "Ctrl+E"; onActivated: win.act(shell.readText) }
    Shortcut { sequence: "Ctrl+U"; enabled: win.keys; onActivated: win.open("upload") }
    Shortcut { sequence: "Ctrl+A"; enabled: win.keys; onActivated: editor.selectAll() }
    Shortcut { sequence: "Ctrl+Z"; enabled: win.keys; onActivated: editor.undo() }
    Shortcut { sequences: ["Ctrl+Shift+Z", "Ctrl+Y"]; enabled: win.keys; onActivated: editor.redo() }
    Shortcut { sequences: ["Delete", "Backspace"]; enabled: win.keys; onActivated: editor.removePicked() }
    Shortcut { sequence: "Ctrl+Backspace"; enabled: win.keys; onActivated: editor.clear() }
    Shortcut { sequence: "["; enabled: win.keys; onActivated: editor.raisePicked(false) }
    Shortcut { sequence: "]"; enabled: win.keys; onActivated: editor.raisePicked(true) }
    Shortcut { sequences: ["?", "Shift+?", "F1"]; enabled: win.keys; onActivated: win.open("keys") }

    // ---- size of the area ----
    Rectangle {
        visible: editor.hasArea
        x: Math.max(8, Math.min(win.width - width - 8, editor.area.x))
        y: editor.area.y > 36 ? editor.area.y - 32 : editor.area.y + 8
        width: sizeText.width + 16; height: 24
        radius: Math.min(6, theme.radius)
        color: theme.background
        Text { id: sizeText; anchors.centerIn: parent; text: editor.pixels.width + " × " + editor.pixels.height; color: theme.foreground; font { family: "Inter"; pixelSize: 11 } }
    }

    // ---- toolbar ----
    Rectangle {
        id: panel
        visible: editor.hasArea && !editor.busy && !win.typing
        width: 13 * 34 + 14; height: 84
        readonly property real below: editor.area.y + editor.area.height + 12
        x: Math.max(8, Math.min(win.width - width - 8, editor.area.x + editor.area.width / 2 - width / 2))
        y: below + height + 8 <= win.height ? below : editor.area.y - height - 44 >= 8 ? editor.area.y - height - 44 : win.height - height - 20
        radius: theme.radius
        color: theme.background
        border.color: Qt.rgba(1, 1, 1, 0.08)
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onWheel: w => editor.size += w.angleDelta.y > 0 ? 1 : -1 }
        Row {
            x: 8; y: 8
            spacing: 2
            Repeater {
                model: win.tools
                Tool {
                    required property var modelData
                    icon: modelData[0]
                    tip: modelData[2] + "  " + modelData[1].toLowerCase()
                    on: editor.tool === modelData[0]
                    onClicked: { win.popup = ""; editor.tool = modelData[0] }
                }
            }
        }
        Row {
            x: 8; y: 44
            spacing: 2
            Rectangle {
                width: 66; height: 32
                radius: Math.min(8, theme.radius)
                color: styleMouse.containsMouse || win.popup === "style" ? Qt.rgba(1, 1, 1, 0.07) : "transparent"
                Rectangle { x: 8; anchors.verticalCenter: parent.verticalCenter; width: 16; height: 16; radius: 8; color: editor.color; border.color: Qt.rgba(1, 1, 1, 0.3) }
                Text { x: 32; anchors.verticalCenter: parent.verticalCenter; text: editor.size + " px"; color: theme.foreground; font { family: "Inter"; pixelSize: 11 } }
                MouseArea { id: styleMouse; anchors.fill: parent; hoverEnabled: true; onClicked: win.open("style") }
            }
            Tool { icon: "undo"; tip: "undo  ctrl z"; enabled: editor.canUndo; onClicked: editor.undo() }
            Tool { icon: "redo"; tip: "redo  ctrl shift z"; enabled: editor.canRedo; onClicked: editor.redo() }
            Tool { icon: "settings"; tip: "settings"; on: win.popup === "settings"; onClicked: win.open("settings") }
            Tool { icon: "ocr"; tip: "copy the text  ctrl e"; onClicked: win.act(shell.readText) }
            Tool { icon: "pin"; tip: "pin to screen  ctrl p"; onClicked: win.act(shell.pin) }
            Tool { icon: "open"; tip: "open with  ctrl o"; onClicked: win.act(shell.openWith) }
            Tool { icon: "upload"; tip: "upload  ctrl u"; on: win.popup === "upload"; onClicked: win.open("upload") }
            Tool { icon: "save"; tip: "save  ctrl s"; onClicked: win.act(shell.save) }
            Tool { icon: "close"; tip: "close  esc"; onClicked: win.leave("click") }
            Rectangle {
                width: 66; height: 32
                radius: Math.min(8, theme.radius)
                color: theme.accent
                opacity: copyMouse.containsMouse ? 1 : 0.9
                Text { anchors.centerIn: parent; text: "copy"; color: theme.background; font { family: "Inter"; pixelSize: 12; weight: Font.DemiBold } }
                MouseArea { id: copyMouse; anchors.fill: parent; hoverEnabled: true; onClicked: win.act(shell.copy) }
            }
        }
    }

    // ---- popups ----
    Rectangle {
        id: pop
        visible: win.popup !== "" && !editor.busy
        readonly property Item content: win.popup === "style" ? style : win.popup === "settings" ? settings : win.popup === "keys" ? help : ask
        width: content.width + 32; height: content.height + 32
        x: win.popup === "keys" ? (win.width - width) / 2 : Math.max(8, Math.min(win.width - width - 8, win.popupAt.x - width / 2))
        y: win.popup === "keys" ? (win.height - height) / 2
           : win.popupAt.y - height - 8 >= 8 ? win.popupAt.y - height - 8 : Math.max(8, Math.min(win.height - height - 8, win.popupAt.y + (win.popupAt.y === panel.y ? panel.height : 0) + 8))
        radius: theme.radius
        color: theme.background
        border.color: Qt.rgba(1, 1, 1, 0.1)
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: root.forceActiveFocus(); onWheel: w => editor.size += w.angleDelta.y > 0 ? 1 : -1 }

        Column {
            id: style
            visible: win.popup === "style"
            x: 16; y: 16; width: 220
            spacing: 12
            Grid {
                columns: 6; columnSpacing: 15; rowSpacing: 10
                Repeater {
                    model: ["#48ff00", "#ff4d4d", "#ffe14d", "#4da3ff", "#4de1d2", "#ffffff", theme.accent, "#1f9d55", "#b3261e", "#1d4ed8", "#8a928a", "#000000"]
                    Rectangle {
                        required property var modelData
                        width: 24; height: 24; radius: 12
                        color: modelData
                        border { width: Qt.colorEqual(editor.color, modelData) ? 2 : 1; color: Qt.colorEqual(editor.color, modelData) ? theme.foreground : Qt.rgba(1, 1, 1, 0.18) }
                        MouseArea { anchors.fill: parent; onClicked: editor.color = parent.modelData }
                    }
                }
            }
            Rectangle {
                id: shade
                width: 220; height: 110
                property real hue: 0.3
                color: Qt.hsva(hue, 1, 1, 1)
                Rectangle { anchors.fill: parent; gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: "#ffffffff" } GradientStop { position: 1; color: "#00ffffff" } } }
                Rectangle { anchors.fill: parent; gradient: Gradient { GradientStop { position: 0; color: "#00000000" } GradientStop { position: 1; color: "#ff000000" } } }
                Rectangle { x: editor.color.hsvSaturation * shade.width - 6; y: (1 - editor.color.hsvValue) * shade.height - 6; width: 12; height: 12; radius: 6; color: "transparent"; border { width: 2; color: editor.color.hsvValue > 0.5 ? "#000000" : "#ffffff" } }
                MouseArea {
                    anchors.fill: parent
                    function pick(e) { editor.color = Qt.hsva(shade.hue, Math.max(0, Math.min(1, e.x / width)), 1 - Math.max(0, Math.min(1, e.y / height)), 1) }
                    onPressed: e => pick(e)
                    onPositionChanged: e => pick(e)
                }
            }
            Rectangle {
                id: hues
                width: 220; height: 12; radius: 6
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: "#ff0000" } GradientStop { position: 0.167; color: "#ffff00" } GradientStop { position: 0.333; color: "#00ff00" }
                    GradientStop { position: 0.5; color: "#00ffff" } GradientStop { position: 0.667; color: "#0000ff" } GradientStop { position: 0.833; color: "#ff00ff" } GradientStop { position: 1; color: "#ff0000" }
                }
                Rectangle { x: shade.hue * (hues.width - 12); width: 12; height: 12; radius: 6; color: "transparent"; border { width: 2; color: "#ffffff" } }
                MouseArea {
                    anchors { fill: parent; margins: -4 }
                    function pick(e) {
                        shade.hue = Math.max(0, Math.min(0.999, (e.x - 4) / hues.width))
                        editor.color = Qt.hsva(shade.hue, Math.max(0.05, editor.color.hsvSaturation), Math.max(0.05, editor.color.hsvValue), 1)
                    }
                    onPressed: e => pick(e)
                    onPositionChanged: e => pick(e)
                }
            }
            Row {
                spacing: 12
                Field { width: 84; value: "" + editor.color; onEntered: t => { if (/^#?[0-9a-f]{6}$/i.test(t)) editor.color = t[0] === "#" ? t : "#" + t } }
                Slide { width: 124; from: 1; to: 40; value: editor.size; onMoved: v => editor.size = Math.round(v) }
            }
        }

        Column {
            id: settings
            visible: win.popup === "settings"
            x: 16; y: 16; width: 300
            spacing: 4
            Toggle { key: "copyOnSave"; label: "also copy when saving" }
            Toggle { key: "saveOnCopy"; label: "also save when copying" }
            Toggle { key: "rememberArea"; label: "start with the last area" }
            Toggle { key: "magnifier"; label: "magnifier" }
            Toggle { key: "keepHistory"; label: "keep the last 24 in history" }
            Item {
                width: parent.width; height: 28
                Text { anchors.verticalCenter: parent.verticalCenter; text: "darkness around the area"; color: theme.foreground; font { family: "Inter"; pixelSize: 12 } }
                Slide { anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: 110; from: 0.1; to: 0.9; value: shell.settings.dimming; onMoved: v => shell.settings.dimming = v }
            }
            Repeater {
                model: [["folder", "folder"], ["name", "file name"], ["imgurClientId", "imgur client id"]]
                Item {
                    id: line
                    required property var modelData
                    width: settings.width; height: 34
                    Text { anchors.verticalCenter: parent.verticalCenter; text: line.modelData[1]; color: theme.foreground; font { family: "Inter"; pixelSize: 12 } }
                    Field { anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: 190; value: shell.settings[line.modelData[0]]; onEntered: t => shell.settings[line.modelData[0]] = t }
                }
            }
        }

        Column {
            id: ask
            visible: win.popup === "upload"
            x: 16; y: 16; width: 250
            spacing: 12
            Text { width: parent.width; wrapMode: Text.Wrap; text: "upload this to imgur? anyone with the link can see it."; color: theme.foreground; font { family: "Inter"; pixelSize: 12 } }
            Rectangle {
                width: 80; height: 30; radius: Math.min(8, theme.radius); color: theme.accent
                Text { anchors.centerIn: parent; text: "upload"; color: theme.background; font { family: "Inter"; pixelSize: 12; weight: Font.DemiBold } }
                MouseArea { anchors.fill: parent; onClicked: win.act(shell.upload) }
            }
        }

        Grid {
            id: help
            visible: win.popup === "keys"
            x: 16; y: 16
            columns: 4; columnSpacing: 20; rowSpacing: 8
            Repeater {
                model: ["enter", "copy and close", "p d a", "pencil, line, arrow", "ctrl s", "save", "s r c", "outline, box, circle", "ctrl shift s", "save as", "m t n", "marker, text, numbers",
                    "ctrl p", "pin to screen", "b v i", "pixelate, blur, invert", "ctrl e", "copy the text inside", "g", "pick a color, shift copies it", "ctrl o", "open with", "1 to 9, wheel", "thickness",
                    "ctrl u", "upload", "right click", "colors", "ctrl a", "whole screen", "shift while drawing", "straight or square", "arrows", "move by a pixel", "click a drawing", "move or change it",
                    "shift arrows", "resize by a pixel", "delete", "remove that drawing", "ctrl z", "undo", "[ ]", "send back, bring forward", "ctrl shift z", "redo", "ctrl backspace", "clear everything"]
                Text { required property string modelData; required property int index; text: modelData; color: index % 2 ? theme.dim : theme.foreground; font { family: "Inter"; pixelSize: 12 } }
            }
        }
    }

    // ---- hints ----
    Rectangle {
        visible: !editor.hasArea && !editor.busy && win.popup === ""
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 48 }
        width: hint.width + 32; height: 36
        radius: theme.radius
        color: theme.background
        Text { id: hint; anchors.centerIn: parent; text: "drag to select  ·  enter for the whole screen  ·  ? for keys"; color: theme.dim; font { family: "Inter"; pixelSize: 12 } }
    }
    Rectangle {
        id: toast
        property alias text: toastText.text
        visible: false
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 48 }
        width: toastText.width + 32; height: 36
        radius: theme.radius
        color: theme.background
        border.color: theme.accent
        Text { id: toastText; anchors.centerIn: parent; color: theme.foreground; font { family: "Inter"; pixelSize: 12 } }
        Timer { id: toastTimer; interval: 2600; onTriggered: { toast.visible = false; win.sure = false } }
    }
}
