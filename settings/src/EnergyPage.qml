import QtQuick

Sheet {
  id: page
  title: "power"
  readonly property var s: power.s
  readonly property var b: s.battery || ({})
  note: b.present ? "battery " + b.percent + "%" + (b.state ? ", " + b.state : "") : "no battery"

  function modes() {
    return (s.profiles || []).map(function(p) { return { value: p, label: p === "power-saver" ? "power saver" : p } })
  }

  Group {
    title: "battery"
    when: page.b.present === true
    Fact {
      icon: root.ic.battery
      iconColor: theme.accent
      title: "battery level"
      value: page.b.percent + "%" + (page.b.time ? "  ·  " + page.b.time + (page.b.state === "charging" ? " until full" : " left") : "")
      // how full it is, to see without reading the number
      Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: 110; height: 6; radius: 3
        color: Qt.alpha(theme.foreground, 0.14)
        Rectangle {
          width: Math.max(6, parent.width * Math.max(0, Math.min(100, page.b.percent || 0)) / 100); height: 6; radius: 3
          color: (page.b.percent || 0) <= 15 && page.b.state !== "charging" ? theme.red : theme.accent
        }
      }
    }
    Fact {
      visible: page.b.health !== undefined
      title: "battery health"; note: "what it still holds compared to new"
      value: page.b.health + "%" + (page.b.cycles ? "  ·  " + page.b.cycles + " cycles" : "")
    }
    Fact {
      visible: page.b.rate > 0
      title: page.b.state === "charging" ? "charging at" : "power use"
      value: Number(page.b.rate || 0).toFixed(1) + " w"
    }
  }

  Group {
    title: "power mode"; note: page.s.profile ? "now: " + (page.s.profile === "power-saver" ? "power saver" : page.s.profile) : ""
    when: (page.s.profiles || []).length > 0
    Choice {
      visible: page.b.present === true
      title: "on battery"
      options: page.modes()
      current: page.s.profileBattery
      onChosen: function(v) { power.setProfile("battery", v) }
    }
    Choice {
      title: "plugged in"
      options: page.modes()
      current: page.s.profileAc
      onChosen: function(v) { power.setProfile("ac", v) }
    }
  }

  Group {
    title: "when idle"
    Choice {
      title: "lock screen after"
      options: root.spans(page.s.lock || 0)
      current: page.s.lock || 0
      faded: page.s.stayAwake === true
      onChosen: function(v) { power.setLock(v) }
    }
    Choice {
      title: "start screensaver after"
      options: root.spans(page.s.screensaver || 0)
      current: page.s.screensaver || 0
      faded: page.s.stayAwake === true
      onChosen: function(v) { power.setScreensaver(v) }
    }
    Flip {
      title: "stay awake"; note: "no lock or screensaver while this is on"
      on: page.s.stayAwake === true
      onFlipped: function(on) { power.setStayAwake(on) }
    }
    Flip {
      title: "show suspend in the system menu"
      on: page.s.suspend === true
      onFlipped: function(on) { power.setSuspend(on) }
    }
  }
}
