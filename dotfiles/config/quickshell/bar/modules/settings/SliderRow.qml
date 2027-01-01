import QtQuick
import qs.theme

// Material 3 slider: pill track with active fill and vertical handle bar / knob.
// Strictly monochrome Theme tokens. Left-drag moves; right-click is secondary.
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
  readonly property int handleWidth: dragging ? 2 : 4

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
    anchors.leftMargin: 4
    anchors.rightMargin: 4
    height: 12
    radius: 6
    color: Theme.surface_container_highest

    // Active fill
    Rectangle {
      anchors.left: parent.left
      anchors.top: parent.top
      anchors.bottom: parent.bottom
      width: Math.max(0, parent.width * root.progress - 4)
      topLeftRadius: 6
      bottomLeftRadius: 6
      topRightRadius: 2
      bottomRightRadius: 2
      color: Theme.primary
    }

    // End stop dot
    Rectangle {
      anchors.right: parent.right
      anchors.rightMargin: 4
      anchors.verticalCenter: parent.verticalCenter
      width: 4
      height: 4
      radius: 2
      color: Theme.on_surface_variant
      visible: root.progress < 0.96
    }
  }

  // M3 Expressive vertical handle
  Rectangle {
    anchors.verticalCenter: parent.verticalCenter
    x: track.x + track.width * root.progress - width / 2
    width: root.handleWidth
    height: root.dragging ? 26 : 22
    radius: width / 2
    color: Theme.primary

    Behavior on width { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }
    Behavior on height { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }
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
