import QtQuick
import qs.theme
import qs.bar.widgets

// Material 3 icon button: circular state layer + optional ripple +
// Material Symbols Rounded glyph (or Nerd Font glyph when fontFamily overridden).
Rectangle {
  id: root

  property string icon: ""
  property string fontFamily: "Material Symbols Rounded"
  property real iconSize: 18
  property bool urgent: false
  property bool selected: false
  property bool enabled: true
  property int size: 32
  property bool spinning: false

  signal clicked()

  implicitWidth: size
  implicitHeight: size
  width: size
  height: size
  radius: size / 2
  color: {
    if (selected)
      return Theme.primary;
    if (!enabled)
      return "transparent";
    if (mouse.pressed)
      return Theme.surface_container_highest;
    if (mouse.containsMouse)
      return Theme.surface_container_high;
    return "transparent";
  }
  opacity: enabled ? 1.0 : 0.38
  scale: mouse.pressed && enabled ? 0.94 : 1.0

  Behavior on color { ColorAnimation { duration: 140; easing.type: Easing.OutCubic } }
  Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

  Ripple {
    id: ripple
    cornerRadius: root.radius
    rippleColor: root.selected ? Theme.on_primary : Theme.on_surface
  }

  Text {
    id: glyph
    anchors.centerIn: parent
    text: root.icon
    font.family: root.fontFamily
    font.pixelSize: root.iconSize
    color: {
      if (root.selected)
        return Theme.on_primary;
      if (root.urgent && mouse.containsMouse && root.enabled)
        return Theme.on_surface;
      return Theme.on_surface_variant;
    }

    RotationAnimation on rotation {
      from: 0
      to: 360
      duration: 900
      loops: Animation.Infinite
      running: root.spinning
    }
    Connections {
      target: root
      function onSpinningChanged() {
        if (!root.spinning)
          glyph.rotation = 0;
      }
    }
  }

  MouseArea {
    id: mouse
    anchors.fill: parent
    hoverEnabled: true
    enabled: root.enabled
    cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
    onPressed: m => ripple.trigger(m.x, m.y)
    onClicked: root.clicked()
  }
}
