import QtQuick
import QtQuick.Layouts
import qs.theme

// Square toggle switch: track + sliding knob, sharp corners to match the
// panel style.
Rectangle {
  id: root

  property bool checked: false

  signal toggled(bool on)

  implicitWidth: 40
  implicitHeight: 20
  width: 40
  height: 20
  radius: 10
  color: checked ? Theme.primary_container : Theme.surface_container_high
  border.color: checked ? Theme.primary : Theme.outline_variant
  border.width: 1

  Rectangle {
    anchors.verticalCenter: parent.verticalCenter
    x: root.checked ? parent.width - width - 3 : 3
    width: 14
    height: 14
    radius: 7
    color: root.checked ? Theme.primary : Theme.on_surface_variant

    Behavior on x {
      NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
    }
  }

  MouseArea {
    anchors.fill: parent
    cursorShape: Qt.PointingHandCursor
    onClicked: {
      root.checked = !root.checked
      root.toggled(root.checked)
    }
  }
}
