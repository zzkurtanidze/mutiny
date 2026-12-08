import QtQuick

Sheet {
  id: page
  title: "printers"
  readonly property var s: printers.s
  readonly property var all: s.printers || []
  note: s.error ? s.error : all.length ? (all.length === 1 ? "1 printer" : all.length + " printers") : "no printers yet"

  function act(d) {
    var options = []
    if (!d.standard) options.push({ value: "default", label: "set as default" })
    options.push({ value: "test", label: "print a test page" })
    options.push({ value: "cancel", label: "cancel all waiting jobs" })
    if (d.added) options.push({ value: "remove", label: "remove this printer" })
    root.pick(d.name, options, null, function(v) {
      if (v === "default") printers.setDefault(d.name)
      else if (v === "test") printers.test(d.name)
      else if (v === "cancel") printers.cancelJobs(d.name)
      else root.confirm("remove " + d.name + "?", function() { printers.remove(d.name) })
    })
  }

  Group {
    title: "printers"
    Rows {
      id: printerRows
      list: page.all
      key: "name"
      delegate: Line {
        required property string k
        readonly property var d: printerRows.byKey[k] || ({})
        key: k
        removable: d.added === true
        icon: root.ic.printer
        iconColor: d.standard ? theme.accent : Qt.alpha(theme.foreground, 0.7)
        title: d.name || ""
        note: d.standard ? "default" : ""
        value: d.state || ""
        opens: true
        onActivated: page.act(d)
        onRemoved: if (d.added) root.confirm("remove " + d.name + "?", function() { printers.remove(d.name) })
      }
    }
    Line { visible: !page.all.length; selectable: false; faded: true; title: "printers on your network show up here by themselves" }
    Line {
      title: "add printer…"; note: "by its address"
      opens: true
      onActivated: root.ask("a name for the printer", { hint: "no spaces" }, function(name) {
        root.ask("its address", { hint: "like ipp://printer.local/ipp/print" }, function(address) { printers.add(name.trim().replace(/\s+/g, "-"), address.trim()) })
      })
    }
  }

  Group {
    title: "print queue"
    Fact { title: "jobs waiting"; value: (page.s.jobs || 0) === 0 ? "none" : page.s.jobs + (page.s.jobs === 1 ? " job" : " jobs") }
    Line { title: "advanced printer settings…"; note: "opens in the browser"; opens: true; onActivated: app.open("http://localhost:631") }
  }
}
