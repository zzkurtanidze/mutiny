import QtQuick

Sheet {
  id: page
  title: "privacy & security"
  readonly property var s: privacy.s
  readonly property var listening: s.recording || []
  note: listening.length ? "the microphone is in use" : ""

  Group {
    title: "screen lock"
    Choice {
      title: "lock screen after"
      options: root.spans(power.s.lock || 0)
      current: power.s.lock || 0
      onChosen: function(v) { power.setLock(v) }
    }
    Line { title: "lock the screen now"; button: "lock"; onActivated: privacy.lockNow() }
  }

  Group {
    title: "signing in"
    Line { title: "set up fingerprint…"; note: "for the lock screen and system changes"; opens: true; onActivated: privacy.setup("fingerprint") }
    Line { title: "remove fingerprint…"; opens: true; onActivated: privacy.setup("fingerprint-off") }
    Line { title: "set up security key…"; note: "a usb key you touch instead of typing"; opens: true; onActivated: privacy.setup("fido2") }
    Line { title: "remove security key…"; opens: true; onActivated: privacy.setup("fido2-off") }
  }

  Group {
    title: "protection"
    Flip {
      title: "firewall"; note: "asks for your password"
      on: page.s.firewall === true
      faded: page.s.firewallAvailable === false
      onFlipped: function(on) { privacy.setFirewall(on) }
    }
    Fact {
      title: "disk encryption"
      value: page.s.encrypted ? "on" : "off"
      valueColor: page.s.encrypted ? theme.accent : Qt.alpha(theme.foreground, 0.62)
    }
    Line { visible: page.s.encrypted === true; title: "change disk password…"; opens: true; onActivated: privacy.setup("drive") }
  }

  Group {
    title: "in use right now"
    Fact {
      icon: root.ic.microphone
      iconColor: page.listening.length ? theme.accent : Qt.alpha(theme.foreground, 0.7)
      title: "microphone"
      value: page.listening.length ? "used by " + page.listening.join(", ").toLowerCase() : "not in use"
      valueColor: page.listening.length ? theme.accent : Qt.alpha(theme.foreground, 0.62)
    }
  }

  Group {
    title: "history"
    Line {
      title: "clipboard history"
      value: (page.s.clipboard || 0) === 0 ? "empty" : page.s.clipboard + (page.s.clipboard === 1 ? " item" : " items")
      button: page.s.clipboard > 0 ? "clear" : ""
      quiet: !(page.s.clipboard > 0)
      onActivated: if (page.s.clipboard > 0) root.confirm("clear everything that was copied?", function() { privacy.clearClipboard() })
    }
    Line {
      title: "recent files"; note: "the list apps show of files opened lately"
      value: page.s.recent ? "" : "empty"
      button: page.s.recent ? "clear" : ""
      quiet: !page.s.recent
      onActivated: if (page.s.recent) root.confirm("clear the list of recently opened files?", function() { privacy.clearRecent() })
    }
    Line {
      title: "trash"
      value: (page.s.trash || 0) === 0 ? "empty" : page.s.trash + (page.s.trash === 1 ? " item" : " items")
      button: page.s.trash > 0 ? "empty trash" : ""
      danger: true
      quiet: !(page.s.trash > 0)
      onActivated: if (page.s.trash > 0) root.confirm("delete everything in the trash for good?", function() { privacy.emptyTrash() })
    }
  }
}
