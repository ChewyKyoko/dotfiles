import QtQuick
import QtQuick.Layouts
import qs.theme

// Omarchy PanelSlider adapted: square track/fill/knob (sharp corners per
// local style). Left-drag moves; right-click is a secondary action.
Item {
  id: root

  property real value: 0
  property real minimum: 0
  property real maximum: 1
  property real step: 0.05
  property bool integer: false
  property bool dragging: false
  property real liveValue: value

  signal moved(real v)
  signal released(real v)
  signal rightClicked()

  implicitWidth: 200
  implicitHeight: 32

  readonly property real range: Math.max(0.0001, maximum - minimum)
  readonly property real progress: Math.max(0, Math.min(1, (liveValue - minimum) / range))
  readonly property int knobSize: 16

  onValueChanged: if (!dragging) liveValue = value

  function coerced() {
    return integer ? Math.round(liveValue) : liveValue
  }

  function valueAtX(x) {
    var t = track
    var frac = Math.max(0, Math.min(1, (x - t.x) / Math.max(1, t.width)))
    var v = minimum + frac * range
    if (step > 0) {
      var steps = Math.round((v - minimum) / step)
      v = minimum + steps * step
    }
    return Math.max(minimum, Math.min(maximum, v))
  }

  Rectangle {
    id: track
    anchors.verticalCenter: parent.verticalCenter
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.leftMargin: root.knobSize / 2
    anchors.rightMargin: root.knobSize / 2
    height: 6
    radius: 3
    color: Theme.surface_container_high

    Rectangle {
      width: parent.width * root.progress
      height: parent.height
      radius: 2
      color: Theme.primary
    }
  }

  Rectangle {
    anchors.verticalCenter: parent.verticalCenter
    x: track.x + track.width * root.progress - width / 2
    implicitWidth: root.knobSize
    implicitHeight: root.knobSize
    width: root.knobSize
    height: root.knobSize
    radius: root.knobSize / 2
    color: Theme.primary
    border.width: 2
    border.color: Theme.surface_container
  }

  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.SizeHorCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton

    onPressed: function(mouse) {
      if (mouse.button === Qt.RightButton) {
        root.rightClicked()
        return
      }
      root.dragging = true
      root.liveValue = root.valueAtX(mouse.x)
      root.moved(root.coerced())
    }
    onPositionChanged: function(mouse) {
      if (!root.dragging)
        return
      root.liveValue = root.valueAtX(mouse.x)
      root.moved(root.coerced())
    }
    onReleased: function(mouse) {
      if (!root.dragging)
        return
      root.dragging = false
      root.released(root.coerced())
    }
    onCanceled: root.dragging = false
  }
}
