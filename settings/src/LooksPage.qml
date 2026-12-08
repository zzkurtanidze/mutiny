import QtQuick

Sheet {
  id: page
  title: "appearance"
  readonly property var s: desktop.s
  note: s.theme ? "theme: " + String(s.theme).toLowerCase() : ""

  // The theme's own pictures, and the one in use when it came from somewhere else.
  readonly property var pictures: {
    var all = s.backgrounds || [], now = s.background
    if (!now) return all
    for (var i = 0; i < all.length; i++) if (all[i].path === now) return all
    var file = String(now).split("/").pop()
    return [{ path: now, name: file.replace(/\.[^.]+$/, "").toLowerCase(), still: /\.(jpe?g|png|webp|bmp)$/i.test(file) }].concat(all)
  }

  Connections {
    target: app
    function onPicked(what, path) { if (what === "background") desktop.addBackground(path) }
  }

  Group {
    title: "theme"
    Choice {
      title: "theme"; note: "colors of the whole desktop"
      asList: true
      options: page.s.themes || []
      current: page.s.theme
      fallback: String(page.s.theme || "").toLowerCase()
      onChosen: function(v) { desktop.setTheme(v) }
    }
    Choice {
      title: "font"; note: "in the terminal, code and the bar"
      options: page.s.fonts || []
      current: page.s.font
      fallback: page.s.font || ""
      onChosen: function(v) { desktop.setFont(v) }
    }
    Slide {
      visible: page.s.textSize > 0
      title: "text size"
      from: 9; to: 20; nudge: 1
      live: false
      level: page.s.textSize || 12
      show: function(v) { return v + " px" }
      onMoved: function(v) { desktop.setTextSize(v) }
    }
  }

  Group {
    title: "wallpaper"
    Rows {
      id: pictureRows
      list: page.pictures
      key: "path"
      delegate: Line {
        id: picture
        required property string k
        readonly property var d: pictureRows.byKey[k] || ({})
        readonly property bool chosen: page.s.background === k
        key: k
        height: 62
        lead: 90
        title: d.name || ""
        value: chosen ? "in use" : selected || hovered ? "use" : ""
        valueColor: theme.accent
        onActivated: desktop.setBackground(k)
        Rectangle {
          parent: picture
          x: 12
          anchors.verticalCenter: parent.verticalCenter
          width: 80; height: 46
          radius: Math.min(6, theme.radius)
          color: theme.background
          border.width: picture.chosen ? 2 : 1
          border.color: picture.chosen ? theme.accent : Qt.alpha(theme.foreground, 0.12)
          Image {
            anchors { fill: parent; margins: parent.border.width }
            visible: picture.d.still === true
            source: picture.d.still ? "file://" + picture.k : ""
            sourceSize: Qt.size(160, 92)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
          }
          Txt { anchors.centerIn: parent; visible: picture.d.still !== true; text: root.ic.image; font.family: root.mono; font.pixelSize: 16; color: theme.dim }
        }
      }
    }
    Line { title: "add picture…"; note: "it is kept with this theme"; opens: true; onActivated: app.pick("choose a picture", "background") }
  }

  Group {
    title: "mouse pointer"
    Choice {
      title: "pointer style"
      asList: true
      options: (page.s.cursors || []).map(function(c) { return { value: c, label: c.toLowerCase() } })
      current: page.s.cursor
      fallback: String(page.s.cursor || "").toLowerCase()
      onChosen: function(v) { desktop.setCursor(v, page.s.cursorSize || 24) }
    }
    Slide {
      title: "pointer size"
      from: 16; to: 64; step: 4
      live: false
      level: page.s.cursorSize || 24
      show: function(v) { return v + " px" }
      onMoved: function(v) { desktop.setCursor(page.s.cursor || "default", v) }
    }
  }

  Group {
    title: "bar"
    Choice {
      key: "bar position"
      title: "position"; note: "which edge of the screen"
      options: ["top", "bottom", "left", "right"]
      current: page.s.barPosition
      onChosen: function(v) { desktop.setBar("position", v) }
    }
    Choice {
      key: "bar background"
      title: "background"
      options: [{ value: "opaque", label: "solid" }, { value: "glassy", label: "glassy" }, { value: "none", label: "none" }]
      current: page.s.barBackground
      onChosen: function(v) { desktop.setBar("background", v) }
    }
  }

  Group {
    title: "dock"
    Choice {
      key: "dock position"
      title: "position"; note: "which edge of the screen"
      options: ["top", "bottom", "left", "right"]
      current: page.s.dockPosition
      onChosen: function(v) { desktop.setDock("position", v) }
    }
    Flip {
      title: "hide automatically"; note: "shows when the pointer comes near"
      on: page.s.dockAutohide === true
      onFlipped: function(on) { desktop.setDock("autohide", on ? "on" : "off") }
    }
  }
}
