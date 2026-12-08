import QtQuick

Sheet {
  id: page
  title: "language & region"
  readonly property var s: clock.s
  note: s.error || ""

  Group {
    Choice {
      title: "language"; note: "for menus and the desktop's own apps"
      asList: true
      options: page.s.languages || []
      current: page.s.language
      fallback: page.s.language || "english"
      onChosen: function(v) { clock.setLanguage(v) }
    }
    Choice {
      title: "formats"; note: "for dates, numbers and money"
      asList: true
      options: (page.s.locales || []).map(function(l) { return { value: l, label: l.replace(".UTF-8", "").replace("_", " · ") } })
      current: page.s.locale
      fallback: String(page.s.locale || "").replace(".UTF-8", "").replace("_", " · ")
      onChosen: function(v) { clock.setLocale(v) }
    }
  }

  Group {
    title: "related"
    Line { icon: root.ic.keyboard; title: "keyboard layouts"; note: "in keyboard"; opens: true; onActivated: { root.open("keyboard"); root.zone = "side" } }
    Line { icon: root.ic.clock; title: "time zone"; note: "in date & time"; opens: true; onActivated: { root.open("time"); root.zone = "side" } }
  }
}
