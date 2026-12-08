import QtQuick
import qs.Commons
import qs.Ui

TextField {
  id: field
  leftPadding: Style.space(11)
  rightPadding: Style.space(11)
  background: Rectangle {
    radius: Style.space(9)
    color: Util.alpha(field.foreground, 0.07)
    border.width: 1
    border.color: Util.alpha(field.accent, field.activeFocus ? 0.45 : 0)
  }
}
