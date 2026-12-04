import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Services.Mpris
import Quickshell.Services.UPower
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Item {
  id: root

  property string backgroundPath: ""
  property string videoPosterPath: ""
  property int backgroundVersion: 0
  property bool fingerprintConfigured: false
  property bool fingerprintUnavailable: false
  property bool authenticatingPassword: false
  property string failureMessage: ""
  property int failedAttempts: 0
  property bool inputEnabled: true
  property bool loadBackground: true
  property string passwordText: ""
  property bool syncingPasswordText: false

  readonly property string placeholderText: Commons.I18n.t("lock.enterPassword")
  readonly property int fieldWidth: 330
  readonly property int fieldHeight: 52
  readonly property int outlineThickness: 2
  readonly property int fieldFontSize: Style.font.body
  readonly property int passwordDotFontSize: Math.round(Style.font.heading * 1.05)
  readonly property int passwordDotLetterSpacing: Math.round(Style.font.heading * 0.19)
  // Space to keep clear on each side of the field for the fingerprint icon
  // (icon width plus a gap) so the centered dots never run under it.
  readonly property real fingerprintReserve: fingerprintConfigured ? Math.round(fingerprintIcon.implicitWidth + 12) : 0
  // Shrink the dots to fit once the password outgrows the field, so every
  // keystroke stays visible — otherwise long passwords clip with no feedback.
  readonly property real passwordDotScale: dotMetrics.advanceWidth > 0
    ? Math.min(1, (passwordInput.width - 4) / dotMetrics.advanceWidth)
    : 1
  readonly property bool showPasswordCursor: inputEnabled && !authenticatingPassword && failureMessage.length === 0
  readonly property bool errorState: failureMessage.length > 0

  // ---- Look: big clock, date, now playing, battery
  property date now: new Date()
  readonly property var locale: Qt.locale(Commons.I18n.formatLocale)
  readonly property color accent: Commons.Color.accent
  readonly property color ink: Commons.Color.lock.text
  readonly property string userName: Quickshell.env("USER") || ""
  readonly property var playing: {
    var list = Mpris.players ? Mpris.players.values : []
    for (var i = 0; i < list.length; i++) if (list[i] && list[i].isPlaying && list[i].trackTitle) return list[i]
    return null
  }
  readonly property var battery: UPower.displayDevice
  readonly property bool hasBattery: battery && battery.isLaptopBattery === true
  readonly property int batteryPercent: hasBattery ? Math.round(battery.percentage * 100) : 0
  readonly property bool charging: hasBattery && !UPower.onBattery
  function batteryGlyph() {
    if (charging) return "󰂄"
    var icons = ["󰂎", "󰁺", "󰁻", "󰁼", "󰁽", "󰁾", "󰁿", "󰂀", "󰂁", "󰂂", "󰁹"]
    return icons[Math.max(0, Math.min(10, Math.round(batteryPercent / 10)))]
  }

  Timer { interval: 1000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.now = new Date() }
  readonly property var inputBorderSpec: errorState
    ? Border.surfaceSpec("lock", "border-error", Commons.Color.lock.borderError, root.outlineThickness, "border-alpha")
    : Border.surfaceSpec("lock", "border-active", Commons.Color.lock.borderActive, root.outlineThickness, "border-alpha")

  // A video wallpaper shows its still poster: nothing plays behind the lock.
  readonly property bool video: Util.isVideoPath(root.backgroundPath)

  signal submitPassword(string password)
  signal passwordTextEdited(string password)
  signal clearFailureRequested()
  signal wakeRequested()

  function forcePasswordFocus() {
    passwordInput.forceActiveFocus()
  }

  function clearPassword() {
    passwordTextEdited("")
  }

  // Waking a DPMS-blanked display can stall the compositor for seconds while
  // the monitor modesets, so the wake key's release arrives late and client-side
  // key repeat floods the field with that character. A held key has no business
  // typing a password; only holding Backspace/Delete to clear stays useful.
  function dropsAutoRepeat(key) {
    return key !== Qt.Key_Backspace && key !== Qt.Key_Delete
  }

  function syncPasswordText() {
    if (passwordInput.text === passwordText) return
    syncingPasswordText = true
    passwordInput.text = passwordText
    syncingPasswordText = false
  }

  // The field loses focus while a password is checked (it is disabled then),
  // and forcing focus onto it would not stick until the check ends.
  function restorePasswordFocus() {
    if (inputEnabled && passwordInput.enabled && !passwordInput.activeFocus) forcePasswordFocus()
  }

  onPasswordTextChanged: syncPasswordText()
  onInputEnabledChanged: {
    if (inputEnabled) Qt.callLater(forcePasswordFocus)
  }

  // A VT switch, which the NVIDIA driver forces around every suspend, takes the
  // keyboard away and Qt drops the field's focus with it. Nothing gives it back
  // when the keyboard returns, so typing went nowhere until the field was clicked.
  Window.onActiveFocusItemChanged: Qt.callLater(restorePasswordFocus)
  Component.onCompleted: {
    syncPasswordText()
    if (inputEnabled) Qt.callLater(forcePasswordFocus)
  }

  // Measures the masked password at full size; passwordDotScale compares this
  // against the field width to decide how far the dots must shrink to fit.
  TextMetrics {
    id: dotMetrics
    font.family: Style.font.family
    font.pixelSize: root.passwordDotFontSize
    font.letterSpacing: root.passwordDotLetterSpacing
    text: "●".repeat(passwordInput.text.length)
  }

  Rectangle {
    anchors.fill: parent
    color: Commons.Color.background

    BackgroundMedia {
      id: wallpaper
      objectName: "lockWallpaper"
      anchors.fill: parent
      path: root.loadBackground ? (root.video ? root.videoPosterPath : root.backgroundPath) : ""
      version: root.backgroundVersion
      // Decode only once sized, at the lock's own size: an unsized first
      // request decoded the file at its native resolution, then again once
      // sized. That size is what the lock service keeps decoded ahead of the
      // lock, so the first frame has the wallpaper.
      cached: true
      constrainDecode: true
      decodeSize: Qt.size(width, height)
    }

    MultiEffect {
      anchors.fill: wallpaper
      source: wallpaper
      autoPaddingEnabled: false
      blurEnabled: root.loadBackground && wallpaper.ready
      blur: 0.85
      blurMax: 96
      blurMultiplier: 1.0
      brightness: 0.02
      saturation: 0.1
      contrast: -0.04
    }

    // Vignette: dark edges, darker bottom so the field and footer read well.
    Rectangle {
      anchors.fill: parent
      gradient: Gradient {
        GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.25) }
        GradientStop { position: 0.45; color: Qt.rgba(0, 0, 0, 0.0) }
        GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.35) }
      }
    }

    // ---- Clock
    Column {
      id: clock
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.bottom: parent.verticalCenter
      anchors.bottomMargin: Math.round(parent.height * 0.02)
      spacing: Math.round(parent.height * 0.006)

      Text { font.capitalization: Font.AllLowercase;
        anchors.horizontalCenter: parent.horizontalCenter
        textFormat: Text.PlainText
        text: root.now.toLocaleString(root.locale, "dddd · d MMMM").toUpperCase()
        color: root.accent
        font.family: "Inter"
        font.pixelSize: Math.round(root.height * 0.017)
        font.weight: Font.DemiBold
        font.letterSpacing: Math.round(root.height * 0.006)
        opacity: 0.9
      }

      Text { font.capitalization: Font.AllLowercase;
        anchors.horizontalCenter: parent.horizontalCenter
        textFormat: Text.PlainText
        text: root.now.toLocaleString(root.locale, "HH:mm")
        color: root.ink
        font.family: "Inter Display"
        font.pixelSize: Math.round(root.height * 0.2)
        font.weight: Font.ExtraLight
        font.letterSpacing: -Math.round(root.height * 0.006)
        font.features: { "tnum": 1 }
        style: Text.Raised
        styleColor: Qt.rgba(0, 0, 0, 0.25)
      }
    }

    // ---- Footer: now playing (left), battery (right)
    Row {
      visible: root.playing !== null
      anchors.left: parent.left
      anchors.bottom: parent.bottom
      anchors.margins: Math.round(parent.height * 0.04)
      spacing: 12

      Text { font.capitalization: Font.AllLowercase;
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: "󰎈"
        color: root.accent
        font.family: Style.font.family
        font.pixelSize: Style.font.heading
      }
      Column {
        anchors.verticalCenter: parent.verticalCenter
        Text { font.capitalization: Font.AllLowercase;
          textFormat: Text.PlainText
          text: root.playing ? root.playing.trackTitle : ""
          width: Math.min(implicitWidth, root.width * 0.3)
          elide: Text.ElideRight
          color: root.ink
          font.family: "Inter"
          font.pixelSize: Style.font.body
          font.weight: Font.DemiBold
        }
        Text { font.capitalization: Font.AllLowercase;
          textFormat: Text.PlainText
          text: root.playing ? (root.playing.trackArtist || "") : ""
          width: Math.min(implicitWidth, root.width * 0.3)
          elide: Text.ElideRight
          color: root.ink
          opacity: 0.55
          font.family: "Inter"
          font.pixelSize: Style.font.caption
        }
      }
    }

    Row {
      visible: root.hasBattery
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      anchors.margins: Math.round(parent.height * 0.04)
      spacing: 8
      Text { font.capitalization: Font.AllLowercase;
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: root.batteryGlyph()
        color: root.charging ? root.accent : (root.batteryPercent <= 15 ? Commons.Color.lock.textError : root.ink)
        font.family: Style.font.family
        font.pixelSize: Style.font.heading
      }
      Text { font.capitalization: Font.AllLowercase;
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: root.batteryPercent + "%"
        color: root.ink
        opacity: 0.75
        font.family: "Inter"
        font.pixelSize: Style.font.body
        font.weight: Font.DemiBold
      }
    }

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      onClicked: { root.wakeRequested(); root.forcePasswordFocus() }
      onPositionChanged: root.wakeRequested()
    }

    Text { font.capitalization: Font.AllLowercase;
      anchors.horizontalCenter: inputField.horizontalCenter
      anchors.bottom: inputField.top
      anchors.bottomMargin: 14
      textFormat: Text.PlainText
      text: root.userName
      color: root.ink
      opacity: 0.6
      font.family: "Inter"
      font.pixelSize: Style.font.body
      font.weight: Font.DemiBold
      font.letterSpacing: 1
    }

    BorderSurface {
      id: inputField
      width: root.fieldWidth
      height: root.fieldHeight
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.top: parent.verticalCenter
      anchors.topMargin: Math.round(parent.height * 0.12)
      color: Commons.Color.lock.background
      borderSpec: root.inputBorderSpec
      radius: height / 2
      property real shake: 0
      anchors.horizontalCenterOffset: shake

      // A wrong password shakes the field, like macOS.
      SequentialAnimation {
        id: shakeAnim
        NumberAnimation { target: inputField; property: "shake"; to: -14; duration: 50 }
        NumberAnimation { target: inputField; property: "shake"; to: 12; duration: 70 }
        NumberAnimation { target: inputField; property: "shake"; to: -8; duration: 70 }
        NumberAnimation { target: inputField; property: "shake"; to: 5; duration: 60 }
        NumberAnimation { target: inputField; property: "shake"; to: 0; duration: 60 }
      }
      Connections {
        target: root
        function onFailedAttemptsChanged() { if (root.failedAttempts > 0) shakeAnim.restart() }
      }
      clip: true

      TextInput {
        id: passwordInput
        anchors.fill: parent
        anchors.topMargin: inputField.borderTop
        // Reserve the fingerprint icon's width on both sides so the centered
        // dots stay symmetric and never slide under the icon as they grow.
        anchors.rightMargin: inputField.borderRight + 18 + root.fingerprintReserve
        anchors.bottomMargin: inputField.borderBottom
        anchors.leftMargin: inputField.borderLeft + 18 + root.fingerprintReserve
        verticalAlignment: TextInput.AlignVCenter
        horizontalAlignment: TextInput.AlignHCenter
        activeFocusOnPress: true
        clip: true
        enabled: root.inputEnabled && !root.authenticatingPassword
        readOnly: root.authenticatingPassword
        echoMode: TextInput.Password
        passwordCharacter: "\u25CF"
        passwordMaskDelay: 0
        color: Commons.Color.lock.text
        selectionColor: Commons.Color.lock.selection
        selectedTextColor: Commons.Color.lock.text
        font.family: Style.font.family
        font.pixelSize: text.length > 0 ? Math.max(1, Math.floor(root.passwordDotFontSize * root.passwordDotScale)) : root.fieldFontSize
        font.letterSpacing: text.length > 0 ? root.passwordDotLetterSpacing * root.passwordDotScale : 0
        cursorVisible: activeFocus && root.showPasswordCursor && text.length > 0
        cursorDelegate: Rectangle {
          width: 2
          color: Commons.Color.lock.text
          visible: passwordInput.cursorVisible
        }

        onTextChanged: {
          if (!root.syncingPasswordText) root.passwordTextEdited(text)
          if (text.length > 0) {
            root.wakeRequested()
          }
          if (text.length > 0 && root.failureMessage.length > 0) root.clearFailureRequested()
        }

        onAccepted: {
          var submitted = root.passwordText
          root.passwordTextEdited("")
          if (submitted.length > 0) root.submitPassword(submitted)
        }

        Keys.onPressed: function(event) {
          root.wakeRequested()
          if (event.isAutoRepeat && root.dropsAutoRepeat(event.key)) {
            event.accepted = true
            return
          }
          if (event.key === Qt.Key_Escape || (event.modifiers & Qt.ControlModifier && event.key === Qt.Key_U)) {
            root.passwordTextEdited("")
            event.accepted = true
          }
        }
      }

      Text { font.capitalization: Font.AllLowercase;
        textFormat: Text.PlainText
        anchors.fill: passwordInput
        text: root.authenticatingPassword ? Commons.I18n.t("lock.checking") : (root.failureMessage.length > 0 ? root.failureMessage : root.placeholderText)
        visible: passwordInput.text.length === 0
        color: root.authenticatingPassword ? Commons.Color.lock.text : (root.failureMessage.length > 0 ? Commons.Color.lock.textError : Commons.Color.lock.placeholder)
        font.family: Style.font.family
        font.pixelSize: root.fieldFontSize
        font.italic: !root.authenticatingPassword && root.failureMessage.length > 0
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
      }

      // Fingerprint hint pinned inside the field's right edge when a sensor is
      // enrolled, so the user knows they can touch to unlock instead of typing.
      // Matches hyprlock, which draws its fingerprint icon in the same spot.
      // A reader the shell cannot reach crosses out rather than disappears, so
      // it stops inviting touches that can never unlock.
      Text { font.capitalization: Font.AllLowercase;
        id: fingerprintIcon
        objectName: "fingerprintIndicator"
        textFormat: Text.PlainText
        anchors.right: parent.right
        anchors.rightMargin: inputField.borderRight + 18
        anchors.verticalCenter: parent.verticalCenter
        visible: root.fingerprintConfigured
        text: root.fingerprintUnavailable ? "󰺱" : "󰈷"
        color: root.fingerprintUnavailable ? Commons.Color.lock.textError : Commons.Color.lock.placeholder
        font.family: Style.font.family
        font.pixelSize: Math.round(root.fieldFontSize * 1.1)
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
      }
    }

    // The crossed-out icon has no meaning to a user who has never seen it — it
    // is not intuitive that it signals a broken reader — so the words carry the
    // explanation and the icon only reinforces it.
    Text { font.capitalization: Font.AllLowercase;
      objectName: "fingerprintUnavailableNotice"
      textFormat: Text.PlainText
      anchors.top: inputField.bottom
      anchors.topMargin: 18
      anchors.horizontalCenter: inputField.horizontalCenter
      visible: root.fingerprintConfigured && root.fingerprintUnavailable
      text: Commons.I18n.t("lock.fingerprintUnavailable")
      color: Commons.Color.lock.textError
      font.family: Style.font.family
      font.pixelSize: Style.font.heading
      font.italic: true
      horizontalAlignment: Text.AlignHCenter
    }
  }
}
