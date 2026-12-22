import QtQuick
import Quickshell
import Quickshell.Services.UPower
import "Drain.js" as Drain

// Says so the moment the battery starts to drain, and takes the warning back
// when it charges again. Omarchy's own service still warns at 10%.
Item {
  id: root

  property var device: UPower.displayDevice
  property bool onBattery: UPower.onBattery
  property int settleMs: 5000
  // Kept in the runtime directory while the battery drains, so restarting the
  // shell does not warn a second time.
  property string marker: "mutiny-battery-draining"

  readonly property string headline: "battery is draining"
  readonly property bool draining: Drain.draining(device, UPowerDeviceState.Discharging)
  // -1 until the first reading settles: a fresh shell always puts the marker right.
  property int settled: -1

  readonly property string warnScript: 'f="${XDG_RUNTIME_DIR:-/tmp}/$1"; [ -e "$f" ] && exit 0; : > "$f"; exec omarchy-notification-send -g "$2" -u normal -t 15000 "$3" "$4"'
  readonly property string clearScript: 'f="${XDG_RUNTIME_DIR:-/tmp}/$1"; [ -e "$f" ] || exit 0; rm -f "$f"; exec omarchy-notification-dismiss "$2"'

  function warn() {
    Quickshell.execDetached(["sh", "-c", warnScript, "sh", marker, Drain.glyph(Drain.percent(device)), headline, Drain.body(device, !onBattery)])
  }

  function clear() {
    Quickshell.execDetached(["sh", "-c", clearScript, "sh", marker, headline])
  }

  // A plug going in or out makes the state flicker for a second or two; only
  // a reading that holds counts.
  Timer {
    id: settle
    interval: root.settleMs
    onTriggered: {
      var now = root.draining ? 1 : 0
      if (now === root.settled) return
      root.settled = now
      if (now) root.warn()
      else root.clear()
    }
  }

  onDrainingChanged: settle.restart()
  Component.onCompleted: settle.restart()
}
