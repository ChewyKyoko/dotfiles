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

  property bool wifiEnabled: true
  property var activeConnection: null
  property var networks: []
  property string statusMessage: ""
  property bool isScanning: false
  property bool panelActive: false

  Process {
    id: stateProcess
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var data = JSON.parse(text)
          if (data.enabled !== undefined) root.wifiEnabled = data.enabled
          root.activeConnection = data.active
          if (Array.isArray(data.networks)) root.networks = data.networks
        } catch (e) { console.warn("NetworkPanel: JSON parse error", e) }
      }
    }
  }

  Process {
    id: toggleWifiProcess
    onRunningChanged: if (!running) refresh()
  }

  Process {
    id: rescanProcess
    onRunningChanged: {
      if (!running) {
        root.isScanning = false
        refresh()
      }
    }
  }

  Process {
    id: connectProcess
    property string ssid: ""
    property string enterprise: "no"
    property string secret: ""
    property string identity: ""
    stdinEnabled: true
    onStarted: {
      if (enterprise === "yes") write(identity + "\n" + secret + "\n")
      else write(secret + "\n")
      secret = ""
      identity = ""
    }
    stdout: StdioCollector { id: cStdout; waitForEnd: true }
    onExited: function(code) { root.refresh() }
  }

  Process {
    id: disconnectProcess
    onRunningChanged: if (!running) root.refresh()
  }

  Timer {
    interval: 6000
    repeat: true
    running: root.panelActive
    onTriggered: root.refresh()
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
    stateProcess.command = ["bash", scriptDir + "/controlpanel-network.sh", "get-state"]
    stateProcess.running = true
  }

  function rescan() {
    if (!root.wifiEnabled || root.isScanning) return
    root.isScanning = true
    notifyStatus("Scanning for Wi-Fi networks...")
    rescanProcess.command = ["bash", scriptDir + "/controlpanel-network.sh", "wifi-rescan"]
    rescanProcess.running = true
  }

  function toggleWifi() {
    root.wifiEnabled = !root.wifiEnabled
    toggleWifiProcess.command = ["bash", scriptDir + "/controlpanel-network.sh", "wifi-toggle"]
    toggleWifiProcess.running = true
    notifyStatus(root.wifiEnabled ? "Enabling Wi-Fi..." : "Disabling Wi-Fi...")
  }

  function connectTo(net) {
    if (!net) return
    if (net.inUse) {
      disconnectProcess.command = ["bash", scriptDir + "/controlpanel-network.sh", "wifi-disconnect"]
      disconnectProcess.running = true
      notifyStatus("Disconnecting from network...")
      return
    }
    var ent = net.requiresEnterprise === true
    var known = net.isKnown === true
    var cmd = ["bash", scriptDir + "/controlpanel-network.sh", "wifi-connect", net.ssid]
    if (known) cmd.push("known")
    else if (ent) cmd.push("enterprise")
    connectProcess.ssid = net.ssid
    connectProcess.enterprise = ent ? "yes" : "no"
    connectProcess.command = cmd
    connectProcess.running = true
    notifyStatus("Connecting to " + net.ssid + "...")
  }

  Component.onCompleted: refresh()

  ColumnLayout {
    anchors.fill: parent
    spacing: 10

    Hero {
      Layout.fillWidth: true
      icon: root.wifiEnabled ? "\uf1eb" : "\uf6a9"
      iconColor: root.wifiEnabled ? Theme.primary : Theme.outline
      title: root.activeConnection ? root.activeConnection.ssid : (root.wifiEnabled ? "Wi-Fi" : "Wi-Fi Off")
      meta: root.activeConnection ? (root.activeConnection.signal + "%  •  " + (root.activeConnection.frequency ? root.activeConnection.frequency + " GHz" : root.networks.length + " networks")) : (root.wifiEnabled ? root.networks.length + " networks found" : "Radio disabled")
      trailing: Component {
        ToggleSwitch {
          checked: root.wifiEnabled
          onToggled: function(on) { if (on !== root.wifiEnabled) root.toggleWifi() }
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
          visible: root.wifiEnabled
          readonly property bool scanHover: scanMouse.containsMouse

          MouseArea { id: scanMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.rescan() }

          RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            spacing: 10

            Text { text: root.isScanning ? "\u21BA" : "\uf002"; font.family: "Mononoki Nerd Font"; font.pixelSize: 16; color: root.isScanning ? Theme.urgent : Theme.primary }
            Text { Layout.fillWidth: true; text: root.isScanning ? "Scanning…" : "Scan for networks"; font.family: "Inter"; font.pixelSize: 15; color: Theme.on_surface }
          }
        }

        SectionHeader {
          text: "AVAILABLE NETWORKS"
          visible: root.networks.length > 0
        }

        Repeater {
          model: root.networks

          delegate: Rectangle {
            Layout.fillWidth: true
            implicitHeight: 46
            radius: 8
            color: netHover ? Theme.surface_container_high : "transparent"
            readonly property bool netHover: netMouse.containsMouse

            MouseArea { id: netMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.connectTo(modelData) }

            RowLayout {
              anchors.fill: parent
              anchors.leftMargin: 12
              spacing: 10

              Text {
                text: modelData.requiresPassword ? "\uf023" : "\uf09c"
                font.family: "Mononoki Nerd Font"
                font.pixelSize: 15
                color: Theme.on_surface_variant
              }

              ColumnLayout { Layout.fillWidth: true; spacing: 1
                Text { text: modelData.ssid; Layout.fillWidth: true; elide: Text.ElideRight; font.family: "Inter SemiBold"; font.pixelSize: 14; color: Theme.on_surface }
                Text {
                  text: modelData.inUse ? "Connected" : (modelData.isKnown ? "Known network" : (modelData.requiresPassword ? "Secure" : "Open"))
                  font.family: "Mononoki Nerd Font"; font.pixelSize: 12; color: modelData.inUse || modelData.isKnown ? Theme.primary : Theme.on_surface_variant
                }
              }

              Text { text: modelData.signal + "%"; font.family: "Mononoki Nerd Font"; font.pixelSize: 14; color: Theme.on_surface_variant }
            }
          }
        }

        Text {
          visible: root.networks.length === 0 && !root.isScanning
          Layout.leftMargin: 2
          text: "No networks found"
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
