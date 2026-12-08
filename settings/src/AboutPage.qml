import QtQuick

Sheet {
  id: page
  title: "about"
  readonly property var s: about.s
  note: [s.device, s.os].filter(function(x) { return !!x }).join("  ·  ")

  Group {
    title: "this computer"
    Line {
      title: "device name"
      value: page.s.device || ""
      valueColor: theme.foreground
      button: "rename"
      onActivated: root.ask("computer name", { text: page.s.device || "", hint: "asks for your password" }, function(name) { about.rename(name) })
    }
    Fact { visible: !!page.s.model; title: "model"; value: page.s.model || "" }
  }

  Group {
    title: "hardware"
    Fact { title: "processor"; value: page.s.processor || "" }
    Fact { title: "memory"; value: page.s.memory || "" }
    Fact { title: "graphics"; value: page.s.graphics || "" }
    Fact { title: "disk"; value: page.s.disk || "" }
    Fact { visible: !!page.s.firmware; title: "firmware version"; value: page.s.firmware || "" }
  }

  Group {
    title: "software"
    Fact { title: "operating system"; value: page.s.os || "" }
    Fact { title: "desktop"; value: page.s.desktop || "" }
    Fact { title: "kernel"; value: page.s.kernel || "" }
    Fact { title: "uptime"; value: page.s.uptime || "" }
  }

  Group {
    title: "updates"
    Line {
      title: "system update"; note: page.s.updateDetail || ""
      value: page.s.update || ""
      valueColor: page.s.update === "update available" ? theme.accent : Qt.alpha(theme.foreground, 0.62)
      button: "update"
      onActivated: about.update()
    }
    Line { title: "system details"; note: "to paste when asking for help"; button: "copy"; onActivated: app.copy(about.summary()) }
  }
}
