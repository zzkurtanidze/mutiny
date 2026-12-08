import QtQuick
import qs.Commons
import qs.Commons as Commons

Item {
  property color foreground: Commons.Color.foreground
  width: parent ? parent.width : 0
  implicitHeight: 1
  height: 1
  Rectangle { x: Style.space(11); width: parent.width - 2 * x; height: 1; color: Util.alpha(parent.foreground, 0.09) }
}
