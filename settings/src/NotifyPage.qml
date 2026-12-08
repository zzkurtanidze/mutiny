import QtQuick

Sheet {
  id: page
  title: "notifications"
  readonly property var s: privacy.s
  note: s.quiet ? "do not disturb is on" : ""

  Group {
    Flip {
      title: "do not disturb"; note: "hides notifications until you turn it off"
      on: page.s.quiet === true
      faded: page.s.quietAvailable === false
      onFlipped: function(on) { privacy.setQuiet(on) }
    }
    Flip {
      title: "app crash alerts"; note: "tells you when an app has crashed"
      on: page.s.crashReports === true
      onFlipped: function(on) { privacy.setCrashReports(on) }
    }
  }

  Group {
    title: "history"
    Line { title: "earlier notifications"; button: "show"; onActivated: privacy.notifications("showHistory") }
    Line { title: "notifications on screen"; button: "dismiss all"; onActivated: privacy.notifications("dismissAll") }
    Line { title: "test notification"; note: "to see how one looks"; button: "send"; onActivated: privacy.testNotification() }
  }
}
