import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs.theme
import qs.bar.modules.settings

// Single control-center panel: quick toggles, sliders, power, networks and
// bluetooth devices in one place, opened from the status pill.
Item {
  id: root

  readonly property string scriptDir: Quickshell.shellPath("scripts")
  property bool panelActive: false
  readonly property real preferredContentHeight: contentCol.implicitHeight

  // --- network state ---
  property bool wifiEnabled: true
  property var activeConnection: null
  property var networks: []
  property bool isScanning: false

  // --- bluetooth state ---
  property bool btPowered: false
  property var btAdapter: null
  property var btDevices: []
  property bool btDiscovering: false

  // --- display state ---
  property int brightness: 100
  property string deviceName: ""
  property bool devicePresent: false

  // --- power state ---
  property string profile: "balanced"
  property bool profilesAvailable: false
  property bool stayAwake: false
  property bool batteryPresent: false
  property int batteryCapacity: 100
  property string batteryStatus: "Unknown"
  property bool acOnline: false

  readonly property var powerProfiles: [
    { id: "power-saver", label: "Power Saver", icon: "" },
    { id: "balanced", label: "Balanced", icon: "󰩧" },
    { id: "performance", label: "Performance", icon: "󰁛" }
  ]

  // --- volume (live Pipewire) ---
  readonly property var activeSink: Pipewire.defaultAudioSink
  readonly property bool isMuted: activeSink?.audio?.muted ?? true
  readonly property int volumePct: activeSink?.audio ? Math.round(activeSink.audio.volume * 100) : 0
  readonly property color batteryTint: (root.batteryCapacity < 20 && !root.acOnline) ? Theme.critical : Theme.on_surface

  PwObjectTracker {
    objects: root.activeSink ? [root.activeSink] : []
  }

  // --- processes ---
  Process {
    id: netStateProcess
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var data = JSON.parse(text)
          if (data.enabled !== undefined) root.wifiEnabled = data.enabled
          root.activeConnection = data.active
          if (Array.isArray(data.networks)) root.networks = data.networks
        } catch (e) { console.warn("ControlCenter: network JSON parse error", e) }
      }
    }
  }

  Process { id: toggleWifiProcess; onRunningChanged: if (!running) root.refreshNetwork() }
  Process { id: rescanProcess; onRunningChanged: { if (!running) { root.isScanning = false; root.refreshNetwork() } } }
  Process {
    id: connectProcess
    property string enterprise: "no"
    property string secret: ""
    property string identity: ""
    stdinEnabled: true
    onStarted: {
      write(enterprise === "yes" ? identity + "\n" + secret + "\n" : secret + "\n")
      secret = ""
      identity = ""
    }
    onExited: function(code) { root.refreshNetwork() }
  }
  Process { id: disconnectProcess; onRunningChanged: if (!running) root.refreshNetwork() }

  Process {
    id: btStateProcess
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var data = JSON.parse(text)
          if (data.powered !== undefined) root.btPowered = data.powered
          if (data.discovering !== undefined && !btScanTimer.running) root.btDiscovering = data.discovering
          if (data.adapter) root.btAdapter = data.adapter
          if (Array.isArray(data.devices)) root.btDevices = data.devices
        } catch (e) { console.warn("ControlCenter: bluetooth JSON parse error", e) }
      }
    }
  }

  Process { id: btToggleProcess; onRunningChanged: if (!running) root.refreshBluetooth() }
  Process { id: btScanProcess; onRunningChanged: if (!running) root.refreshBluetooth() }
  Process { id: btDeviceToggleProcess; onRunningChanged: if (!running) root.refreshBluetooth() }
  Process { id: btDevicePairProcess; onRunningChanged: if (!running) root.refreshBluetooth() }

  Timer {
    id: btScanTimer
    interval: 4200
    repeat: false
    onTriggered: {
      root.btDiscovering = false
      root.refreshBluetooth()
    }
  }

  Process {
    id: dispStateProcess
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var data = JSON.parse(text)
          if (data.percent !== undefined && data.percent !== null) root.brightness = Math.max(0, Math.min(100, Number(data.percent)))
          if (data.device) root.deviceName = String(data.device)
          root.devicePresent = data.present === true
        } catch (e) { console.warn("ControlCenter: display JSON parse error", e) }
      }
    }
  }

  Process {
    id: dispSetProcess
    onRunningChanged: if (!running) root.refreshDisplay()
  }

  Process {
    id: powerStateProcess
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var data = JSON.parse(text)
          if (data.profile) root.profile = data.profile
          if (data.profilesAvailable !== undefined) root.profilesAvailable = (data.profilesAvailable === true)
          if (data.stayAwake !== undefined) root.stayAwake = (data.stayAwake === true)
          if (data.battery) {
            root.batteryPresent = data.battery.present === true
            root.batteryCapacity = (data.battery.capacity !== undefined && data.battery.capacity !== null) ? Number(data.battery.capacity) : 100
            root.batteryStatus = String(data.battery.status || "Unknown")
            root.acOnline = data.battery.acOnline === true
          }
        } catch (e) { console.warn("ControlCenter: power JSON parse error", e) }
      }
    }
  }

  Process { id: setProfileProcess; onRunningChanged: if (!running) root.refreshPower() }
  Process { id: setStayAwakeProcess; onRunningChanged: if (!running) root.refreshPower() }

  // Event-driven network state: nmcli monitor emits lines on changes while
  // the panel is open (debounced). No periodic polling.
  Process {
    id: netMonitor
    command: ["nmcli", "monitor"]
    running: root.panelActive
    stdout: SplitParser {
      onRead: netDebounce.restart()
    }
  }

  Timer {
    id: netDebounce
    interval: 250
    repeat: false
    onTriggered: root.refreshNetwork()
  }

  function refresh() {
    refreshNetwork()
    refreshBluetooth()
    refreshDisplay()
    refreshPower()
  }

  function refreshNetwork() {
    if (netStateProcess.running) return
    netStateProcess.command = ["bash", scriptDir + "/controlpanel-network.sh", "get-state"]
    netStateProcess.running = true
  }

  function refreshBluetooth() {
    if (btStateProcess.running) return
    btStateProcess.command = ["bash", scriptDir + "/controlpanel-bluetooth.sh", "get-state"]
    btStateProcess.running = true
  }

  function refreshDisplay() {
    if (dispStateProcess.running) return
    dispStateProcess.command = ["bash", scriptDir + "/controlpanel-display.sh", "get-state"]
    dispStateProcess.running = true
  }

  function refreshPower() {
    if (powerStateProcess.running) return
    powerStateProcess.command = ["bash", scriptDir + "/controlpanel-power.sh", "get-state"]
    powerStateProcess.running = true
  }

  function toggleWifi() {
    root.wifiEnabled = !root.wifiEnabled
    toggleWifiProcess.command = ["bash", scriptDir + "/controlpanel-network.sh", "wifi-toggle"]
    toggleWifiProcess.running = true
  }

  function rescanNetworks() {
    if (!root.wifiEnabled || root.isScanning) return
    root.isScanning = true
    rescanProcess.command = ["bash", scriptDir + "/controlpanel-network.sh", "wifi-rescan"]
    rescanProcess.running = true
  }

  function connectTo(net) {
    if (!net) return
    if (net.inUse) {
      disconnectProcess.command = ["bash", scriptDir + "/controlpanel-network.sh", "wifi-disconnect"]
      disconnectProcess.running = true
      return
    }
    var ent = net.requiresEnterprise === true
    var known = net.isKnown === true
    var cmd = ["bash", scriptDir + "/controlpanel-network.sh", "wifi-connect", net.ssid]
    if (known) cmd.push("known")
    else if (ent) cmd.push("enterprise")
    connectProcess.enterprise = ent ? "yes" : "no"
    connectProcess.command = cmd
    connectProcess.running = true
  }

  function toggleBluetooth() {
    root.btPowered = !root.btPowered
    btToggleProcess.command = ["bash", scriptDir + "/controlpanel-bluetooth.sh", "bluetooth-toggle"]
    btToggleProcess.running = true
  }

  function scanBluetooth() {
    if (!root.btPowered || root.btDiscovering) return
    root.btDiscovering = true
    btScanProcess.command = ["bash", scriptDir + "/controlpanel-bluetooth.sh", "scan-trigger"]
    btScanProcess.running = true
    btScanTimer.restart()
  }

  function toggleDevice(dev) {
    if (!dev) return
    if (dev.connected || dev.paired) {
      btDeviceToggleProcess.command = ["bash", scriptDir + "/controlpanel-bluetooth.sh", "device-toggle", dev.mac]
      btDeviceToggleProcess.running = true
    } else {
      btDevicePairProcess.command = ["bash", scriptDir + "/controlpanel-bluetooth.sh", "device-pair", dev.mac]
      btDevicePairProcess.running = true
    }
  }

  function setBrightness(val) {
    root.brightness = Math.max(5, Math.min(100, Math.round(val)))
    dispSetProcess.command = ["bash", scriptDir + "/controlpanel-display.sh", "set", String(root.brightness)]
    dispSetProcess.running = true
  }

  function setProfile(profileId) {
    if (!root.profilesAvailable) return
    root.profile = profileId
    setProfileProcess.command = ["bash", scriptDir + "/controlpanel-power.sh", "set-profile", profileId]
    setProfileProcess.running = true
  }

  function toggleStayAwake() {
    root.stayAwake = !root.stayAwake
    setStayAwakeProcess.command = ["bash", scriptDir + "/controlpanel-power.sh", "stay-awake-toggle"]
    setStayAwakeProcess.running = true
  }

  function setVolume(pct) {
    if (root.activeSink?.audio)
      root.activeSink.audio.volume = Math.max(0, Math.min(1.5, pct / 100))
  }

  // Material Symbols ligature names (octashell style), driven by live state.
  function wifiIconName() {
    if (!root.wifiEnabled) return "wifi_off"
    if (!root.activeConnection) return "wifi_find"
    var s = root.activeConnection.signal ?? 0
    if (s >= 80) return "signal_wifi_4_bar"
    if (s >= 55) return "network_wifi_3_bar"
    if (s >= 30) return "network_wifi_2_bar"
    if (s > 0) return "network_wifi_1_bar"
    return "signal_wifi_0_bar"
  }

  function bluetoothIconName() {
    if (!root.btPowered) return "bluetooth_disabled"
    return root.btDevices.some(function(d) { return d.connected }) ? "bluetooth_connected" : "bluetooth"
  }

  Component.onCompleted: refresh()

  // Flickable (not ScrollView): ScrollView reserves ~57px of viewport width
  // for its scrollbar, leaving a dead gutter on the right.
  Flickable {
    anchors.fill: parent
    clip: true
    contentWidth: width
    contentHeight: contentCol.implicitHeight
    boundsBehavior: Flickable.StopAtBounds
    flickableDirection: Flickable.VerticalFlick

    ColumnLayout {
      id: contentCol
      width: parent.width
      spacing: 12

      // Quick toggle tiles: Wi-Fi / Bluetooth
      RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Rectangle {
          Layout.fillWidth: true
          implicitHeight: 64
          radius: height / 2
          color: root.wifiEnabled ? Theme.primary : (wifiTile.containsMouse ? Qt.tint(Theme.surface_container_low, Qt.rgba(Theme.on_surface.r, Theme.on_surface.g, Theme.on_surface.b, 0.08)) : Theme.surface_container_low)
          scale: wifiTile.pressed ? 0.97 : 1.0

          Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.OutCubic } }
          Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

          MouseArea {
            id: wifiTile
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.toggleWifi()
          }

          RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 8
            anchors.rightMargin: 10
            spacing: 8

            Rectangle {
              implicitWidth: 36
              implicitHeight: 36
              radius: 18
              color: root.wifiEnabled ? Theme.on_primary : Theme.surface_container_high

              Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.OutCubic } }

              Text {
                anchors.centerIn: parent
                text: root.wifiIconName()
                font.family: "Material Symbols Rounded"
                font.pixelSize: 22
                color: root.wifiEnabled ? Theme.primary : Theme.on_surface_variant
              }
            }

            ColumnLayout {
              Layout.fillWidth: true
              spacing: 0

              Text {
                Layout.fillWidth: true
                text: "Wi-Fi"
                elide: Text.ElideRight
                font.family: "Inter SemiBold"
                font.pixelSize: 14
                color: root.wifiEnabled ? Theme.on_primary : Theme.on_surface
              }
              Text {
                Layout.fillWidth: true
                text: root.wifiEnabled ? (root.activeConnection ? root.activeConnection.ssid : "On") : "Off"
                elide: Text.ElideRight
                font.family: "Inter"
                font.pixelSize: 11
                color: root.wifiEnabled ? Qt.rgba(Theme.on_primary.r, Theme.on_primary.g, Theme.on_primary.b, 0.62) : Theme.on_surface_variant
              }
            }
          }
        }

        Rectangle {
          Layout.fillWidth: true
          implicitHeight: 64
          radius: height / 2
          color: root.btPowered ? Theme.primary : (btTile.containsMouse ? Qt.tint(Theme.surface_container_low, Qt.rgba(Theme.on_surface.r, Theme.on_surface.g, Theme.on_surface.b, 0.08)) : Theme.surface_container_low)
          scale: btTile.pressed ? 0.97 : 1.0

          Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.OutCubic } }
          Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

          MouseArea {
            id: btTile
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.toggleBluetooth()
          }

          RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 8
            anchors.rightMargin: 10
            spacing: 8

            Rectangle {
              implicitWidth: 36
              implicitHeight: 36
              radius: 18
              color: root.btPowered ? Theme.on_primary : Theme.surface_container_high

              Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.OutCubic } }

              Text {
                anchors.centerIn: parent
                text: root.bluetoothIconName()
                font.family: "Material Symbols Rounded"
                font.pixelSize: 22
                color: root.btPowered ? Theme.primary : Theme.on_surface_variant
              }
            }

            ColumnLayout {
              Layout.fillWidth: true
              spacing: 0

              Text {
                Layout.fillWidth: true
                text: "Bluetooth"
                elide: Text.ElideRight
                font.family: "Inter SemiBold"
                font.pixelSize: 14
                color: root.btPowered ? Theme.on_primary : Theme.on_surface
              }
              Text {
                Layout.fillWidth: true
                text: root.btPowered ? ((root.btAdapter && root.btAdapter.name) ? root.btAdapter.name : "On") : "Off"
                elide: Text.ElideRight
                font.family: "Inter"
                font.pixelSize: 11
                color: root.btPowered ? Qt.rgba(Theme.on_primary.r, Theme.on_primary.g, Theme.on_primary.b, 0.62) : Theme.on_surface_variant
              }
            }
          }
        }
      }

      // Sliders card: volume + brightness
      Rectangle {
        Layout.fillWidth: true
        implicitHeight: slidersCol.implicitHeight + 16
        radius: 12
        color: Theme.surface_container_low

        ColumnLayout {
          id: slidersCol
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.leftMargin: 12
          anchors.rightMargin: 12
          anchors.topMargin: 8
          height: implicitHeight
          spacing: 8

          RowLayout {
            Layout.fillWidth: true
            spacing: 10

            ActionButton {
              icon: root.isMuted ? "\uf6a9" : (root.volumePct >= 60 ? "\uf028" : (root.volumePct >= 30 ? "\uf027" : "\uf026"))
              onClicked: {
                if (root.activeSink?.audio)
                  root.activeSink.audio.muted = !root.isMuted
              }
            }

            SliderRow {
              Layout.fillWidth: true
              minimum: 0
              maximum: 100
              step: 1
              integer: true
              value: root.volumePct
              onMoved: function(v) { root.setVolume(v) }
            }

            Text {
              Layout.preferredWidth: 36
              horizontalAlignment: Text.AlignRight
            text: root.volumePct + "%"
            font.family: "Mononoki Nerd Font"
            font.pixelSize: 13
              color: Theme.on_surface_variant
            }
          }

          Separator {
            Layout.fillWidth: true
            Layout.leftMargin: 36
            visible: root.devicePresent
          }

          RowLayout {
            Layout.fillWidth: true
            spacing: 10
            visible: root.devicePresent

            Rectangle {
              implicitWidth: 26
              implicitHeight: 26
              radius: 6
              color: "transparent"
              Text {
                anchors.centerIn: parent
                text: "\uf185"
                font.family: "Mononoki Nerd Font"
                font.pixelSize: 15
                color: Theme.on_surface_variant
              }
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

            Text {
              Layout.preferredWidth: 36
              horizontalAlignment: Text.AlignRight
              text: root.brightness + "%"
              font.family: "Mononoki Nerd Font"
              font.pixelSize: 13
              color: Theme.on_surface_variant
            }
          }
        }
      }

      // System card: battery, power profile, stay awake
      Rectangle {
        Layout.fillWidth: true
        implicitHeight: systemCol.implicitHeight + 16
        radius: 12
        color: Theme.surface_container_low

        ColumnLayout {
          id: systemCol
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.leftMargin: 12
          anchors.rightMargin: 12
          anchors.topMargin: 8
          height: implicitHeight
          spacing: 8

          RowLayout {
            Layout.fillWidth: true
            spacing: 10

          Rectangle {
            implicitWidth: 40
            implicitHeight: 40
            radius: 12
            color: Theme.surface_container_high
            Text {
              anchors.centerIn: parent
              text: root.acOnline ? "󰂄" : "󰂅"
              font.family: "Mononoki Nerd Font"
              font.pixelSize: 21
                color: root.acOnline ? Theme.primary : (root.batteryCapacity > 20 ? Theme.on_surface : Theme.critical)
              }
            }

            ColumnLayout {
              Layout.fillWidth: true
              spacing: 1

              RowLayout {
                Layout.fillWidth: true
                spacing: 6

              Text {
                text: root.batteryPresent ? "Battery" : "Power"
                font.family: "Inter SemiBold"
                font.pixelSize: 15
                color: Theme.on_surface
              }

              Text {
                visible: root.batteryPresent
                text: root.batteryCapacity + "%"
                font.family: "Inter SemiBold"
                font.pixelSize: 15
                color: Theme.primary
              }
              }

              Text {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: root.acOnline ? (root.batteryPresent ? (root.batteryStatus === "Charging" ? "Charging" : "Charging · " + root.batteryStatus) : "AC connected") : ("On battery · " + root.batteryStatus)
                font.family: "Mononoki Nerd Font"
                font.pixelSize: 12
                color: Theme.on_surface_variant
              }
            }

          // Android-style battery micro-bar: pill (0-98%) + nub (98-100%)
          Row {
            spacing: 2
            visible: root.batteryPresent

            Item {
              width: 34
              height: 18
              anchors.verticalCenter: parent.verticalCenter

              Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: root.batteryTint
                opacity: 0.25
              }

              Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Math.max(height, parent.width * Math.min(1.0, root.batteryCapacity / 98))
                radius: height / 2
                color: root.batteryTint

                Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
              }

              Row {
                anchors.centerIn: parent
                spacing: 1

                Text {
                  visible: root.acOnline
                  text: "bolt"
                  font.family: "Material Symbols Rounded"
                  font.pixelSize: 12
                  color: root.batteryCapacity > 65 ? Theme.surface_container : root.batteryTint
                  anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                  text: Math.round(root.batteryCapacity)
                  font.family: "Inter SemiBold"
                  font.pixelSize: 12
                  color: root.batteryCapacity > (root.acOnline ? 75 : 55) ? Theme.surface_container : root.batteryTint
                  anchors.verticalCenter: parent.verticalCenter
                }
              }
            }

            Item {
              width: 3
              height: 10
              anchors.verticalCenter: parent.verticalCenter

              Rectangle {
                anchors.fill: parent
                radius: 1.5
                color: root.batteryTint
                opacity: 0.25
              }

              Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: parent.width * Math.max(0, Math.min(1.0, (root.batteryCapacity - 98) / 2))
                radius: 1.5
                color: root.batteryTint

                Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
              }
            }
          }
          }

          Separator {
            Layout.fillWidth: true
            visible: root.profilesAvailable
          }

          Rectangle {
            Layout.fillWidth: true
            visible: root.profilesAvailable
            implicitHeight: 38
            radius: 8
            color: Theme.surface_container

            RowLayout {
              anchors.fill: parent
              anchors.margins: 3
              spacing: 3

              Repeater {
                model: root.powerProfiles

                delegate: Rectangle {
                  Layout.fillWidth: true
                  Layout.fillHeight: true
                  radius: 7
                  color: (modelData.id === root.profile) ? Theme.primary : (profHover ? Theme.surface_container_high : "transparent")
                  readonly property bool profHover: profMouse.containsMouse

                  Behavior on color { ColorAnimation { duration: 150 } }

                  MouseArea {
                    id: profMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.setProfile(modelData.id)
                  }

                  RowLayout {
                    anchors.centerIn: parent
                    spacing: 4

                    Text {
                      text: modelData.icon
                      font.family: "Mononoki Nerd Font"
                      font.pixelSize: 13
                      color: modelData.id === root.profile ? Theme.on_primary : Theme.on_surface_variant
                    }

                    Text {
                      text: modelData.label
                      font.family: "Inter SemiBold"
                      font.pixelSize: 12
                      color: modelData.id === root.profile ? Theme.on_primary : Theme.on_surface
                    }
                  }
                }
              }
            }
          }

          Separator {
            Layout.fillWidth: true
            visible: root.profilesAvailable
          }

          Rectangle {
            Layout.fillWidth: true
            implicitHeight: 44
            radius: 8
            color: awakeHover ? Theme.surface_container : "transparent"
            readonly property bool awakeHover: awakeMouse.containsMouse

            Behavior on color { ColorAnimation { duration: 150 } }

            MouseArea { id: awakeMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleStayAwake() }

            RowLayout {
              anchors.fill: parent
              spacing: 10

              Rectangle {
                implicitWidth: 40
                implicitHeight: 40
                radius: 12
                color: root.stayAwake ? Theme.primary : Theme.surface_container_high

                Text {
                  anchors.centerIn: parent
                  text: "\uf186"
                  font.family: "Mononoki Nerd Font"
                  font.pixelSize: 20
                  color: root.stayAwake ? Theme.on_primary : Theme.on_surface_variant
                }
              }

              Text { Layout.fillWidth: true; text: "Stay Awake"; font.family: "Inter SemiBold"; font.pixelSize: 14; color: Theme.on_surface }

              Text {
                text: root.stayAwake ? "On" : "Off"
                font.family: "Mononoki Nerd Font"
                font.pixelSize: 12
                color: root.stayAwake ? Theme.primary : Theme.on_surface_variant
              }
            }
          }
        }
      }

      // Networks
      ColumnLayout {
        Layout.fillWidth: true
        spacing: 6
        visible: root.wifiEnabled

        RowLayout {
          Layout.fillWidth: true
          Layout.leftMargin: 12
          Layout.rightMargin: 12
          spacing: 6

          SectionHeader { text: "Wi-Fi networks" }

          Item { Layout.fillWidth: true }

          ActionButton {
            icon: root.isScanning ? "\u21BA" : "\uf021"
            onClicked: root.rescanNetworks()
          }
        }

        Rectangle {
          Layout.fillWidth: true
          visible: root.networks.length > 0
          implicitHeight: netList.height + 8
          radius: 12
          color: Theme.surface_container_low

          ColumnLayout {
            id: netList
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: 4
            anchors.rightMargin: 4
            anchors.topMargin: 4
            height: implicitHeight
            spacing: 0

            Repeater {
              model: root.networks

              delegate: Rectangle {
                Layout.fillWidth: true
                implicitHeight: 48
                radius: 7
                color: modelData.inUse ? Theme.surface_container_high : (netHover ? Theme.surface_container : "transparent")
                readonly property bool netHover: netMouse.containsMouse

                MouseArea { id: netMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.connectTo(modelData) }

                RowLayout {
                  anchors.fill: parent
                  anchors.leftMargin: 8
                  anchors.rightMargin: 8
                  spacing: 10

                  Text {
                    text: modelData.requiresPassword ? "\uf023" : "\uf09c"
                    font.family: "Mononoki Nerd Font"
                    font.pixelSize: 14
                    color: modelData.inUse ? Theme.primary : Theme.on_surface_variant
                  }

                  ColumnLayout { Layout.fillWidth: true; spacing: 1
                    Text { text: modelData.ssid; Layout.fillWidth: true; elide: Text.ElideRight; font.family: "Inter SemiBold"; font.pixelSize: 14; color: Theme.on_surface }
                    Text {
                      Layout.fillWidth: true
                      elide: Text.ElideRight
                      text: modelData.inUse ? "Connected" : (modelData.isKnown ? "Known network" : (modelData.requiresPassword ? "Secure" : "Open"))
                      font.family: "Mononoki Nerd Font"; font.pixelSize: 12; color: modelData.inUse || modelData.isKnown ? Theme.primary : Theme.on_surface_variant
                    }
                  }

                  Text { text: modelData.signal + "%"; font.family: "Mononoki Nerd Font"; font.pixelSize: 12; color: Theme.on_surface_variant }
                }
              }
            }
          }
        }
      }

      // Bluetooth devices
      ColumnLayout {
        Layout.fillWidth: true
        spacing: 6
        visible: root.btPowered

        RowLayout {
          Layout.fillWidth: true
          Layout.leftMargin: 12
          Layout.rightMargin: 12
          spacing: 6

          SectionHeader { text: "Bluetooth devices" }

          Item { Layout.fillWidth: true }

          ActionButton {
            icon: root.btDiscovering ? "\u21BA" : "\uf021"
            onClicked: root.scanBluetooth()
          }
        }

        Rectangle {
          Layout.fillWidth: true
          visible: root.btDevices.length > 0
          implicitHeight: btList.height + 8
          radius: 12
          color: Theme.surface_container_low

          ColumnLayout {
            id: btList
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: 4
            anchors.rightMargin: 4
            anchors.topMargin: 4
            height: implicitHeight
            spacing: 0

            Repeater {
              model: root.btDevices

              delegate: Rectangle {
                Layout.fillWidth: true
                implicitHeight: 48
                radius: 7
                color: devHover ? Theme.surface_container : "transparent"
                readonly property bool devHover: devMouse.containsMouse

                MouseArea { id: devMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleDevice(modelData) }

                RowLayout {
                  anchors.fill: parent
                  anchors.leftMargin: 8
                  anchors.rightMargin: 8
                  spacing: 10

                  Text {
                    text: modelData.connected ? "󰂳" : (modelData.paired ? "󰂱" : "󰂰")
                    font.family: "Mononoki Nerd Font"
                    font.pixelSize: 14
                    color: modelData.connected ? Theme.primary : Theme.on_surface_variant
                  }

                  ColumnLayout { Layout.fillWidth: true; spacing: 1
                    Text { text: modelData.name || modelData.mac; Layout.fillWidth: true; elide: Text.ElideRight; font.family: "Inter SemiBold"; font.pixelSize: 14; color: Theme.on_surface }
                    Text {
                      Layout.fillWidth: true
                      elide: Text.ElideRight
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
          }
        }
      }
    }
  }
}
