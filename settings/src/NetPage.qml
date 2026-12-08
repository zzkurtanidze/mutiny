import QtQuick

Sheet {
  id: page
  title: "network"
  readonly property var s: network.s
  readonly property var wired: s.wired || []
  // The connection in use: a cable if one is plugged in, wi-fi otherwise.
  readonly property var live: {
    for (var i = 0; i < wired.length; i++) if (wired[i].connected) return wired[i]
    return s.current && s.current.ssid ? s.current : ({})
  }
  note: s.error ? s.error : live.ip4 ? "connected" : "not connected"

  Connections {
    target: app
    function onPicked(what, path) { if (what === "vpn") network.importVpn(path) }
  }

  Group {
    title: "wired"
    Rows {
      id: cables
      list: page.wired
      key: "device"
      delegate: Fact {
        required property string k
        readonly property var d: cables.byKey[k] || ({})
        key: k
        icon: root.ic.ethernet
        iconColor: d.connected ? theme.accent : Qt.alpha(theme.foreground, 0.7)
        title: d.device || ""
        note: d.connected ? d.connection || "" : ""
        value: d.connected ? "connected" : d.state === "unavailable" ? "cable unplugged" : d.state || ""
        valueColor: d.connected ? theme.accent : Qt.alpha(theme.foreground, 0.62)
      }
    }
    Line { visible: !page.wired.length; selectable: false; faded: true; title: "no wired adapter" }
  }

  Group {
    title: "connection details"
    when: !!page.live.ip4
    Fact { title: "ip address"; value: page.live.ip4 || "" }
    Fact { visible: !!page.live.gateway; title: "router"; value: page.live.gateway || "" }
    Fact { visible: !!page.live.dns; title: "dns servers"; value: page.live.dns || "" }
    Fact { visible: !!page.live.ip6; title: "ipv6 address"; value: page.live.ip6 || "" }
    Fact { visible: !!page.live.mac; title: "mac address"; value: page.live.mac || "" }
  }

  Group {
    title: "vpn"
    Rows {
      id: vpns
      list: page.s.vpns || []
      key: "uuid"
      delegate: Flip {
        required property string k
        readonly property var d: vpns.byKey[k] || ({})
        key: k
        removable: true
        icon: root.ic.vpn
        iconColor: d.active ? theme.accent : Qt.alpha(theme.foreground, 0.7)
        title: d.name || ""
        note: d.type || ""
        on: d.active === true
        onFlipped: function(on) { network.setVpn(d.uuid, on) }
        onRemoved: root.confirm("remove " + d.name + "?", function() { network.forget(d.uuid) })
      }
    }
    Line { title: "add vpn…"; note: "from a wireguard .conf or openvpn .ovpn file"; opens: true; onActivated: app.pick("choose a vpn file", "vpn") }
  }

  Group {
    title: "dns"
    when: !!page.s.dns
    Choice {
      title: "dns server"; note: "looks up website addresses"
      options: [{ value: "DHCP", label: "automatic" }, { value: "Cloudflare", label: "cloudflare" }, { value: "Google", label: "google" }, { value: "Custom", label: "custom…" }]
      current: { var d = String(page.s.dns || "").toLowerCase(); return d === "cloudflare" ? "Cloudflare" : d === "google" ? "Google" : d === "dhcp" ? "DHCP" : "Custom" }
      onChosen: function(v) { network.setDns(v) }
    }
  }
}
