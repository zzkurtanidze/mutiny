import QtQuick

Sheet {
  id: page
  title: "bluetooth"
  readonly property var s: bluetooth.s
  readonly property var mine: s.devices || []
  readonly property var near: s.nearby || []
  note: {
    if (s.error) return s.error
    if (s.available === false) return "this computer has no bluetooth"
    if (!s.on) return "off"
    var names = page.mine.filter(function(d) { return d.connected }).map(function(d) { return d.name })
    return names.length ? "connected to " + names.join(", ") : "on"
  }

  function sign(kind) {
    var k = String(kind || "")
    return k.indexOf("audio") >= 0 ? root.ic.headphones : k.indexOf("keyboard") >= 0 ? root.ic.keyboard : k.indexOf("mouse") >= 0 ? root.ic.mouse
         : k.indexOf("phone") >= 0 ? root.ic.phone : k.indexOf("gaming") >= 0 ? root.ic.gamepad : root.ic.bluetooth
  }

  Group {
    Flip { title: "bluetooth"; on: page.s.on === true; faded: page.s.available === false; onFlipped: function(on) { bluetooth.setOn(on) } }
    Flip {
      visible: page.s.on === true
      title: "visible to other devices"; note: page.s.name ? "as " + page.s.name : ""
      on: page.s.discoverable === true
      onFlipped: function(on) { bluetooth.setDiscoverable(on) }
    }
  }

  Group {
    title: "my devices"
    when: page.s.on === true
    Rows {
      id: mineRows
      list: page.s.on ? page.mine : []
      key: "address"
      delegate: Line {
        required property string k
        readonly property var d: mineRows.byKey[k] || ({})
        key: k
        removable: true
        icon: page.sign(d.kind)
        iconColor: d.connected ? theme.accent : Qt.alpha(theme.foreground, 0.7)
        title: d.name || ""
        note: (d.connected ? "connected" : "not connected") + (d.battery >= 0 ? "  ·  " + d.battery + "% battery" : "")
        button: page.s.busy === d.address ? "…" : d.connected ? "disconnect" : "connect"
        onActivated: bluetooth.device(d.connected ? "disconnect" : "connect", d.address)
        onRemoved: root.confirm("forget " + d.name + "?", function() { bluetooth.device("forget", d.address) })
      }
    }
  }

  Group {
    title: "nearby devices"; note: page.s.scanning ? "searching…" : ""
    when: page.s.on === true
    Rows {
      id: nearRows
      list: page.s.on ? page.near : []
      key: "address"
      delegate: Line {
        required property string k
        readonly property var d: nearRows.byKey[k] || ({})
        key: k
        icon: root.ic.bluetooth
        title: d.name || ""
        button: page.s.busy === d.address ? "pairing…" : "pair"
        onActivated: bluetooth.device("pair", d.address)
      }
    }
    Line {
      visible: !page.near.length
      selectable: false; faded: true
      title: "put a device in pairing mode and it will show up here"
    }
  }
}
