import QtQuick

Sheet {
  id: page
  title: "date & time"
  readonly property var s: clock.s
  property date now: new Date()
  note: s.error ? s.error : Qt.formatDateTime(page.now, page.s.hours24 === 0 ? "dddd d MMMM yyyy,  h:mm ap" : "dddd d MMMM yyyy,  HH:mm").toLowerCase()

  Timer { interval: 1000; repeat: true; running: page.visible; triggeredOnStart: true; onTriggered: page.now = new Date() }

  Group {
    Flip {
      title: "set time automatically"; note: page.s.synced ? "from the internet  ·  in sync" : "from the internet"
      on: page.s.automatic === true
      faded: page.s.canAutomatic === false
      onFlipped: function(on) { clock.setAutomatic(on) }
    }
    Choice {
      title: "time zone"
      options: (page.s.zones || []).map(function(z) { return { value: z, label: z.replace(/_/g, " ").toLowerCase() } })
      current: page.s.zone
      fallback: String(page.s.zone || "").replace(/_/g, " ").toLowerCase()
      onChosen: function(v) { clock.setZone(v) }
    }
    Choice {
      title: "clock format"; note: "for the clock in the bar"
      options: [{ value: 1, label: "24-hour" }, { value: 0, label: "12-hour" }]
      current: page.s.hours24
      faded: page.s.hours24 === -1
      onChosen: function(v) { clock.set24(v === 1) }
    }
  }
}
