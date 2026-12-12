import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.utilities.controlpanel

Item {
  id: root
  anchors.fill: parent

  readonly property string scriptDir: Quickshell.shellPath("scripts")
  property var panelRoot: null
  property bool pendingRefresh: false

  Timer {
    interval: 4000
    repeat: true
    running: root.panelRoot ? root.panelRoot.panelVisible : false
    onTriggered: root.refresh()
  }
  property int brightness: 100
  property string deviceName: ""
  property bool devicePresent: false
  property string statusMessage: ""

  property bool activeFocusSection: false
  readonly property bool isContentFocused: {
    if (root.panelRoot && root.panelRoot.focusSection !== undefined) {
      return root.panelRoot.focusSection === "content"
    }
    return true
  }
  property int focusedRow: 0
  onFocusedRowChanged: ensureRowVisible(focusedRow)

  function ensureRowVisible(index) {
    if (!scrollArea || !scrollArea.contentItem) return
    var targets = [brightnessCard]
    if (index >= 0 && index < targets.length) {
      var item = targets[index]
      if (item && item.visible) {
        var flick = scrollArea.contentItem
        var pos = item.mapToItem(scrollArea, 0, 0)
        var maxScroll = Math.max(0, flick.contentHeight - flick.height)
        if (pos.y < 12) {
          flick.contentY = Math.max(0, Math.min(maxScroll, flick.contentY + pos.y - 12))
        } else if (pos.y + item.height > scrollArea.height - 12) {
          flick.contentY = Math.max(0, Math.min(maxScroll, flick.contentY + (pos.y + item.height - scrollArea.height + 12)))
        }
      }
    }
  }

  function adjustBrightness(delta) {
    var v = Math.max(5, Math.min(100, root.brightness + delta))
    setBrightness(v)
  }

  function handleMove(dx, dy) {
    if (dy !== 0) return false
    if (dx !== 0 && focusedRow === 0) {
      adjustBrightness(dx > 0 ? 5 : -5)
      return true
    }
    return false
  }

  function handleActivate() {
  }

  function handleTextKey(key) {
    if (key === "r" || key === "R") {
      refresh()
      return true
    } else if (key === "b" || key === "B") {
      focusedRow = 0
      return true
    } else if (key === "h" || key === "H") {
      return handleMove(-1, 0)
    } else if (key === "l" || key === "L") {
      return handleMove(1, 0)
    }
    return false
  }

  function refresh() {
    if (stateProcess.running) {
      root.pendingRefresh = true
      return
    }
    stateProcess.command = ["bash", scriptDir + "/controlpanel-display.sh", "get-state"]
    stateProcess.running = true
  }

  function setBrightness(val) {
    root.brightness = Math.max(5, Math.min(100, Math.round(val)))
    setProcess.command = ["bash", scriptDir + "/controlpanel-display.sh", "set", String(root.brightness)]
    setProcess.running = true
    notifyStatus("Brightness: " + root.brightness + "%")
  }

  function notifyStatus(msg) {
    statusMessage = msg
    statusClearTimer.restart()
  }

  Timer {
    id: statusClearTimer
    interval: 3000
    repeat: false
    onTriggered: root.statusMessage = ""
  }

  Component.onCompleted: refresh()

  Process {
    id: stateProcess
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var data = JSON.parse(text)
          if (data.percent !== undefined && data.percent !== null) {
            root.brightness = Math.max(0, Math.min(100, Number(data.percent)))
          }
          if (data.device) root.deviceName = String(data.device)
          root.devicePresent = data.present === true
        } catch (e) {
          console.warn("DisplaysView: JSON parse error", e)
        }
        if (root.pendingRefresh) {
          root.pendingRefresh = false
          root.refresh()
        }
      }
    }
  }

  Process {
    id: setProcess
    onRunningChanged: {
      if (!running) {
        root.refresh()
        if (panelRoot && typeof panelRoot.notifySettingChanged === "function") {
          panelRoot.notifySettingChanged()
        }
      }
    }
  }

  ScrollView {
    id: scrollArea
    anchors.fill: parent
    clip: true
    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
    ScrollBar.vertical.policy: ScrollBar.AsNeeded

    ColumnLayout {
      width: Math.max(200, scrollArea.availableWidth - 12)
      spacing: 14

      Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 32
        visible: root.statusMessage.length > 0
        radius: 6
        color: Qt.rgba(CPTheme.accent.r, CPTheme.accent.g, CPTheme.accent.b, 0.20)
        border.color: CPTheme.accent
        border.width: 1

        RowLayout {
          anchors.fill: parent
          anchors.leftMargin: 12
          anchors.rightMargin: 12

          Text {
            text: "✓  " + root.statusMessage
            font.family: CPTheme.fontFamily
            font.pixelSize: 15
            font.bold: true
            color: CPTheme.accent
          }
        }
      }

      Rectangle {
        Layout.fillWidth: true
        implicitHeight: Math.max(76, displayHeroRow.implicitHeight + 28)
        Layout.preferredHeight: implicitHeight
        color: Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.04)
        border.color: Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.08)
        border.width: 1
        radius: 8

        RowLayout {
          id: displayHeroRow
          anchors.top: parent.top
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.margins: 14
          spacing: 14

          Rectangle {
            width: 46
            height: 46
            radius: 8
            color: Qt.rgba(CPTheme.accent.r, CPTheme.accent.g, CPTheme.accent.b, 0.15)
            border.color: Qt.rgba(CPTheme.accent.r, CPTheme.accent.g, CPTheme.accent.b, 0.30)
            border.width: 1

            Text {
              anchors.centerIn: parent
              text: "󰍹"
              font.family: CPTheme.fontFamily
              font.pixelSize: 27
              color: CPTheme.accent
            }
          }

          ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            Text {
              text: "Display Brightness"
              font.family: CPTheme.fontFamily
              font.pixelSize: 20
              font.bold: true
              color: CPTheme.foreground
            }

            Text {
              Layout.fillWidth: true
              wrapMode: Text.WordWrap
              text: root.deviceName.length > 0 ? (root.deviceName + "  •  " + root.brightness + "%") : (root.brightness + "%")
              font.family: CPTheme.fontFamily
              font.pixelSize: 15
              color: CPTheme.muted
            }
          }
        }
      }

      Rectangle {
        id: brightnessCard
        visible: root.devicePresent
        Layout.fillWidth: true
        implicitHeight: Math.max(74, brightnessRowLayout.implicitHeight + 28)
        Layout.preferredHeight: implicitHeight
        radius: 8
        readonly property bool isFocused: root.isContentFocused && root.focusedRow === 0
        readonly property bool isHovered: brightnessMouse.containsMouse
        color: {
          if (isFocused) {
            return Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, isHovered ? 0.18 : 0.14)
          }
          if (isHovered) {
            return Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.08)
          }
          return Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.02)
        }
        border.color: {
          if (isFocused) return CPTheme.accent
          if (isHovered) return Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.28)
          return "transparent"
        }
        border.width: isFocused ? 2 : 1

        MouseArea {
          id: brightnessMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            if (root.panelRoot) root.panelRoot.focusSection = "content"
            root.focusedRow = 0
          }
        }

        ColumnLayout {
          id: brightnessRowLayout
          anchors.top: parent.top
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.margins: 14
          spacing: 10

          RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Text {
              text: root.brightness + "%"
              font.family: CPTheme.fontFamily
              font.pixelSize: 18
              font.bold: true
              color: CPTheme.accent
              Layout.preferredWidth: 56
            }

            CPSlider {
              Layout.fillWidth: true
              minimum: 5
              maximum: 100
              step: 1
              integer: true
              value: root.brightness
              onMoved: function(v) { root.brightness = Math.round(v) }
              onReleased: function(v) { root.setBrightness(v) }
            }
          }

          RowLayout {
            spacing: 6

            CPButton {
              text: "◀"
              implicitWidth: 32
              implicitHeight: 32
              onClicked: {
                root.focusedRow = 0
                if (root.panelRoot) root.panelRoot.focusSection = "content"
                root.adjustBrightness(-5)
              }
            }

            CPButton {
              text: "▶"
              implicitWidth: 32
              implicitHeight: 32
              onClicked: {
                root.focusedRow = 0
                if (root.panelRoot) root.panelRoot.focusSection = "content"
                root.adjustBrightness(5)
              }
            }

            Text {
              Layout.fillWidth: true
              elide: Text.ElideRight
              text: "• Use [←/→ or h/l] to adjust"
              font.family: CPTheme.fontFamily
              font.pixelSize: 14
              color: CPTheme.muted
            }
          }
        }
      }

      Item { Layout.preferredHeight: 12 }
    }
  }
}
