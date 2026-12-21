import QtQuick
import qs.theme

// Small dim section label: sentence case, semibold, no shouting.
Text {
  id: root

  textFormat: Text.PlainText
  color: Theme.on_surface_variant
  font.family: "Inter SemiBold"
  font.pixelSize: 13
  // Reserve glyph overshoot so headers at the top of a clipping list
  // don't lose their tops.
  topPadding: Math.ceil(font.pixelSize * 0.15)
}
