import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.theme
import qs.bar.modules.settings

Item {
  id: root

  readonly property string scriptDir: Quickshell.shellPath("scripts")

  property int brightness: 100
  property string deviceName: ""
  property bool devicePresent: false

  Process {
    id: stateProcess
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var data = JSON.parse(text)
          if (data.percent !== undefined && data.percent !== null) root.brightness = Math.max(0, Math.min(100, Number(data.percent)))
          if (data.device) root.deviceName = String(data.device)
          root.devicePresent = data.present === true
        } catch (e) { console.warn("DisplaysPanel: JSON parse error", e) }
      }
    }
  }

  Process {
    id: setProcess
    onRunningChanged: {
      if (!running) {
        stateProcess.command = ["bash", scriptDir + "/controlpanel-display.sh", "get-state"]
        stateProcess.running = true
      }
    }
  }

  function refresh() {
    if (stateProcess.running) return
    stateProcess.command = ["bash", scriptDir + "/controlpanel-display.sh", "get-state"]
    stateProcess.running = true
  }

  function setBrightness(val) {
    root.brightness = Math.max(5, Math.min(100, Math.round(val)))
    setProcess.command = ["bash", scriptDir + "/controlpanel-display.sh", "set", String(root.brightness)]
    setProcess.running = true
  }

  function adjustBrightness(delta) {
    setBrightness(root.brightness + delta)
  }

  Component.onCompleted: refresh()

  ColumnLayout {
    anchors.fill: parent
    spacing: 12

    Hero {
      Layout.fillWidth: true
      icon: "󰍹"
      iconColor: root.devicePresent ? Theme.primary : Theme.outline
      title: root.deviceName.length > 0 ? root.deviceName : "Display"
      meta: "Brightness: " + root.brightness + "%"
    }

    Separator { Layout.fillWidth: true }

    SectionHeader {
      text: "BRIGHTNESS"
      visible: root.devicePresent
    }

    RowLayout {
      Layout.fillWidth: true
      spacing: 8
      visible: root.devicePresent

      ActionButton {
        icon: "\uf053"
        onClicked: root.adjustBrightness(-5)
      }

      SliderRow {
        Layout.fillWidth: true
        minimum: 5
        maximum: 100
        step: 1
        integer: true
        value: root.brightness
        onMoved: function(v) { root.brightness = Math.round(v) }
        onReleased: function(v) { root.setBrightness(v) }
      }

      ActionButton {
        icon: "\uf054"
        onClicked: root.adjustBrightness(5)
      }
    }

    Text {
      visible: !root.devicePresent
      text: "No brightness control available (external display or laptop lid closed?)"
      font.family: "Inter"
      font.pixelSize: 13
      color: Theme.on_surface_variant
    }
  }
}
