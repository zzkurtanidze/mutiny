import QtQuick

// Something to read. Enter copies it.
Line {
  quiet: true
  valueColor: Qt.alpha(theme.foreground, 0.78)
  onActivated: if (value) app.copy(value)
}
