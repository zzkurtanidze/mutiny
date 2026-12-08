import QtQuick

Sheet {
  id: page
  title: "keyboard"
  readonly property var s: input.s
  readonly property var o: s.o || ({})
  readonly property var mine: (s.layouts || []).map(function(l, i) { return { id: l.code + ":" + l.variant, code: l.code, variant: l.variant, label: l.label, at: i } })
  note: s.error ? s.error : mine.map(function(l) { return l.label }).join(", ")

  Group {
    title: "layouts"; note: "the first one is used when you sign in"
    Rows {
      id: layouts
      list: page.mine
      key: "id"
      delegate: Line {
        required property string k
        readonly property var d: layouts.byKey[k] || ({})
        key: k
        title: d.label || ""
        note: d.variant ? d.code + " " + d.variant : d.code || ""
        removable: page.mine.length > 1
        value: d.at === 0 ? "default" : ""
        valueColor: theme.accent
        button: d.at === 0 ? "" : "make default"
        quiet: d.at === 0
        onActivated: if (d.at !== 0) input.firstLayout(d.at)
        onRemoved: input.removeLayout(d.at)
      }
    }
    Line {
      title: "add layout…"
      opens: true
      onActivated: root.pick("add a layout", page.s.allLayouts || [], null, function(v) {
        var parts = String(v).split(":")
        input.addLayout(parts[0], parts[1] || "")
      })
    }
  }

  Group {
    title: "typing"
    Slide {
      title: "repeat speed"; note: "how fast a held key repeats"
      from: 10; to: 80; nudge: 5
      level: page.o["input:repeat_rate"] || 25
      show: function(v) { return v + " per sec" }
      valueWidth: 72
      onMoved: function(v) { input.set("input:repeat_rate", v) }
    }
    Slide {
      title: "repeat delay"; note: "how long before it starts"
      from: 150; to: 1000; step: 25
      level: page.o["input:repeat_delay"] || 600
      show: function(v) { return v + " ms" }
      valueWidth: 72
      onMoved: function(v) { input.set("input:repeat_delay", v) }
    }
    Flip {
      title: "num lock on at startup"
      on: page.o["input:numlock_by_default"] === true
      onFlipped: function(on) { input.set("input:numlock_by_default", on) }
    }
    Line { title: "input methods…"; note: "for chinese, japanese, korean and others"; opens: true; onActivated: input.inputMethods() }
  }

  Group {
    title: "shortcuts"
    Line { title: "edit shortcuts…"; note: "opens the file they are kept in"; opens: true; onActivated: input.editBindings() }
    Rows {
      id: binds
      list: page.s.bindings || []
      key: "keys"
      delegate: Fact {
        id: bind
        required property string k
        readonly property var d: binds.byKey[k] || ({})
        readonly property var caps: String(d.keys || "").toLowerCase().split(/[\s+]+/).filter(function(c) { return c !== "" })
        key: k
        title: String(d.what || "").toLowerCase()
        // each key on its own cap
        Row {
          anchors.verticalCenter: parent.verticalCenter
          spacing: 4
          Repeater {
            model: bind.caps
            Rectangle {
              required property string modelData
              width: Math.max(26, cap.implicitWidth + 14); height: 24
              radius: Math.min(6, theme.radius)
              color: Qt.alpha(theme.foreground, 0.07)
              border.color: Qt.alpha(theme.foreground, 0.12)
              Txt { id: cap; anchors.centerIn: parent; text: parent.modelData; font.pixelSize: 12; color: Qt.alpha(theme.foreground, 0.85) }
            }
          }
        }
      }
    }
  }
}
