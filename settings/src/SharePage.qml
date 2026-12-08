import QtQuick

Sheet {
  id: page
  title: "sharing"
  readonly property var s: people.s
  note: about.s.device ? "this computer is “" + about.s.device + "”" : ""

  Group {
    Line {
      title: "computer name"; note: "how other devices see it"
      value: about.s.device || ""
      valueColor: theme.foreground
      button: "rename"
      onActivated: root.ask("computer name", { text: about.s.device || "", hint: "asks for your password" }, function(name) { about.rename(name) })
    }
  }

  Group {
    title: "file sharing"
    Line {
      title: "localsend"; note: "send files to devices nearby"
      button: page.s.localsend ? "open" : "install"
      onActivated: page.s.localsend ? people.localsend() : people.install("localsend")
    }
  }

  Group {
    title: "remote access"
    Flip {
      title: "remote login"; note: "sign in to this computer over ssh"
      on: page.s.remoteLogin === true
      onFlipped: function(on) { people.setRemoteLogin(on) }
    }
    Line {
      title: "tailscale"; note: "reach this computer privately from anywhere"
      value: page.s.tailscale ? "installed" : ""
      button: page.s.tailscale ? "" : "install"
      quiet: page.s.tailscale === true
      onActivated: if (!page.s.tailscale) people.install("tailscale")
    }
    Line {
      title: "sunshine"; note: "show this screen on another device"
      value: page.s.sunshine ? "installed" : ""
      button: page.s.sunshine ? "" : "install"
      quiet: page.s.sunshine === true
      onActivated: if (!page.s.sunshine) people.install("sunshine")
    }
  }
}
