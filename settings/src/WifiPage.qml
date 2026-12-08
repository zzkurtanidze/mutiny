import QtQuick

Sheet {
  id: page
  title: "wi-fi"
  readonly property var s: network.s
  readonly property var cur: s.current || ({})
  note: s.error ? s.error : !s.wifi ? "off" : cur.ssid ? "connected to " + cur.ssid : "not connected"

  function join(n) {
    if (n.saved || !n.secure) { network.join(n.ssid, "", false); return }
    root.ask("password for " + n.ssid, { secret: true }, function(text) { network.join(n.ssid, text, false) })
  }
  function bars(signal) { return signal >= 75 ? root.ic.wifi4 : signal >= 50 ? root.ic.wifi3 : signal >= 25 ? root.ic.wifi2 : root.ic.wifi1 }

  Group {
    Flip { title: "wi-fi"; on: page.s.wifi === true; faded: !!page.s.error; onFlipped: function(on) { network.setWifi(on) } }
    Flip { title: "airplane mode"; note: "turns off wi-fi and bluetooth"; on: page.s.airplane === true; onFlipped: function(on) { network.setAirplane(on) } }
  }

  Group {
    title: "connected network"
    when: !!page.cur.ssid
    Line {
      key: "current network"
      icon: page.bars(page.cur.signal || 0)
      iconColor: theme.accent
      title: page.cur.ssid || ""
      note: (page.cur.signal || 0) + "%" + (page.cur.band ? "  ·  " + page.cur.band + " ghz" : "") + (page.cur.rate ? "  ·  " + String(page.cur.rate).toLowerCase() : "")
      button: "disconnect"
      onActivated: network.leave()
    }
    Fact { visible: !!page.cur.ip4; title: "ip address"; value: page.cur.ip4 || "" }
    Choice {
      visible: !!page.s.band && page.s.band.options.length > 2
      title: "band"; note: "which frequency to use"
      options: page.s.band ? page.s.band.options.map(function(b) { return { value: b, label: b === "auto" ? "auto" : b + " ghz" } }) : []
      current: page.s.band ? page.s.band.selected || "auto" : "auto"
      onChosen: function(v) { network.setBand(v) }
    }
    Line {
      visible: !!page.cur.uuid && !!page.cur.secure
      title: "password"
      readonly property bool open: page.s.passwordFor === page.cur.uuid && !!page.s.password
      value: open ? page.s.password : "••••••••"
      valueColor: open ? theme.foreground : theme.dim
      button: open ? "copy" : "show"
      onActivated: open ? app.copy(page.s.password) : network.reveal(page.cur.uuid)
    }
    Line {
      visible: !!page.cur.uuid
      title: "forget this network"; note: "removes its saved password"
      button: "forget"; danger: true
      onActivated: root.confirm("forget " + page.cur.ssid + "?", function() { network.forget(page.cur.uuid) })
    }
  }

  Group {
    title: "available networks"
    when: page.s.wifi === true
    Rows {
      id: nets
      list: page.s.wifi ? (page.s.networks || []).filter(function(n) { return !n.active }) : []
      key: "ssid"
      delegate: Line {
        required property string k
        readonly property var d: nets.byKey[k] || ({})
        key: k
        icon: page.bars(d.signal || 0)
        title: d.ssid || ""
        note: d.saved ? "saved" : d.secure ? "" : "open"
        value: page.s.joining === d.ssid ? "connecting…" : selected || hovered ? "connect" : ""
        valueColor: theme.accent
        mark: d.secure ? root.ic.lock : ""
        onActivated: page.join(d)
      }
    }
    Line {
      visible: !(page.s.networks || []).length
      selectable: false; faded: true
      title: "searching for networks…"
    }
    Line {
      title: "hidden network…"; note: "connect to one that doesn't show its name"
      opens: true
      onActivated: root.ask("network name", {}, function(name) {
        root.ask("password for " + name, { secret: true, optional: true, hint: "leave empty if it has none" }, function(text) { network.join(name, text, true) })
      })
    }
  }

  Group {
    title: "saved networks"
    Rows {
      id: saved
      list: page.s.saved || []
      key: "uuid"
      delegate: Flip {
        required property string k
        readonly property var d: saved.byKey[k] || ({})
        key: k
        removable: true
        title: d.name || ""
        note: "connect automatically"
        on: d.auto === true
        onFlipped: function(on) { network.setAuto(d.uuid, on) }
        onRemoved: root.confirm("forget " + d.name + "?", function() { network.forget(d.uuid) })
      }
    }
  }
}
