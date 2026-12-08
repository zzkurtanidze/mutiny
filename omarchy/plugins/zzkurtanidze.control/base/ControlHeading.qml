import QtQuick
import qs.Commons
import qs.Commons as Commons

Text {
  property color foreground: Commons.Color.foreground
  property string fontFamily: Style.font.family
  textFormat: Text.PlainText
  color: Util.alpha(foreground, 0.5)
  font.family: fontFamily
  font.pixelSize: Style.space(12)
  font.capitalization: Font.AllLowercase
  leftPadding: Style.space(11)
  topPadding: Style.space(4)
  bottomPadding: Style.space(4)
}
