import qs.Commons
import qs.Commons as Commons
import qs.Ui

PanelActionButton {
  fontSize: Style.space(16)
  size: Style.space(28)
  radius: Style.space(8)
  color: Util.alpha(Commons.Color.accent, _hot ? 0.18 : 0)
  borderSpec: Border.none()
}
