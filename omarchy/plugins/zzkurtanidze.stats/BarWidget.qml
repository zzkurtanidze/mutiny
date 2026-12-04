// Shows CPU / memory / temperature only while one is high — click opens btop.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "zzkurtanidze.stats"

  property int cpu: -1
  property int mem: -1
  property int temp: -1

  // Quiet by default: the widget only appears while something is high,
  // and then shows just what is high.
  readonly property bool cpuHot: cpu >= 80
  readonly property bool memHot: mem >= 88
  readonly property bool tempHot: temp >= 90
  readonly property bool alert: cpuHot || memHot || tempHot

  function label() {
    var parts = []
    if (cpuHot) parts.push("󰍛 " + cpu + "%")
    if (memHot) parts.push("󰘚 " + mem + "%")
    if (tempHot) parts.push("󰔏 " + temp + "°")
    return parts.join("  ")
  }

  visible: alert

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Process {
    id: sampler
    running: true
    command: ["python3", "-I", Quickshell.env("HOME") + "/.config/omarchy/plugins/zzkurtanidze.stats/stats.py"]
    stdout: SplitParser {
      onRead: function(line) {
        var p = String(line).trim().split(" ")
        if (p.length !== 3) return
        root.cpu = parseInt(p[0], 10) || 0
        root.mem = parseInt(p[1], 10) || 0
        root.temp = parseInt(p[2], 10)
      }
    }
    onExited: restart.start()
  }
  Timer { id: restart; interval: 5000; onTriggered: sampler.running = true }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.label()
    labelVisible: true
    tooltipText: "CPU · Memory · Temperature — click for btop"
    onPressed: function(b) {
      Quickshell.execDetached(["omarchy-launch-or-focus-tui", "btop"])
    }
  }
}
