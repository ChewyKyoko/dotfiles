import QtQuick
import qs.theme

// Material 3 section label: sentence case, medium Roboto, subtle secondary tone.
Text {
  id: root

  textFormat: Text.PlainText
  color: Theme.on_surface_variant
  font.family: "Roboto"
  font.pixelSize: 14
  font.weight: Font.Medium
  font.letterSpacing: 0.2
  topPadding: Math.ceil(font.pixelSize * 0.15)
}
