// A row: only the one under the cursor is lit, as in the list.
import qs.Commons
import qs.Ui

CursorSurface {
  radius: Style.space(9)
  color: Util.alpha(accent, hasCursor ? 0.14 : 0)
  borderSpec: Border.none()
}
