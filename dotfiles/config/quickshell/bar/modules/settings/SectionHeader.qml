import QtQuick
import qs.theme

// Omarchy PanelSectionHeader adapted: small dim bold section label.
Text {
  id: root

  textFormat: Text.PlainText
  color: Theme.on_surface_variant
  font.family: "Mononoki Nerd Font"
  font.pixelSize: 12
  font.bold: true
  font.letterSpacing: 1.5
  // Reserve glyph overshoot so headers at the top of a clipping list
  // don't lose their tops.
  topPadding: Math.ceil(font.pixelSize * 0.15)
}
