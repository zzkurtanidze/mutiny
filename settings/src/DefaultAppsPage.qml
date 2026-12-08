import QtQuick

Sheet {
  id: page
  title: "default apps"
  readonly property var s: apps.s
  note: "which app opens what"

  Group {
    title: "open with"
    Rows {
      id: kinds
      list: page.s.kinds || []
      key: "key"
      delegate: Choice {
        required property string k
        readonly property var d: kinds.byKey[k] || ({})
        key: k
        title: d.label || ""
        asList: true
        options: (d.options || []).map(function(o) { return { value: o.value, label: String(o.label).toLowerCase() } })
        current: d.current
        fallback: d.name ? String(d.name).toLowerCase() : "none"
        faded: !(d.options || []).length
        onChosen: function(v) { apps.setDefault(k, v) }
      }
    }
  }

  Group {
    title: "tools"
    Choice {
      title: "terminal"
      asList: true
      options: page.s.terminals || []
      current: page.s.terminal
      fallback: page.s.terminal || ""
      onChosen: function(v) { apps.setTerminal(v) }
    }
    Choice {
      title: "text editor"; note: "for code and text files"
      asList: true
      options: (page.s.editors || []).map(function(e) { return { value: e, label: e.replace("_", " ") } })
      current: page.s.editor
      fallback: page.s.editor || ""
      onChosen: function(v) { apps.setEditor(v) }
    }
  }

  Group {
    title: "install and remove"
    Line { title: "install an app…"; opens: true; onActivated: apps.install() }
    Line { title: "remove an app…"; opens: true; onActivated: apps.remove() }
  }
}
