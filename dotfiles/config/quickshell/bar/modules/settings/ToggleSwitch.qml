import QtQuick
import qs.theme

// Material 3 Expressive toggle switch: 52x32dp track, morphing thumb
// (20dp unchecked with icons, 16dp without, 24dp checked, 28dp pressed),
// optional Material Symbols
// check/close icon inside thumb, strictly monochrome Theme tokens.
Item {
  id: root

  property bool checked: false
  property bool enabled: true
  property bool showIcons: true

  signal toggled(bool on)

  implicitWidth: 56
  implicitHeight: 34
  width: implicitWidth
  height: implicitHeight
  opacity: enabled ? 1.0 : 0.38

  // M3 state layer halo around the thumb
  Rectangle {
    id: stateLayer
    width: 44
    height: 44
    radius: 22
    anchors.verticalCenter: track.verticalCenter
    x: thumb.x + thumb.width / 2 - width / 2
    color: root.checked ? Theme.primary : Theme.on_surface
    opacity: !root.enabled ? 0.0 : (mouse.pressed ? 0.14 : (mouse.containsMouse ? 0.08 : 0.0))

    Behavior on opacity {
      NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
    }
  }

  Rectangle {
    id: track
    anchors.fill: parent
    radius: height / 2
    color: root.checked ? Theme.primary : Theme.surface_container_highest
    border.color: root.checked ? Theme.primary : Theme.outline
    border.width: root.checked ? 0 : 2

    Behavior on color {
      ColorAnimation { duration: 160; easing.type: Easing.OutCubic }
    }
    Behavior on border.color {
      ColorAnimation { duration: 160; easing.type: Easing.OutCubic }
    }
  }

  Rectangle {
    id: thumb
    readonly property real targetSize: (mouse.pressed && root.enabled) ? 28 : ((root.checked || root.showIcons) ? (root.checked ? 24 : 20) : 16)
    width: targetSize
    height: targetSize
    radius: height / 2
    anchors.verticalCenter: track.verticalCenter
    x: root.checked
      ? track.width - width - (mouse.pressed ? 2 : 4)
      : (mouse.pressed ? 2 : (root.showIcons ? 6 : 8))
    color: root.checked ? Theme.on_primary : Theme.outline

    Behavior on width {
      NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
    }
    Behavior on height {
      NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
    }
    Behavior on x {
      NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
    }
    Behavior on color {
      ColorAnimation { duration: 160; easing.type: Easing.OutCubic }
    }

    Text {
      anchors.centerIn: parent
      visible: root.showIcons
      text: root.checked ? "check" : "close"
      font.family: "Material Symbols Rounded"
      font.pixelSize: 14
      color: root.checked ? Theme.primary : Theme.surface_container_highest
      opacity: root.checked ? 1.0 : 0.9
    }
  }

  MouseArea {
    id: mouse
    anchors.fill: parent
    anchors.margins: -4
    hoverEnabled: true
    enabled: root.enabled
    cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
    onClicked: root.toggled(!root.checked)
  }
}
