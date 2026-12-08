import QtQuick
import QtMultimedia

Item {
  id: player
  property url source
  readonly property real progress: media.duration > 0 ? media.position / media.duration : 0
  function seek(seconds) { media.position = Math.max(0, Math.min(media.duration, media.position + seconds * 1000)) }
  MediaPlayer { id: media; source: player.source; audioOutput: AudioOutput {} videoOutput: out; Component.onCompleted: play() }
  VideoOutput { id: out; anchors.fill: parent; anchors.bottomMargin: 14 }
  Rectangle {
    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
    height: 4; radius: 2; color: Qt.alpha(theme.foreground, 0.12)
    Rectangle { width: parent.width * player.progress; height: 4; radius: 2; color: theme.accent }
  }
}
