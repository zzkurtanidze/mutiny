import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Commons as Commons

ScrollBar {
  id: bar
  policy: ScrollBar.AsNeeded
  padding: 0
  background: null
  contentItem: Rectangle { implicitWidth: Style.space(3); radius: width / 2; color: Util.alpha(Commons.Color.foreground, bar.size < 1 ? 0.2 : 0) }
}
