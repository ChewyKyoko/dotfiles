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

  property bool powered: false
  property var adapter: null
  property var devices: []
  property bool discovering: false
  property string statusMessage: ""

  Process {
    id: stateProcess
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var data = JSON.parse(text)
          if (data.powered !== undefined) root.powered = data.powered
          if (data.discovering !== undefined && !scanTimer.running) root.discovering = data.discovering
          if (data.adapter) root.adapter = data.adapter
          if (Array.isArray(data.devices)) root.devices = data.devices
        } catch (e) { console.warn("BluetoothPanel: JSON parse error", e) }
      }
    }
  }

  Process { id: togglePowerProcess; onRunningChanged: if (!running) refresh() }
  Process { id: scanProcess; onRunningChanged: if (!running) refresh() }
  Process { id: deviceToggleProcess; onRunningChanged: if (!running) refresh() }
  Process { id: devicePairProcess; onRunningChanged: if (!running) refresh() }

  Timer {
    id: scanTimer
    interval: 4200
    repeat: false
    onTriggered: {
      root.discovering = false
      refresh()
    }
  }

  function notifyStatus(msg) {
    statusMessage = msg
    statusClearTimer.restart()
  }

  Timer {
    id: statusClearTimer
    interval: 3500
    repeat: false
    onTriggered: root.statusMessage = ""
  }

  function refresh() {
    if (stateProcess.running) return
    stateProcess.command = ["bash", scriptDir + "/controlpanel-bluetooth.sh", "get-state"]
    stateProcess.running = true
  }

  function togglePower() {
    root.powered = !root.powered
    togglePowerProcess.command = ["bash", scriptDir + "/controlpanel-bluetooth.sh", "bluetooth-toggle"]
    togglePowerProcess.running = true
    notifyStatus(root.powered ? "Enabling Bluetooth..." : "Disabling Bluetooth...")
  }

  function triggerScan() {
    if (!root.powered || root.discovering) return
    root.discovering = true
    notifyStatus("Scanning for Bluetooth devices...")
    scanProcess.command = ["bash", scriptDir + "/controlpanel-bluetooth.sh", "scan-trigger"]
    scanProcess.running = true
    scanTimer.restart()
  }

  function toggleDevice(dev) {
    if (!dev) return
    if (dev.connected) {
      notifyStatus("Disconnecting from " + (dev.name || dev.mac) + "...")
      deviceToggleProcess.command = ["bash", scriptDir + "/controlpanel-bluetooth.sh", "device-toggle", dev.mac]
      deviceToggleProcess.running = true
    } else if (dev.paired) {
      notifyStatus("Connecting to " + (dev.name || dev.mac) + "...")
      deviceToggleProcess.command = ["bash", scriptDir + "/controlpanel-bluetooth.sh", "device-toggle", dev.mac]
      deviceToggleProcess.running = true
    } else {
      notifyStatus("Pairing with " + (dev.name || dev.mac) + "...")
      devicePairProcess.command = ["bash", scriptDir + "/controlpanel-bluetooth.sh", "device-pair", dev.mac]
      devicePairProcess.running = true
    }
  }

  Component.onCompleted: refresh()

  ColumnLayout {
    anchors.fill: parent
    spacing: 10

    Hero {
      Layout.fillWidth: true
      icon: root.powered ? "󰂯" : "󰂲"
      iconColor: root.powered ? Theme.primary : Theme.outline
      title: (root.adapter && root.adapter.name) ? root.adapter.name : "Bluetooth"
      meta: root.powered ? (root.discovering ? "Scanning…" : root.devices.length + " devices recorded") : "Bluetooth radio is disabled"
      trailing: Component {
        ToggleSwitch {
          checked: root.powered
          onToggled: function(on) { if (on !== root.powered) root.togglePower() }
        }
      }
    }

    Separator { Layout.fillWidth: true }

    ScrollView {
      Layout.fillWidth: true
      Layout.fillHeight: true
      clip: true
      ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
      ScrollBar.vertical.policy: ScrollBar.AsNeeded

      ColumnLayout {
        width: Math.max(300, parent ? parent.width - 8 : 300)
        spacing: 6

        Rectangle {
          Layout.fillWidth: true
          implicitHeight: 46
          radius: 8
          color: scanHover ? Theme.surface_container_high : "transparent"
          visible: root.powered
          readonly property bool scanHover: scanMouse.containsMouse

          MouseArea { id: scanMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.triggerScan() }

          RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            spacing: 10

            Text { text: root.discovering ? "\u21BA" : "\uf002"; font.family: "Mononoki Nerd Font"; font.pixelSize: 16; color: root.discovering ? Theme.urgent : Theme.primary }
            Text { Layout.fillWidth: true; text: root.discovering ? "Scanning…" : "Scan for devices"; font.family: "Inter"; font.pixelSize: 15; color: Theme.on_surface }
          }
        }

        SectionHeader {
          text: "DEVICES"
          visible: root.devices.length > 0
        }

        Repeater {
          model: root.devices

          delegate: Rectangle {
            Layout.fillWidth: true
            implicitHeight: 46
            radius: 8
            color: devHover ? Theme.surface_container_high : "transparent"
            readonly property bool devHover: devMouse.containsMouse

            MouseArea { id: devMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleDevice(modelData) }

            RowLayout {
              anchors.fill: parent
              anchors.leftMargin: 12
              spacing: 10

              Text {
                text: modelData.connected ? "󰂳" : (modelData.paired ? "󰂱" : "󰂰")
                font.family: "Mononoki Nerd Font"
                font.pixelSize: 15
                color: modelData.connected ? Theme.primary : Theme.on_surface_variant
              }

              ColumnLayout { Layout.fillWidth: true; spacing: 1
                Text { text: modelData.name || modelData.mac; Layout.fillWidth: true; elide: Text.ElideRight; font.family: "Inter SemiBold"; font.pixelSize: 14; color: Theme.on_surface }
                Text {
                  text: modelData.connected ? "Connected" : (modelData.paired ? "Paired" : "Unknown")
                  font.family: "Mononoki Nerd Font"; font.pixelSize: 12; color: modelData.connected ? Theme.primary : Theme.on_surface_variant
                }
              }

              ActionButton {
                icon: "\uf011"
                urgent: modelData.connected
                onClicked: root.toggleDevice(modelData)
              }
            }
          }
        }

        Text {
          visible: root.devices.length === 0 && root.powered && !root.discovering
          Layout.leftMargin: 2
          text: "No devices recorded"
          font.family: "Inter"
          font.pixelSize: 14
          color: Theme.on_surface_variant
        }

        Text {
          visible: !root.powered
          Layout.leftMargin: 2
          text: "Bluetooth is off. Enable it to pair devices."
          font.family: "Inter"
          font.pixelSize: 14
          color: Theme.on_surface_variant
        }

        Rectangle {
          Layout.fillWidth: true
          implicitHeight: 30
          radius: 8
          color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.12)
          visible: root.statusMessage.length > 0

          Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: 10
            text: "✓  " + root.statusMessage
            font.family: "Mononoki Nerd Font"
            font.pixelSize: 13
            color: Theme.primary
          }
        }
      }
    }
  }
}
