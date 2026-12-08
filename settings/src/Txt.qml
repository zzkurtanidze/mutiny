import QtQuick

// Text the way the whole app writes it.
Text {
  color: theme.foreground
  textFormat: Text.PlainText
  font.family: "Inter"
  font.pixelSize: 14
  elide: Text.ElideRight
  verticalAlignment: Text.AlignVCenter
}
