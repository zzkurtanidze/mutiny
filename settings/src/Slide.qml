import QtQuick

// A row with a level: dragged, or nudged with h and l.
Line {
  id: slide
  property real from: 0
  property real to: 100
  property real step: 1
  property real level: 0
  property real nudge: Math.max(step, Math.round((to - from) / 20 / step) * step)
  property string unit: ""
  property var show: null
  // false: the system is only told when the hand lets go
  property bool live: true
  signal moved(real v)
  property real local: 0
  property bool waiting: false
  readonly property real shown: drag.pressed || hold.running ? local : level

  function snap(v) { return Math.max(from, Math.min(to, Math.round(v / step) * step)) }
  function send(v, last) {
    local = snap(v)
    hold.restart()
    if (!live && !last) return
    if (pace.running) { waiting = true; return }
    moved(local)
    pace.start()
  }
  adjustable: true
  pressable: false
  onAdjusted: function(by) { if (!faded) send(shown + by * nudge, true) }
  valueWidth: 56
  valueColor: Qt.alpha(theme.foreground, 0.78)
  value: show ? show(shown) : Math.round(shown) + unit
  // A drag would otherwise start a tool for every pixel.
  Timer { id: pace; interval: 45; onTriggered: if (slide.waiting) { slide.waiting = false; slide.moved(slide.local); restart() } }
  // The handle stays where it was put until the system has caught up.
  Timer { id: hold; interval: 800 }

  Item {
    width: Math.max(120, Math.min(220, slide.width * 0.3)); height: parent.height
    Rectangle {
      anchors.verticalCenter: parent.verticalCenter
      width: parent.width; height: 4; radius: 2
      color: Qt.alpha(theme.foreground, 0.14)
      Rectangle { width: knob.x + 7; height: 4; radius: 2; color: theme.accent }
    }
    Rectangle {
      id: knob
      anchors.verticalCenter: parent.verticalCenter
      width: 14; height: 14; radius: 7
      color: theme.foreground
      x: Math.max(0, Math.min(1, slide.to > slide.from ? (slide.shown - slide.from) / (slide.to - slide.from) : 0)) * (parent.width - 14)
    }
    MouseArea {
      id: drag
      anchors.fill: parent
      anchors.margins: -6
      preventStealing: true
      enabled: !slide.faded
      function at(m) { return slide.from + Math.max(0, Math.min(1, (m.x - 13) / (width - 26))) * (slide.to - slide.from) }
      onPressed: function(m) { slide.choose(); slide.send(at(m), false) }
      onPositionChanged: function(m) { if (pressed) slide.send(at(m), false) }
      onReleased: function(m) { slide.send(at(m), true) }
    }
  }
}
