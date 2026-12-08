// Stands in for Omarchy's Panel: the same lifecycle, but "open" means this page shows in
// control. Its icon stays in the bar.
import QtQuick
import qs.Commons as Commons
import qs.Ui

Panel {
  id: page
  property var control: null
  property string pageName: ""

  function low(key, fallback) { return String(Commons.I18n.t(key, fallback)).toLowerCase() }

  function open() { if (control) control.showPage(pageName) }
  function close() { controller.hide() }
  function toggle() { opened ? close() : open() }
  function switchPanel(direction) { return control ? control.nextPage(direction) : false }
  function barClicked() { if (control) control.toggle() }
  // Closes all of control, for things that open a window of their own.
  function leave() { if (control) control.close() }
  // The same page on the other monitors.
  function siblings() { return control ? control.siblingPages(pageName) : [] }
}
