import QtQuick

Sheet {
  id: page
  title: "sound"
  readonly property var s: sound.s
  note: s.error ? s.error : s.muted ? "muted" : s.volume !== undefined ? "volume " + s.volume + "%" : ""

  function devices(list) {
    return (list || []).map(function(d) { return { value: d.name, label: String(d.label).toLowerCase(), note: d.available ? "" : "not plugged in" } })
  }

  Group {
    title: "output"
    Choice {
      icon: root.ic.speaker
      title: "output device"
      asList: true
      options: page.devices(page.s.outputs)
      current: page.s.output
      onChosen: function(v) { sound.setOutput(v) }
    }
    Slide {
      title: "volume"
      unit: "%"
      level: page.s.volume || 0
      faded: page.s.muted === true
      onMoved: function(v) { sound.setVolume(v) }
    }
    Flip { key: "mute output"; title: "mute"; on: page.s.muted === true; onFlipped: function(on) { sound.setMuted(on) } }
    Slide {
      visible: page.s.stereo === true
      title: "balance"
      from: -100; to: 100; step: 5
      level: page.s.balance || 0
      show: function(v) { return v === 0 ? "center" : v < 0 ? "left " + -v : "right " + v }
      onMoved: function(v) { sound.setBalance(v) }
    }
    Line { title: "test speakers"; note: "plays a sound left, then right"; button: "test"; onActivated: sound.test() }
  }

  Group {
    title: "input"
    Choice {
      icon: root.ic.microphone
      title: "input device"
      asList: true
      options: page.devices(page.s.inputs)
      current: page.s.input
      onChosen: function(v) { sound.setInput(v) }
    }
    Slide {
      key: "mic level"
      title: "input volume"
      unit: "%"
      level: page.s.micVolume || 0
      faded: page.s.micMuted === true
      onMoved: function(v) { sound.setMicVolume(v) }
    }
    Flip { key: "mute input"; title: "mute microphone"; on: page.s.micMuted === true; onFlipped: function(on) { sound.setMicMuted(on) } }
  }

  Group {
    title: "app volume"
    Rows {
      id: playing
      list: page.s.apps || []
      key: "id"
      delegate: Slide {
        required property string k
        readonly property var d: playing.byKey[k] || ({})
        key: "app " + k
        title: String(d.name || "").toLowerCase()
        note: d.muted ? "muted" : d.playing || ""
        unit: "%"
        level: d.volume || 0
        faded: d.muted === true
        onMoved: function(v) { sound.setAppVolume(d.id, v) }
        onActivated: sound.setAppMuted(d.id, !d.muted)
      }
    }
  }

  Group {
    title: "sound devices"; note: "how each one is set up"
    Rows {
      id: cards
      list: page.s.cards || []
      key: "name"
      delegate: Choice {
        required property string k
        readonly property var d: cards.byKey[k] || ({})
        key: "card " + k
        title: String(d.label || "").toLowerCase()
        options: d.profiles || []
        asList: true
        current: d.profile
        onChosen: function(v) { sound.setProfile(d.name, v) }
      }
    }
  }
}
