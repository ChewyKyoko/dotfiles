import QtQuick
import qs.theme

// Omarchy PanelSeparator adapted: 1px divider, foreground at low alpha.
Rectangle {
  id: root

  implicitWidth: 100
  implicitHeight: 1
  height: 1
  color: Qt.rgba(Theme.on_surface.r, Theme.on_surface.g, Theme.on_surface.b, 0.12)
}
