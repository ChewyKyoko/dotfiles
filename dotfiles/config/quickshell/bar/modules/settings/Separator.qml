import QtQuick
import qs.theme

// Monochrome 1px divider using Theme.outline_variant token.
Rectangle {
  id: root

  implicitWidth: 100
  implicitHeight: 1
  height: 1
  color: Theme.outline_variant
  opacity: 0.6
}
