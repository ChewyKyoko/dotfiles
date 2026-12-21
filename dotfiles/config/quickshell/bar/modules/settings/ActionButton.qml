import QtQuick
import QtQuick.Layouts
import qs.theme

// Omarchy PanelActionButton adapted: small square icon button at a row's
// trailing edge. `urgent` tints the glyph critical on hover (destructive
// actions like disconnect).
Rectangle {
  id: root

  property string icon: ""
  property bool urgent: false
  property bool enabled: true
  property int size: 26

  signal clicked()

  implicitWidth: size
  implicitHeight: size
  radius: 6
  color: mouse.containsMouse && enabled ? Theme.surface_container_high : "transparent"
  opacity: enabled ? 1.0 : 0.35
  scale: mouse.pressed && enabled ? 0.92 : 1.0

  Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

  Text {
    anchors.centerIn: parent
    text: root.icon
    font.family: "Mononoki Nerd Font"
    font.pixelSize: 14
    color: (root.urgent && mouse.containsMouse) ? Theme.critical : Theme.on_surface_variant
  }

  MouseArea {
    id: mouse
    anchors.fill: parent
    hoverEnabled: true
    enabled: root.enabled
    cursorShape: Qt.PointingHandCursor
    onClicked: root.clicked()
  }
}
