import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import qs.theme

// Dual-mode connectivity panel:
//   mode === "popover"  -> compact bar-attached Control Center (quick toggles,
//                          volume/brightness sliders, jump rows to full Settings).
//   mode === "settings" -> standalone two-pane M3 Expressive Connectivity Settings
//                          window (Wi-Fi & Bluetooth details, actions, saved items).
//
// Strictly monochrome Material Design 3 tokens (Theme.*), Roboto + Material
// Symbols Rounded. Power settings intentionally removed (automated by system).
Item {
  id: root

  readonly property string scriptDir: Quickshell.shellPath("scripts")

  property string mode: "popover" // "popover" | "settings"
  property string activePage: "wifi" // "wifi" | "bluetooth"
  property bool panelActive: false

  signal openSettingsRequested(string page)
  signal closeRequested()
  signal pageRequested(string page)

  Shortcut {
    sequence: "Escape"
    enabled: root.mode === "settings"
    onActivated: root.closeRequested()
  }

  readonly property real preferredContentHeight: mode === "popover" ? (popoverLoader.item ? popoverLoader.item.contentHeight : 320) : 620

  // --- Shared UI state ---
  property string noticeText: ""
  property string expandedWifiSsid: ""
  property bool showActiveWifiDetails: true
  property bool showSavedNetworks: false
  property bool showPasswordText: false
  property string wifiPasswordInput: ""
  property string wifiIdentityInput: ""
  property string confirmForgetUuid: ""
  property string expandedBtAddress: ""
  property bool showUnnamedBtDevices: false
  property string confirmForgetBtAddress: ""
  property string btRenameAddress: ""
  property string btRenameInput: ""
  property var pendingWifiNetwork: null

  // --- Native Quickshell.Networking state ---
  readonly property bool nmAvailable: Networking.backend === NetworkBackendType.NetworkManager
  readonly property bool wifiEnabled: Networking.wifiEnabled
  readonly property bool wifiHardwareEnabled: Networking.wifiHardwareEnabled

  readonly property var wifiDevice: {
    var devs = Networking.devices ? Networking.devices.values : []
    for (var i = 0; i < devs.length; i++) {
      if (devs[i] && devs[i].type === DeviceType.Wifi)
        return devs[i]
    }
    return null
  }

  readonly property bool wifiScanning: wifiDevice ? wifiDevice.scannerEnabled : false

  readonly property var wifiNetworks: {
    var list = []
    if (!wifiDevice || !wifiDevice.networks) return list
    var vals = wifiDevice.networks.values
    for (var i = 0; i < vals.length; i++) {
      var n = vals[i]
      if (!n || !n.name) continue
      list.push(n)
    }
    list.sort(function(a, b) {
      if (a.connected !== b.connected) return a.connected ? -1 : 1
      if (a.known !== b.known) return a.known ? -1 : 1
      return String(a.name || "").localeCompare(String(b.name || ""))
    })
    return list
  }

  readonly property var activeWifiNetwork: {
    for (var i = 0; i < wifiNetworks.length; i++) {
      if (wifiNetworks[i].connected) return wifiNetworks[i]
    }
    return null
  }

  // --- Supplemental nmcli details (IP, gateway, DNS, channel, rate, saved profiles) ---
  property var wifiDetailsActive: null
  property var savedWifiProfiles: []
  property var wifiVisibleMeta: ({})
  property bool detailsLoading: false
  property bool wifiDetailsDirty: false
  property bool displayDirty: false

  readonly property var inactiveSavedProfiles: {
    var activeUuid = (wifiDetailsActive && wifiDetailsActive.uuid) ? wifiDetailsActive.uuid : ""
    var out = []
    for (var i = 0; i < savedWifiProfiles.length; i++) {
      var p = savedWifiProfiles[i]
      if (!p) continue
      if (activeUuid !== "" && p.uuid === activeUuid) continue
      out.push(p)
    }
    return out
  }

  // --- Native Quickshell.Bluetooth (BlueZ) state ---
  readonly property var btAdapter: Bluetooth.defaultAdapter
  readonly property bool btAvailable: btAdapter !== null
  readonly property bool btPowered: btAdapter ? btAdapter.enabled : false
  readonly property bool btDiscovering: btAdapter ? btAdapter.discovering : false

  readonly property var btAllDevices: {
    var list = []
    if (!btAdapter || !btAdapter.devices) return list
    var vals = btAdapter.devices.values
    for (var i = 0; i < vals.length; i++) {
      var d = vals[i]
      if (d) list.push(d)
    }
    return list
  }

  readonly property var btPairedDevices: {
    var out = []
    for (var i = 0; i < btAllDevices.length; i++) {
      var d = btAllDevices[i]
      if (d.paired || d.bonded || d.connected) out.push(d)
    }
    out.sort(function(a, b) {
      if (a.connected !== b.connected) return a.connected ? -1 : 1
      var na = (a.name || a.deviceName || a.address || "").toLowerCase()
      var nb = (b.name || b.deviceName || b.address || "").toLowerCase()
      return na.localeCompare(nb)
    })
    return out
  }

  readonly property var btAvailableDevices: {
    var out = []
    for (var i = 0; i < btAllDevices.length; i++) {
      var d = btAllDevices[i]
      if (d.paired || d.bonded || d.connected) continue
      var label = d.name || d.deviceName || ""
      var isRawMac = label === "" || label === d.address || label === d.address.replace(/:/g, "-")
      if (!root.showUnnamedBtDevices && isRawMac) continue
      out.push(d)
    }
    out.sort(function(a, b) {
      if (a.pairing !== b.pairing) return a.pairing ? -1 : 1
      var na = (a.name || a.deviceName || a.address || "").toLowerCase()
      var nb = (b.name || b.deviceName || b.address || "").toLowerCase()
      return na.localeCompare(nb)
    })
    return out
  }

  readonly property var btConnectedDevices: {
    var out = []
    for (var i = 0; i < btPairedDevices.length; i++) {
      if (btPairedDevices[i].connected) out.push(btPairedDevices[i])
    }
    return out
  }

  // --- Display brightness (popover mode) ---
  property int brightness: 100
  property string deviceName: ""
  property bool devicePresent: false

  // --- Audio volume (live Pipewire, popover mode) ---
  readonly property var activeSink: Pipewire.defaultAudioSink
  readonly property bool isMuted: activeSink?.audio?.muted ?? true
  readonly property int volumePct: activeSink?.audio ? Math.round(activeSink.audio.volume * 100) : 0

  PwObjectTracker {
    objects: root.activeSink ? [root.activeSink] : []
  }

  // Listen to native Quickshell.Networking failure signals
  Connections {
    target: root.pendingWifiNetwork
    ignoreUnknownSignals: true
    function onConnectionFailed(reason) {
      root.noticeText = root.failReasonLabel(reason)
      root.pendingWifiNetwork = null
    }
  }

  // Auto-stop active scanning after a short interval so we don't drain battery
  Timer {
    id: wifiScanStopTimer
    interval: 10000
    repeat: false
    onTriggered: {
      if (root.wifiDevice && root.wifiDevice.scannerEnabled)
        root.wifiDevice.scannerEnabled = false
      root.refreshWifiDetails()
    }
  }

  Timer {
    id: btScanStopTimer
    interval: 12000
    repeat: false
    onTriggered: {
      if (root.btAdapter && root.btAdapter.discovering)
        root.btAdapter.discovering = false
    }
  }

  // Debounced refresh for supplementary nmcli metadata
  Timer {
    id: detailsDebounce
    interval: 350
    repeat: false
    onTriggered: root.refreshWifiDetails()
  }

  onActiveWifiNetworkChanged: if (root.panelActive) detailsDebounce.restart()
  onWifiEnabledChanged: if (root.panelActive) detailsDebounce.restart()

  onPanelActiveChanged: {
    if (panelActive) {
      refresh()
    } else {
      if (root.wifiDevice && root.wifiDevice.scannerEnabled)
        root.wifiDevice.scannerEnabled = false
      if (root.btAdapter && root.btAdapter.discovering)
        root.btAdapter.discovering = false
      wifiScanStopTimer.stop()
      btScanStopTimer.stop()
      detailsDebounce.stop()
      root.confirmForgetUuid = ""
      root.confirmForgetBtAddress = ""
      root.wifiPasswordInput = ""
      root.wifiIdentityInput = ""
      root.showPasswordText = false
      root.expandedWifiSsid = ""
      root.btRenameAddress = ""; root.btRenameInput = ""
    }
  }

  // --- Processes (only for details / enterprise / saved profiles / brightness / external editors) ---
  Process {
    id: wifiDetailsProcess
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.detailsLoading = false
        try {
          var data = JSON.parse(text)
          root.wifiDetailsActive = data.active || null
          if (Array.isArray(data.saved)) root.savedWifiProfiles = data.saved
          if (data.visibleMeta) root.wifiVisibleMeta = data.visibleMeta
        } catch (e) {
          console.warn("Connectivity: wifi details JSON parse error", e)
        }
      }
    }
    onExited: {
      root.detailsLoading = false
      if (root.wifiDetailsDirty) {
        root.wifiDetailsDirty = false
        root.refreshWifiDetails()
      }
    }
  }

  Process {
    id: wifiEnterpriseProcess
    property string identity: ""
    property string secret: ""
    stdinEnabled: true
    onStarted: {
      write(identity + "\n" + secret + "\n")
      identity = ""
      secret = ""
    }
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var data = JSON.parse(text)
          if (!data.success && data.error)
            root.noticeText = String(data.error)
          else if (data.success) {
            root.noticeText = ""
            root.expandedWifiSsid = ""
            root.wifiPasswordInput = ""
            root.wifiIdentityInput = ""
          }
        } catch (e) {}
      }
    }
    onExited: detailsDebounce.restart()
  }

  Process {
    id: wifiActionProcess
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var data = JSON.parse(text)
          if (!data.success && data.error)
            root.noticeText = String(data.error)
          else if (data.success)
            root.noticeText = ""
        } catch (e) {}
      }
    }
    onExited: {
      root.confirmForgetUuid = ""
      detailsDebounce.restart()
    }
  }

  Process {
    id: dispStateProcess
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var data = JSON.parse(text)
          if (data.percent !== undefined && data.percent !== null)
            root.brightness = Math.max(0, Math.min(100, Number(data.percent)))
          if (data.device) root.deviceName = String(data.device)
          root.devicePresent = data.present === true
        } catch (e) {
          console.warn("ControlCenter: display JSON parse error", e)
        }
      }
    }
    onExited: {
      if (root.displayDirty) {
        root.displayDirty = false
        root.refreshDisplay()
      }
    }
  }

  Process {
    id: dispSetProcess
    onRunningChanged: if (!running) root.refreshDisplay()
  }

  // --- Functions ---
  function refresh() {
    if (root.mode === "popover")
      refreshDisplay()
    refreshWifiDetails()
  }

  function refreshDisplay() {
    if (dispStateProcess.running) {
      root.displayDirty = true
      return
    }
    dispStateProcess.command = ["bash", scriptDir + "/controlpanel-display.sh", "get-state"]
    dispStateProcess.running = true
  }

  function refreshWifiDetails() {
    if (!root.nmAvailable) return
    if (wifiDetailsProcess.running) {
      root.wifiDetailsDirty = true
      return
    }
    root.detailsLoading = true
    wifiDetailsProcess.command = ["bash", scriptDir + "/controlpanel-network.sh", "get-details"]
    wifiDetailsProcess.running = true
  }

  function toggleWifi() {
    if (!root.nmAvailable) return
    if (!root.wifiHardwareEnabled) {
      root.noticeText = "Wi-Fi radio is blocked by hardware switch (rfkill)."
      return
    }
    root.noticeText = ""
    Networking.wifiEnabled = !Networking.wifiEnabled
  }

  function rescanWifi() {
    if (!root.wifiDevice || !root.wifiEnabled) return
    if (root.wifiDevice.scannerEnabled) {
      root.wifiDevice.scannerEnabled = false
      wifiScanStopTimer.stop()
    } else {
      root.wifiDevice.scannerEnabled = true
      wifiScanStopTimer.restart()
    }
    detailsDebounce.restart()
  }

  function startWifiScan() {
    if (!root.wifiDevice || !root.wifiEnabled) return
    root.wifiDevice.scannerEnabled = true
    wifiScanStopTimer.restart()
    detailsDebounce.restart()
  }

  function isEnterpriseSecurity(sec) {
    return sec === WifiSecurityType.Wpa2Eap
      || sec === WifiSecurityType.WpaEap
      || sec === WifiSecurityType.DynamicWep
      || sec === WifiSecurityType.Leap
      || sec === WifiSecurityType.Wpa3SuiteB192
  }

  function isOpenSecurity(sec) {
    return sec === WifiSecurityType.Open || sec === WifiSecurityType.Owe
  }

  function securityLabel(sec) {
    switch (sec) {
      case WifiSecurityType.Wpa3SuiteB192: return "WPA3-Enterprise 192"
      case WifiSecurityType.Sae: return "WPA3-SAE"
      case WifiSecurityType.Wpa2Eap: return "WPA2-Enterprise"
      case WifiSecurityType.Wpa2Psk: return "WPA2-PSK"
      case WifiSecurityType.WpaEap: return "WPA-Enterprise"
      case WifiSecurityType.WpaPsk: return "WPA-PSK"
      case WifiSecurityType.StaticWep: return "WEP"
      case WifiSecurityType.DynamicWep: return "WEP (802.1X)"
      case WifiSecurityType.Leap: return "LEAP"
      case WifiSecurityType.Owe: return "Enhanced Open"
      case WifiSecurityType.Open: return "Open"
      default: return "Unknown"
    }
  }

  function savedSecurityLabel(sec) {
    if (!sec || sec === "open") return "Open"
    if (sec === "wpa-psk") return "WPA/WPA2-PSK"
    if (sec === "sae") return "WPA3-SAE"
    if (sec === "wpa-eap") return "Enterprise (802.1X)"
    return String(sec).toUpperCase()
  }

  function connectivityLabel(c) {
    switch (c) {
      case NetworkConnectivity.Full: return "Internet connected"
      case NetworkConnectivity.Limited: return "Limited connectivity"
      case NetworkConnectivity.Portal: return "Captive portal detected"
      case NetworkConnectivity.None: return "No internet access"
      default: return "Checking…"
    }
  }

  function failReasonLabel(reason) {
    switch (reason) {
      case ConnectionFailReason.NoSecrets: return "Authentication required or incorrect password."
      case ConnectionFailReason.WifiClientDisconnected: return "Disconnected from access point."
      case ConnectionFailReason.WifiClientFailed: return "Failed to connect to Wi-Fi network."
      case ConnectionFailReason.WifiAuthTimeout: return "Wi-Fi authentication timed out."
      case ConnectionFailReason.WifiNetworkLost: return "Wi-Fi network is out of range."
      default: return "Connection failed."
    }
  }

  function connectionStateLabel(state) {
    switch (state) {
      case ConnectionState.Connecting: return "Connecting…"
      case ConnectionState.Connected: return "Connected"
      case ConnectionState.Disconnecting: return "Disconnecting…"
      default: return "Disconnected"
    }
  }

  function wifiIconFor(signal01, enabled, connected) {
    if (!enabled) return "wifi_off"
    if (!connected && signal01 === undefined) return "wifi_find"
    var pct = Math.round((signal01 || 0) * 100)
    if (pct >= 80) return "signal_wifi_4_bar"
    if (pct >= 55) return "network_wifi_3_bar"
    if (pct >= 30) return "network_wifi_2_bar"
    if (pct > 0) return "network_wifi_1_bar"
    return "signal_wifi_0_bar"
  }

  function handleWifiRowClick(net) {
    if (!net) return
    root.noticeText = ""
    if (net.connected) {
      if (root.expandedWifiSsid === net.name)
        root.expandedWifiSsid = ""
      else
        root.expandedWifiSsid = net.name
      return
    }
    if (net.known || isOpenSecurity(net.security)) {
      root.pendingWifiNetwork = net
      root.expandedWifiSsid = ""
      net.connect()
      return
    }
    // Needs credentials -> toggle inline prompt
    if (root.expandedWifiSsid === net.name) {
      root.expandedWifiSsid = ""
      root.wifiPasswordInput = ""
      root.wifiIdentityInput = ""
    } else {
      root.expandedWifiSsid = net.name
      root.wifiPasswordInput = ""
      root.wifiIdentityInput = ""
      root.showPasswordText = false
    }
  }

  function submitWifiCredentials(net) {
    if (!net) return
    var pass = root.wifiPasswordInput
    if (pass.length === 0) {
      root.noticeText = "Please enter a password."
      return
    }
    root.noticeText = ""
    if (isEnterpriseSecurity(net.security)) {
      var id = root.wifiIdentityInput.trim()
      if (id.length === 0) {
        root.noticeText = "Please enter an enterprise identity / username."
        return
      }
      if (wifiEnterpriseProcess.running) return
      wifiEnterpriseProcess.identity = id
      wifiEnterpriseProcess.secret = pass
      wifiEnterpriseProcess.command = ["bash", scriptDir + "/controlpanel-network.sh", "wifi-connect", net.name]
      wifiEnterpriseProcess.running = true
      return
    }
    root.pendingWifiNetwork = net
    net.connectWithPsk(pass)
    root.wifiPasswordInput = ""
    root.expandedWifiSsid = ""
  }

  function forgetSavedProfile(uuid) {
    if (!uuid) return
    if (wifiActionProcess.running) return
    if (root.confirmForgetUuid !== uuid) {
      root.confirmForgetUuid = uuid
      return
    }
    wifiActionProcess.command = ["bash", scriptDir + "/controlpanel-network.sh", "wifi-forget", uuid]
    wifiActionProcess.running = true
  }

  function setSavedAutoconnect(uuid, enabled) {
    if (!uuid) return
    if (wifiActionProcess.running) return
    wifiActionProcess.command = ["bash", scriptDir + "/controlpanel-network.sh", "wifi-set-autoconnect", uuid, enabled ? "yes" : "no"]
    wifiActionProcess.running = true
  }

  function toggleBluetooth() {
    if (!root.btAdapter) return
    root.noticeText = ""
    root.btAdapter.enabled = !root.btAdapter.enabled
  }

  function toggleBtScan() {
    if (!root.btAdapter || !root.btAdapter.enabled) return
    if (root.btAdapter.discovering) {
      root.btAdapter.discovering = false
      btScanStopTimer.stop()
    } else {
      root.btAdapter.discovering = true
      btScanStopTimer.restart()
    }
  }

  function btAdapterStateLabel() {
    if (!root.btAdapter) return "No Bluetooth adapter"
    switch (root.btAdapter.state) {
      case BluetoothAdapterState.Enabled: return root.btAdapter.name || root.btAdapter.adapterId || "Enabled"
      case BluetoothAdapterState.Enabling: return "Turning on…"
      case BluetoothAdapterState.Disabling: return "Turning off…"
      case BluetoothAdapterState.Blocked: return "Blocked by rfkill"
      default: return "Off"
    }
  }

  function btIconFor(dev) {
    var ic = (dev && dev.icon ? dev.icon : "").toLowerCase()
    if (ic.indexOf("headset") >= 0 || ic.indexOf("headphone") >= 0 || ic.indexOf("earbud") >= 0) return "headphones"
    if (ic.indexOf("speaker") >= 0 || ic.indexOf("audio-card") >= 0) return "speaker"
    if (ic.indexOf("keyboard") >= 0) return "keyboard"
    if (ic.indexOf("mouse") >= 0) return "mouse"
    if (ic.indexOf("phone") >= 0) return "smartphone"
    if (ic.indexOf("watch") >= 0) return "watch"
    if (ic.indexOf("gaming") >= 0 || ic.indexOf("gamepad") >= 0 || ic.indexOf("joystick") >= 0) return "sports_esports"
    if (ic.indexOf("computer") >= 0 || ic.indexOf("laptop") >= 0) return "laptop"
    if (ic.indexOf("tv") >= 0 || ic.indexOf("video-display") >= 0) return "tv"
    if (dev && dev.connected) return "bluetooth_connected"
    return "bluetooth"
  }

  function btSummaryText() {
    if (!root.btAvailable) return "Unavailable"
    if (!root.btPowered) return "Off"
    if (root.btConnectedDevices.length === 1)
      return root.btConnectedDevices[0].name || root.btConnectedDevices[0].deviceName || "1 connected"
    if (root.btConnectedDevices.length > 1)
      return root.btConnectedDevices.length + " connected"
    if (root.btPairedDevices.length > 0)
      return root.btPairedDevices.length + " paired"
    return "On"
  }

  function wifiSummaryText() {
    if (!root.nmAvailable) return "Unavailable"
    if (!root.wifiHardwareEnabled) return "Blocked"
    if (!root.wifiEnabled) return "Off"
    if (root.activeWifiNetwork)
      return root.activeWifiNetwork.name
    return "Not connected"
  }

  function btHeaderIcon() {
    if (!root.btPowered) return "bluetooth_disabled"
    if (root.btConnectedDevices.length > 0) return "bluetooth_connected"
    if (root.btDiscovering) return "bluetooth_searching"
    return "bluetooth"
  }

  function btDeviceStateText(dev) {
    if (!dev) return ""
    var parts = []
    if (dev.state === BluetoothDeviceState.Connecting) parts.push("Connecting…")
    else if (dev.state === BluetoothDeviceState.Disconnecting) parts.push("Disconnecting…")
    else if (dev.connected) parts.push("Connected")
    else if (dev.pairing) parts.push("Pairing…")
    else if (dev.paired) parts.push("Paired")
    else parts.push("Available")

    if (dev.batteryAvailable)
      parts.push(Math.round(dev.battery * 100) + "%")
    if (dev.blocked)
      parts.push("Blocked")
    return parts.join(" · ")
  }

  function forgetBtDevice(dev) {
    if (!dev) return
    if (root.confirmForgetBtAddress !== dev.address) {
      root.confirmForgetBtAddress = dev.address
      return
    }
    dev.forget()
    root.confirmForgetBtAddress = ""
    if (root.expandedBtAddress === dev.address)
      root.expandedBtAddress = ""
  }

  function setBrightness(val) {
    root.brightness = Math.max(5, Math.min(100, Math.round(val)))
    dispSetProcess.command = ["bash", scriptDir + "/controlpanel-display.sh", "set", String(root.brightness)]
    dispSetProcess.running = true
  }

  function setVolume(pct) {
    if (root.activeSink?.audio)
      root.activeSink.audio.volume = Math.max(0, Math.min(1.5, pct / 100))
  }

  function launchDetached(cmd) {
    Quickshell.execDetached(cmd)
  }

  function segRadius(index, count, isTop) {
    if (count <= 1) return 16
    if (isTop) return index === 0 ? 16 : 4
    return index === count - 1 ? 16 : 4
  }

  Component.onCompleted: refresh()

  // =====================================================================
  // Inline reusable M3 Expressive components (strictly monochrome tokens)
  // =====================================================================
  component PillButton: Rectangle {
    id: pb
    property string label: ""
    property string icon: ""
    property bool filled: false
    property bool enabled: true
    property int buttonHeight: 38
    signal clicked()

    implicitHeight: buttonHeight
    implicitWidth: pbRow.implicitWidth + 28
    radius: buttonHeight / 2
    color: {
      if (filled) return pbMouse.pressed ? Qt.darker(Theme.primary, 1.15) : (pbMouse.containsMouse ? Qt.lighter(Theme.primary, 1.08) : Theme.primary)
      if (pbMouse.pressed) return Theme.surface_container_highest
      if (pbMouse.containsMouse) return Theme.surface_container_high
      return Theme.surface_container
    }
    border.width: filled ? 0 : 1
    border.color: Theme.outline_variant
    opacity: enabled ? 1.0 : 0.38
    scale: pbMouse.pressed && enabled ? 0.96 : 1.0

    Behavior on color { ColorAnimation { duration: 130; easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

    RowLayout {
      id: pbRow
      anchors.centerIn: parent
      spacing: 6

      Text {
        visible: pb.icon !== ""
        text: pb.icon
        font.family: "Material Symbols Rounded"
        font.pixelSize: 18
        color: pb.filled ? Theme.on_primary : Theme.on_surface
      }

      Text {
        visible: pb.label !== ""
        text: pb.label
        font.family: "Roboto"
        font.pixelSize: 14
        font.weight: Font.Medium
        color: pb.filled ? Theme.on_primary : Theme.on_surface
      }
    }

    MouseArea {
      id: pbMouse
      anchors.fill: parent
      hoverEnabled: true
      enabled: pb.enabled
      cursorShape: pb.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
      onClicked: pb.clicked()
    }
  }

  component DetailRow: Rectangle {
    id: dr
    property string label: ""
    property string value: ""
    property bool monospace: false
    property real topR: 4
    property real botR: 4

    Layout.fillWidth: true
    implicitHeight: 50
    color: Theme.surface_container_low
    topLeftRadius: topR
    topRightRadius: topR
    bottomLeftRadius: botR
    bottomRightRadius: botR

    RowLayout {
      anchors.fill: parent
      anchors.leftMargin: 20
      anchors.rightMargin: 20
      spacing: 14

      Text {
        text: dr.label
        font.family: "Roboto"
        font.pixelSize: 15
        color: Theme.on_surface_variant
      }

      Item { Layout.fillWidth: true }

      Text {
        Layout.maximumWidth: 420
        text: dr.value || "-"
        elide: Text.ElideMiddle
        textFormat: Text.PlainText
        font.family: dr.monospace ? "Mononoki Nerd Font" : "Roboto"
        font.pixelSize: dr.monospace ? 14 : 15
        font.weight: Font.Medium
        color: Theme.on_surface
      }
    }
  }

  component SplitQuickTile: Rectangle {
    id: sqt
    property string icon: ""
    property string title: ""
    property string subtitle: ""
    property bool active: false
    signal toggled()
    signal detailsClicked()

    Layout.fillWidth: true
    implicitHeight: 64
    radius: 32
    color: active ? Theme.primary : (sqtMainMouse.containsMouse ? Theme.surface_container_high : Theme.surface_container_low)
    scale: sqtMainMouse.pressed ? 0.97 : 1.0

    Behavior on color { ColorAnimation { duration: 160; easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

    RowLayout {
      anchors.fill: parent
      anchors.leftMargin: 10
      anchors.rightMargin: 6
      spacing: 8

      Rectangle {
        Layout.preferredWidth: 40
        Layout.preferredHeight: 40
        radius: 20
        color: sqt.active ? Theme.on_primary : Theme.surface_container_high

        Behavior on color { ColorAnimation { duration: 160; easing.type: Easing.OutCubic } }

        Text {
          anchors.centerIn: parent
          text: sqt.icon
          font.family: "Material Symbols Rounded"
          font.pixelSize: 22
          color: sqt.active ? Theme.primary : Theme.on_surface_variant
        }
      }

      ColumnLayout {
        Layout.fillWidth: true
        spacing: 1

        Text {
          Layout.fillWidth: true
          text: sqt.title
          elide: Text.ElideRight
          font.family: "Roboto"
          font.pixelSize: 14
          font.weight: Font.Medium
          color: sqt.active ? Theme.on_primary : Theme.on_surface
        }

        Text {
          Layout.fillWidth: true
          text: sqt.subtitle
          elide: Text.ElideRight
          font.family: "Roboto"
          font.pixelSize: 12
          color: sqt.active ? Qt.rgba(Theme.on_primary.r, Theme.on_primary.g, Theme.on_primary.b, 0.72) : Theme.on_surface_variant
        }
      }

      // Subtle divider + details chevron zone (opens standalone Settings page)
      Rectangle {
        Layout.preferredWidth: 1
        Layout.preferredHeight: 24
        color: sqt.active ? Qt.rgba(Theme.on_primary.r, Theme.on_primary.g, Theme.on_primary.b, 0.24) : Theme.outline_variant
      }

      Rectangle {
        Layout.preferredWidth: 32
        Layout.preferredHeight: 44
        radius: 16
        color: sqtChevronMouse.containsMouse
          ? (sqt.active ? Qt.rgba(Theme.on_primary.r, Theme.on_primary.g, Theme.on_primary.b, 0.14) : Theme.surface_container_highest)
          : "transparent"

        Text {
          anchors.centerIn: parent
          text: "chevron_right"
          font.family: "Material Symbols Rounded"
          font.pixelSize: 18
          color: sqt.active ? Theme.on_primary : Theme.on_surface_variant
        }

        MouseArea {
          id: sqtChevronMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: sqt.detailsClicked()
        }
      }
    }

    MouseArea {
      id: sqtMainMouse
      anchors.left: parent.left
      anchors.top: parent.top
      anchors.bottom: parent.bottom
      anchors.right: parent.right
      anchors.rightMargin: 44
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: sqt.toggled()
    }
  }

  // =====================================================================
  // MODE 1: COMPACT BAR POPOVER (Quick Control Center - NO power section)
  // =====================================================================
  Loader {
    id: popoverLoader
    anchors.fill: parent
    active: root.mode === "popover"
    visible: active
    sourceComponent: Item {
      readonly property real contentHeight: popoverCol.implicitHeight
      Flickable {
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: popoverCol.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick

        ColumnLayout {
          id: popoverCol
          width: parent.width
          spacing: 12

          // Split quick toggle tiles: Wi-Fi & Bluetooth
          RowLayout {
            Layout.fillWidth: true
            spacing: 8

            SplitQuickTile {
              icon: root.wifiIconFor(root.activeWifiNetwork ? root.activeWifiNetwork.signalStrength : undefined, root.wifiEnabled, !!root.activeWifiNetwork)
              title: "Wi-Fi"
              subtitle: root.wifiSummaryText()
              active: root.wifiEnabled
              onToggled: root.toggleWifi()
              onDetailsClicked: root.openSettingsRequested("wifi")
            }

            SplitQuickTile {
              icon: root.btHeaderIcon()
              title: "Bluetooth"
              subtitle: root.btSummaryText()
              active: root.btPowered
              onToggled: root.toggleBluetooth()
              onDetailsClicked: root.openSettingsRequested("bluetooth")
            }
          }

          // Audio & Display sliders card (M3 Expressive rounded card)
          Rectangle {
            Layout.fillWidth: true
            implicitHeight: slidersCol.implicitHeight + 24
            radius: 20
            color: Theme.surface_container_low

            ColumnLayout {
              id: slidersCol
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.top: parent.top
              anchors.margins: 12
              spacing: 10

              RowLayout {
                Layout.fillWidth: true
                spacing: 10

                ActionButton {
                  icon: root.isMuted ? "volume_off" : (root.volumePct >= 60 ? "volume_up" : (root.volumePct >= 30 ? "volume_down" : "volume_mute"))
                  iconSize: 20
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
                  Layout.preferredWidth: 38
                  horizontalAlignment: Text.AlignRight
                  text: root.volumePct + "%"
                  font.family: "Roboto"
                  font.pixelSize: 13
                  font.weight: Font.Medium
                  color: Theme.on_surface_variant
                }
              }

              Separator {
                Layout.fillWidth: true
                Layout.leftMargin: 42
                visible: root.devicePresent
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: 10
                visible: root.devicePresent

                ActionButton {
                  icon: root.brightness >= 65 ? "light_mode" : (root.brightness >= 30 ? "brightness_medium" : "brightness_low")
                  iconSize: 20
                  enabled: false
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
                  Layout.preferredWidth: 38
                  horizontalAlignment: Text.AlignRight
                  text: root.brightness + "%"
                  font.family: "Roboto"
                  font.pixelSize: 13
                  font.weight: Font.Medium
                  color: Theme.on_surface_variant
                }
              }
            }
          }

          // M3 Expressive segmented group: jump to standalone Connectivity Settings
          ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            // Wi-Fi settings row
            Rectangle {
              Layout.fillWidth: true
              implicitHeight: 58
              topLeftRadius: 16
              topRightRadius: 16
              bottomLeftRadius: 4
              bottomRightRadius: 4
              color: popWifiRowMouse.containsMouse ? Theme.surface_container_high : Theme.surface_container_low

              Behavior on color { ColorAnimation { duration: 130; easing.type: Easing.OutCubic } }

              RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 12

                Rectangle {
                  Layout.preferredWidth: 36
                  Layout.preferredHeight: 36
                  radius: 18
                  color: root.activeWifiNetwork ? Theme.primary : Theme.surface_container_high

                  Text {
                    anchors.centerIn: parent
                    text: root.wifiIconFor(root.activeWifiNetwork ? root.activeWifiNetwork.signalStrength : undefined, root.wifiEnabled, !!root.activeWifiNetwork)
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: 20
                    color: root.activeWifiNetwork ? Theme.on_primary : Theme.on_surface_variant
                  }
                }

                ColumnLayout {
                  Layout.fillWidth: true
                  spacing: 1

                  Text {
                    text: "Wi-Fi settings"
                    font.family: "Roboto"
                    font.pixelSize: 14
                    font.weight: Font.Medium
                    color: Theme.on_surface
                  }

                  Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: {
                      if (!root.wifiEnabled) return "Off"
                      if (root.activeWifiNetwork) {
                        var parts = [root.activeWifiNetwork.name, Math.round((root.activeWifiNetwork.signalStrength || 0) * 100) + "%"]
                        if (root.wifiDetailsActive && root.wifiDetailsActive.band && root.wifiDetailsActive.band !== "--")
                          parts.push(root.wifiDetailsActive.band)
                        return parts.join(" · ")
                      }
                      return root.wifiNetworks.length + " networks nearby"
                    }
                    font.family: "Roboto"
                    font.pixelSize: 12
                    color: Theme.on_surface_variant
                  }
                }

                Text {
                  text: "chevron_right"
                  font.family: "Material Symbols Rounded"
                  font.pixelSize: 20
                  color: Theme.on_surface_variant
                }
              }

              MouseArea {
                id: popWifiRowMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openSettingsRequested("wifi")
              }
            }

            // Bluetooth settings row
            Rectangle {
              Layout.fillWidth: true
              implicitHeight: 58
              topLeftRadius: 4
              topRightRadius: 4
              bottomLeftRadius: 4
              bottomRightRadius: 4
              color: popBtRowMouse.containsMouse ? Theme.surface_container_high : Theme.surface_container_low

              Behavior on color { ColorAnimation { duration: 130; easing.type: Easing.OutCubic } }

              RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 12

                Rectangle {
                  Layout.preferredWidth: 36
                  Layout.preferredHeight: 36
                  radius: 18
                  color: root.btConnectedDevices.length > 0 ? Theme.primary : Theme.surface_container_high

                  Text {
                    anchors.centerIn: parent
                    text: root.btHeaderIcon()
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: 20
                    color: root.btConnectedDevices.length > 0 ? Theme.on_primary : Theme.on_surface_variant
                  }
                }

                ColumnLayout {
                  Layout.fillWidth: true
                  spacing: 1

                  Text {
                    text: "Bluetooth settings"
                    font.family: "Roboto"
                    font.pixelSize: 14
                    font.weight: Font.Medium
                    color: Theme.on_surface
                  }

                  Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: {
                      if (!root.btAvailable) return "No adapter detected"
                      if (!root.btPowered) return root.btPairedDevices.length > 0 ? ("Off · " + root.btPairedDevices.length + " paired") : "Off"
                      return root.btSummaryText()
                    }
                    font.family: "Roboto"
                    font.pixelSize: 12
                    color: Theme.on_surface_variant
                  }
                }

                Text {
                  text: "chevron_right"
                  font.family: "Material Symbols Rounded"
                  font.pixelSize: 20
                  color: Theme.on_surface_variant
                }
              }

              MouseArea {
                id: popBtRowMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openSettingsRequested("bluetooth")
              }
            }

            // Open standalone Settings window row
            Rectangle {
              Layout.fillWidth: true
              implicitHeight: 46
              topLeftRadius: 4
              topRightRadius: 4
              bottomLeftRadius: 16
              bottomRightRadius: 16
              color: popOpenAllMouse.containsMouse ? Theme.surface_container_high : Theme.surface_container_low

              Behavior on color { ColorAnimation { duration: 130; easing.type: Easing.OutCubic } }

              RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 14
                spacing: 10

                Text {
                  text: "tune"
                  font.family: "Material Symbols Rounded"
                  font.pixelSize: 18
                  color: Theme.on_surface_variant
                }

                Text {
                  Layout.fillWidth: true
                  text: "Open connectivity settings"
                  font.family: "Roboto"
                  font.pixelSize: 13
                  font.weight: Font.Medium
                  color: Theme.on_surface
                }

                Text {
                  text: "open_in_new"
                  font.family: "Material Symbols Rounded"
                  font.pixelSize: 16
                  color: Theme.on_surface_variant
                }
              }

              MouseArea {
                id: popOpenAllMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openSettingsRequested("")
              }
            }
          }
        }
      }
    }
  }

  // =====================================================================
  // MODE 2: STANDALONE CONNECTIVITY SETTINGS (two-pane M3 Expressive UI)
  // =====================================================================
  Loader {
    anchors.fill: parent
    active: root.mode === "settings"
    visible: active
    sourceComponent: Item {
      RowLayout {
        anchors.fill: parent
        spacing: 16

        // --- Left Navigation Rail ---
        Rectangle {
          Layout.preferredWidth: 280
          Layout.fillHeight: true
          radius: 24
          color: Theme.surface_container_low

          ColumnLayout {
            anchors.fill: parent
            anchors.margins: 18
            spacing: 12

            ColumnLayout {
              Layout.fillWidth: true
              Layout.leftMargin: 8
              Layout.rightMargin: 8
              Layout.topMargin: 6
              spacing: 3

              Text {
                text: "Settings"
                font.family: "Roboto"
                font.pixelSize: 28
                font.weight: Font.DemiBold
                color: Theme.on_surface
              }

              Text {
                text: "Connectivity"
                font.family: "Roboto"
                font.pixelSize: 14
                color: Theme.on_surface_variant
              }
            }

            Separator { Layout.fillWidth: true; Layout.topMargin: 2; Layout.bottomMargin: 6 }

            // Nav: Wi-Fi
            Rectangle {
              Layout.fillWidth: true
              implicitHeight: 66
              radius: 33
              color: root.activePage === "wifi"
                ? Theme.primary
                : (navWifiMouse.containsMouse ? Theme.surface_container_high : "transparent")

              Behavior on color { ColorAnimation { duration: 140; easing.type: Easing.OutCubic } }

              RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                spacing: 14

                Text {
                  text: root.wifiIconFor(root.activeWifiNetwork ? root.activeWifiNetwork.signalStrength : undefined, root.wifiEnabled, !!root.activeWifiNetwork)
                  font.family: "Material Symbols Rounded"
                  font.pixelSize: 24
                  color: root.activePage === "wifi" ? Theme.on_primary : Theme.on_surface_variant
                }

                ColumnLayout {
                  Layout.fillWidth: true
                  spacing: 2

                  Text {
                    text: "Wi-Fi"
                    font.family: "Roboto"
                    font.pixelSize: 16
                    font.weight: Font.Medium
                    color: root.activePage === "wifi" ? Theme.on_primary : Theme.on_surface
                  }

                  Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: root.wifiSummaryText()
                    font.family: "Roboto"
                    font.pixelSize: 13
                    color: root.activePage === "wifi"
                      ? Qt.rgba(Theme.on_primary.r, Theme.on_primary.g, Theme.on_primary.b, 0.72)
                      : Theme.on_surface_variant
                  }
                }
              }

              MouseArea {
                id: navWifiMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  root.pageRequested("wifi")
                  root.noticeText = ""
                  root.refreshWifiDetails()
                }
              }
            }

            // Nav: Bluetooth
            Rectangle {
              Layout.fillWidth: true
              implicitHeight: 66
              radius: 33
              color: root.activePage === "bluetooth"
                ? Theme.primary
                : (navBtMouse.containsMouse ? Theme.surface_container_high : "transparent")

              Behavior on color { ColorAnimation { duration: 140; easing.type: Easing.OutCubic } }

              RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                spacing: 14

                Text {
                  text: root.btHeaderIcon()
                  font.family: "Material Symbols Rounded"
                  font.pixelSize: 24
                  color: root.activePage === "bluetooth" ? Theme.on_primary : Theme.on_surface_variant
                }

                ColumnLayout {
                  Layout.fillWidth: true
                  spacing: 2

                  Text {
                    text: "Bluetooth"
                    font.family: "Roboto"
                    font.pixelSize: 16
                    font.weight: Font.Medium
                    color: root.activePage === "bluetooth" ? Theme.on_primary : Theme.on_surface
                  }

                  Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: root.btSummaryText()
                    font.family: "Roboto"
                    font.pixelSize: 13
                    color: root.activePage === "bluetooth"
                      ? Qt.rgba(Theme.on_primary.r, Theme.on_primary.g, Theme.on_primary.b, 0.72)
                      : Theme.on_surface_variant
                  }
                }
              }

              MouseArea {
                id: navBtMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  root.pageRequested("bluetooth")
                  root.noticeText = ""
                }
              }
            }

            Item { Layout.fillHeight: true }

            // Backend status summary
            Rectangle {
              Layout.fillWidth: true
              implicitHeight: backendCol.implicitHeight + 20
              radius: 14
              color: Theme.surface_container

              ColumnLayout {
                id: backendCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: 10
                spacing: 4

                RowLayout {
                  spacing: 8
                  Text {
                    text: "dns"
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: 16
                    color: Theme.on_surface_variant
                  }
                  Text {
                    text: root.nmAvailable ? "NetworkManager active" : "Network backend offline"
                    font.family: "Roboto"
                    font.pixelSize: 13
                    color: Theme.on_surface_variant
                  }
                }

                RowLayout {
                  spacing: 8
                  Text {
                    text: "memory"
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: 16
                    color: Theme.on_surface_variant
                  }
                  Text {
                    text: root.btAvailable ? ("BlueZ · " + (root.btAdapter.adapterId || "hci0")) : "BlueZ unavailable"
                    font.family: "Roboto"
                    font.pixelSize: 13
                    color: Theme.on_surface_variant
                  }
                }
              }
            }
          }
        }

        // --- Right Detail Pane ---
        ColumnLayout {
          Layout.fillWidth: true
          Layout.fillHeight: true
          spacing: 12

          // Pane header with page breadcrumb + close button
          RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Text {
              text: root.activePage === "wifi" ? "Network & internet  ›  Wi-Fi" : "Connected devices  ›  Bluetooth"
              font.family: "Roboto"
              font.pixelSize: 14
              font.weight: Font.Medium
              color: Theme.on_surface_variant
            }

            Item { Layout.fillWidth: true }

            ActionButton {
              icon: "refresh"
              size: 38
              iconSize: 20
              spinning: root.activePage === "wifi" ? (root.wifiScanning || root.detailsLoading) : root.btDiscovering
              onClicked: {
                if (root.activePage === "wifi") {
                  root.refreshWifiDetails()
                  if (root.wifiEnabled) root.startWifiScan()
                } else {
                  root.toggleBtScan()
                }
              }
            }

            ActionButton {
              icon: "close"
              size: 38
              iconSize: 20
              onClicked: root.closeRequested()
            }
          }

          // Notice / Error banner
          Rectangle {
            Layout.fillWidth: true
            visible: root.noticeText !== ""
            implicitHeight: noticeRow.implicitHeight + 16
            radius: 14
            color: Theme.surface_container_highest
            border.width: 1
            border.color: Theme.outline

            RowLayout {
              id: noticeRow
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.leftMargin: 14
              anchors.rightMargin: 8
              spacing: 10

              Text {
                text: "info"
                font.family: "Material Symbols Rounded"
                font.pixelSize: 18
                color: Theme.on_surface
              }

              Text {
                Layout.fillWidth: true
                text: root.noticeText
                wrapMode: Text.WordWrap
                font.family: "Roboto"
                font.pixelSize: 13
                color: Theme.on_surface
              }

              ActionButton {
                icon: "close"
                size: 28
                onClicked: root.noticeText = ""
              }
            }
          }

          Flickable {
            id: settingsFlick
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: width
            contentHeight: root.activePage === "wifi" ? wifiPage.implicitHeight : btPage.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick

            Connections {
              target: root
              function onActivePageChanged() { settingsFlick.contentY = 0 }
            }

              // ==============================
              // WI-FI PAGE
              // ==============================
              ColumnLayout {
                id: wifiPage
                width: settingsFlick.width
                visible: opacity > 0.01
                enabled: root.activePage === "wifi"
                opacity: root.activePage === "wifi" ? 1.0 : 0.0
                transform: Translate {
                  y: root.activePage === "wifi" ? 0 : 8
                  Behavior on y { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                }
                spacing: 14

                Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

              // Hero card with master Wi-Fi switch
              Hero {
                Layout.fillWidth: true
                icon: root.wifiIconFor(root.activeWifiNetwork ? root.activeWifiNetwork.signalStrength : undefined, root.wifiEnabled, !!root.activeWifiNetwork)
                active: root.wifiEnabled
                title: "Wi-Fi"
                meta: {
                  if (!root.nmAvailable) return "NetworkManager backend unavailable"
                  if (!root.wifiHardwareEnabled) return "Disabled by hardware switch (rfkill)"
                  if (!root.wifiEnabled) return "Turn on Wi-Fi to see available networks"
                  if (root.activeWifiNetwork)
                    return root.activeWifiNetwork.name + " · " + root.connectivityLabel(Networking.connectivity)
                  return "Disconnected · " + root.wifiNetworks.length + " available"
                }
                trailing: Component {
                  ToggleSwitch {
                    checked: root.wifiEnabled
                    enabled: root.nmAvailable && root.wifiHardwareEnabled
                    onToggled: root.toggleWifi()
                  }
                }
              }

              // Connected network segmented group + expandable details
              ColumnLayout {
                Layout.fillWidth: true
                visible: root.wifiEnabled && root.activeWifiNetwork !== null
                spacing: 2

                SectionHeader {
                  Layout.leftMargin: 8
                  Layout.bottomMargin: 4
                  text: "Current connection"
                }

                Rectangle {
                  Layout.fillWidth: true
                  implicitHeight: activeNetHeader.implicitHeight + 24
                  topLeftRadius: 16
                  topRightRadius: 16
                  bottomLeftRadius: root.showActiveWifiDetails ? 4 : 16
                  bottomRightRadius: root.showActiveWifiDetails ? 4 : 16
                  color: Theme.surface_container_high

                  RowLayout {
                    id: activeNetHeader
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 16
                    anchors.rightMargin: 12
                    spacing: 12

                    Rectangle {
                      Layout.preferredWidth: 40
                      Layout.preferredHeight: 40
                      radius: 20
                      color: Theme.primary

                      Text {
                        anchors.centerIn: parent
                        text: root.wifiIconFor(root.activeWifiNetwork ? root.activeWifiNetwork.signalStrength : 0, true, true)
                        font.family: "Material Symbols Rounded"
                        font.pixelSize: 22
                        color: Theme.on_primary
                      }
                    }

                    ColumnLayout {
                      Layout.fillWidth: true
                      spacing: 2

                    Text {
                      Layout.fillWidth: true
                      elide: Text.ElideRight
                      text: root.activeWifiNetwork ? root.activeWifiNetwork.name : ""
                      font.family: "Roboto"
                      font.pixelSize: 18
                      font.weight: Font.DemiBold
                      color: Theme.on_surface
                    }

                    Text {
                      Layout.fillWidth: true
                      elide: Text.ElideRight
                      text: {
                        if (!root.activeWifiNetwork) return ""
                        var parts = ["Connected", Math.round((root.activeWifiNetwork.signalStrength || 0) * 100) + "%"]
                        parts.push(root.securityLabel(root.activeWifiNetwork.security))
                        if (root.wifiDetailsActive && root.wifiDetailsActive.band && root.wifiDetailsActive.band !== "--")
                          parts.push(root.wifiDetailsActive.band)
                        return parts.join(" · ")
                      }
                      font.family: "Roboto"
                      font.pixelSize: 14
                      color: Theme.on_surface_variant
                    }
                    }

                    PillButton {
                      label: "Disconnect"
                      onClicked: {
                        if (root.activeWifiNetwork)
                          root.activeWifiNetwork.disconnect()
                      }
                    }

                    ActionButton {
                      icon: root.showActiveWifiDetails ? "expand_less" : "expand_more"
                      onClicked: root.showActiveWifiDetails = !root.showActiveWifiDetails
                    }
                  }
                }

                // Detailed telemetry rows (loaded cleanly from nmcli get-details)
                ColumnLayout {
                  Layout.fillWidth: true
                  visible: root.showActiveWifiDetails
                  spacing: 2

                  DetailRow {
                    label: "IPv4 address"
                    value: root.wifiDetailsActive ? root.wifiDetailsActive.ip : "-"
                    monospace: true
                  }
                  DetailRow {
                    label: "Gateway"
                    value: root.wifiDetailsActive ? root.wifiDetailsActive.gateway : "-"
                    monospace: true
                  }
                  DetailRow {
                    label: "DNS servers"
                    value: root.wifiDetailsActive ? root.wifiDetailsActive.dns : "-"
                    monospace: true
                  }
                  DetailRow {
                    label: "Frequency & channel"
                    value: root.wifiDetailsActive
                      ? ((root.wifiDetailsActive.frequency || "-") + (root.wifiDetailsActive.channel ? (" · Ch " + root.wifiDetailsActive.channel) : ""))
                      : "-"
                  }
                  DetailRow {
                    label: "Link rate"
                    value: root.wifiDetailsActive ? (root.wifiDetailsActive.rate || "-") : "-"
                  }
                  DetailRow {
                    label: "Access point (BSSID)"
                    value: root.wifiDetailsActive ? (root.wifiDetailsActive.bssid || "-") : "-"
                    monospace: true
                  }
                  DetailRow {
                    label: "Interface & MAC"
                    value: root.wifiDetailsActive
                      ? (root.wifiDetailsActive.device + " · " + (root.wifiDetailsActive.mac || "-"))
                      : (root.wifiDevice ? (root.wifiDevice.name + " · " + root.wifiDevice.address) : "-")
                    monospace: true
                  }

                  // Auto-connect switch + Forget action row
                  Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 64
                    topLeftRadius: 4
                    topRightRadius: 4
                    bottomLeftRadius: 16
                    bottomRightRadius: 16
                    color: Theme.surface_container_low

                    RowLayout {
                      anchors.fill: parent
                      anchors.leftMargin: 20
                      anchors.rightMargin: 16
                      spacing: 14

                      ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Text {
                          text: "Auto-connect"
                          font.family: "Roboto"
                          font.pixelSize: 15
                          font.weight: Font.Medium
                          color: Theme.on_surface
                        }
                        Text {
                          text: "Reconnect automatically when in range"
                          font.family: "Roboto"
                          font.pixelSize: 13
                          color: Theme.on_surface_variant
                        }
                      }

                      ToggleSwitch {
                        checked: root.wifiDetailsActive ? root.wifiDetailsActive.autoconnect === true : false
                        enabled: !!(root.wifiDetailsActive && root.wifiDetailsActive.uuid)
                        onToggled: function(on) {
                          if (root.wifiDetailsActive && root.wifiDetailsActive.uuid)
                            root.setSavedAutoconnect(root.wifiDetailsActive.uuid, on)
                        }
                      }

                      PillButton {
                        label: (root.wifiDetailsActive && root.confirmForgetUuid === root.wifiDetailsActive.uuid) ? "Confirm forget" : "Forget"
                        icon: "delete"
                        enabled: !!(root.wifiDetailsActive && root.wifiDetailsActive.uuid)
                        onClicked: {
                          if (root.wifiDetailsActive && root.wifiDetailsActive.uuid)
                            root.forgetSavedProfile(root.wifiDetailsActive.uuid)
                        }
                      }
                    }
                  }
                }
              }

              // Available networks segmented list
              ColumnLayout {
                Layout.fillWidth: true
                visible: root.wifiEnabled
                spacing: 2

                RowLayout {
                  Layout.fillWidth: true
                  Layout.leftMargin: 8
                  Layout.rightMargin: 4
                  Layout.bottomMargin: 4
                  spacing: 8

                  SectionHeader { text: "Available networks" }
                  Text {
                    text: root.wifiScanning ? "Scanning…" : (root.wifiNetworks.length + " found")
                    font.family: "Roboto"
                    font.pixelSize: 11
                    color: Theme.on_surface_variant
                  }
                  Item { Layout.fillWidth: true }
                  PillButton {
                    label: root.wifiScanning ? "Stop scan" : "Scan"
                    icon: root.wifiScanning ? "stop" : "radar"
                    buttonHeight: 34
                    onClicked: root.rescanWifi()
                  }
                }

                // Empty state when no networks listed
                Rectangle {
                  Layout.fillWidth: true
                  visible: root.wifiNetworks.length === 0
                  implicitHeight: 68
                  radius: 16
                  color: Theme.surface_container_low

                  Text {
                    anchors.centerIn: parent
                    text: root.wifiScanning ? "Searching for nearby Wi-Fi networks…" : "No networks visible. Click Scan to search."
                    font.family: "Roboto"
                    font.pixelSize: 13
                    color: Theme.on_surface_variant
                  }
                }

                Repeater {
                  model: root.wifiNetworks

                  delegate: Rectangle {
                    id: netCard
                    required property var modelData
                    required property int index

                    readonly property bool isExpanded: root.expandedWifiSsid === modelData.name
                    readonly property bool isOpen: root.isOpenSecurity(modelData.security)
                    readonly property bool isEnterprise: root.isEnterpriseSecurity(modelData.security)
                    readonly property var meta: root.wifiVisibleMeta[modelData.name] || null

                    Layout.fillWidth: true
                    implicitHeight: netCol.implicitHeight + 22
                    topLeftRadius: root.segRadius(index, root.wifiNetworks.length, true)
                    topRightRadius: root.segRadius(index, root.wifiNetworks.length, true)
                    bottomLeftRadius: root.segRadius(index, root.wifiNetworks.length, false)
                    bottomRightRadius: root.segRadius(index, root.wifiNetworks.length, false)
                    color: modelData.connected
                      ? Theme.surface_container_high
                      : (netHoverMouse.containsMouse ? Theme.surface_container_high : Theme.surface_container_low)

                    Behavior on color { ColorAnimation { duration: 120; easing.type: Easing.OutCubic } }

                    ColumnLayout {
                      id: netCol
                      anchors.left: parent.left
                      anchors.right: parent.right
                      anchors.top: parent.top
                      anchors.margins: 8
                      spacing: 8

                      Item {
                        Layout.fillWidth: true
                        implicitHeight: netRow.implicitHeight

                        MouseArea {
                          id: netHoverMouse
                          anchors.fill: parent
                          hoverEnabled: true
                          cursorShape: Qt.PointingHandCursor
                          onClicked: root.handleWifiRowClick(netCard.modelData)
                        }

                        RowLayout {
                          id: netRow
                          anchors.left: parent.left
                          anchors.right: parent.right
                          anchors.verticalCenter: parent.verticalCenter
                          anchors.leftMargin: 8
                          anchors.rightMargin: 6
                          spacing: 12

                          Text {
                            text: root.wifiIconFor(netCard.modelData.signalStrength, true, netCard.modelData.connected)
                            font.family: "Material Symbols Rounded"
                            font.pixelSize: 24
                            color: netCard.modelData.connected ? Theme.primary : Theme.on_surface_variant
                          }

                          ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            Text {
                              Layout.fillWidth: true
                              elide: Text.ElideRight
                              text: netCard.modelData.name
                              font.family: "Roboto"
                              font.pixelSize: 16
                              font.weight: netCard.modelData.connected ? Font.DemiBold : Font.Medium
                              color: Theme.on_surface
                            }

                            Text {
                              Layout.fillWidth: true
                              elide: Text.ElideRight
                              text: {
                                var parts = []
                                if (netCard.modelData.stateChanging) parts.push(root.connectionStateLabel(netCard.modelData.state))
                                else if (netCard.modelData.connected) parts.push("Connected")
                                else if (netCard.modelData.known) parts.push("Saved")
                                parts.push(root.securityLabel(netCard.modelData.security))
                                parts.push(Math.round((netCard.modelData.signalStrength || 0) * 100) + "%")
                                if (netCard.meta && netCard.meta.frequency)
                                  parts.push(netCard.meta.frequency)
                                return parts.join(" · ")
                              }
                              font.family: "Roboto"
                              font.pixelSize: 14
                              color: Theme.on_surface_variant
                            }
                          }

                          Text {
                            visible: !netCard.isOpen
                            text: "lock"
                            font.family: "Material Symbols Rounded"
                            font.pixelSize: 18
                            color: Theme.on_surface_variant
                          }

                          PillButton {
                            label: netCard.modelData.connected
                              ? "Disconnect"
                              : (netCard.modelData.known || netCard.isOpen ? "Connect" : (netCard.isExpanded ? "Close" : "Join"))
                            filled: !netCard.modelData.connected && netCard.modelData.known
                            buttonHeight: 34
                            onClicked: {
                              if (netCard.modelData.connected)
                                netCard.modelData.disconnect()
                              else
                                root.handleWifiRowClick(netCard.modelData)
                            }
                          }
                        }
                      }

                      // Inline credential drawer (PSK or Enterprise 802.1X)
                      Rectangle {
                        Layout.fillWidth: true
                        visible: netCard.isExpanded && !netCard.modelData.connected && !netCard.isOpen
                        implicitHeight: credCol.implicitHeight + 20
                        radius: 12
                        color: Theme.surface_container

                        ColumnLayout {
                          id: credCol
                          anchors.left: parent.left
                          anchors.right: parent.right
                          anchors.verticalCenter: parent.verticalCenter
                          anchors.margins: 10
                          spacing: 8

                          TextField {
                            visible: netCard.isEnterprise
                            Layout.fillWidth: true
                            leftPadding: 12
                            rightPadding: 12
                            topPadding: 8
                            bottomPadding: 8
                            placeholderText: "Identity / username (802.1X PEAP)"
                            text: root.wifiIdentityInput
                            onTextChanged: root.wifiIdentityInput = text
                            font.family: "Roboto"
                            font.pixelSize: 13
                            color: Theme.on_surface
                            placeholderTextColor: Theme.on_surface_variant
                            background: Rectangle {
                              radius: 10
                              color: Theme.surface_container_low
                              border.width: 1
                              border.color: parent.activeFocus ? Theme.primary : Theme.outline_variant
                            }
                          }

                          RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            TextField {
                              Layout.fillWidth: true
                              leftPadding: 12
                              rightPadding: 12
                              topPadding: 8
                              bottomPadding: 8
                              placeholderText: netCard.isEnterprise ? "Password" : "Wi-Fi password"
                              echoMode: root.showPasswordText ? TextInput.Normal : TextInput.Password
                              text: root.wifiPasswordInput
                              onTextChanged: root.wifiPasswordInput = text
                              onAccepted: root.submitWifiCredentials(netCard.modelData)
                              font.family: "Roboto"
                              font.pixelSize: 13
                              color: Theme.on_surface
                              placeholderTextColor: Theme.on_surface_variant
                              background: Rectangle {
                                radius: 10
                                color: Theme.surface_container_low
                                border.width: 1
                                border.color: parent.activeFocus ? Theme.primary : Theme.outline_variant
                              }
                            }

                            ActionButton {
                              icon: root.showPasswordText ? "visibility_off" : "visibility"
                              onClicked: root.showPasswordText = !root.showPasswordText
                            }

                            PillButton {
                              label: "Connect"
                              filled: true
                              onClicked: root.submitWifiCredentials(netCard.modelData)
                            }
                          }
                        }
                      }

                      // Quick inline metadata when active network row is expanded
                      Rectangle {
                        Layout.fillWidth: true
                        visible: netCard.isExpanded && netCard.modelData.connected && netCard.meta !== null
                        implicitHeight: 36
                        radius: 10
                        color: Theme.surface_container

                        Text {
                          anchors.verticalCenter: parent.verticalCenter
                          anchors.left: parent.left
                          anchors.leftMargin: 12
                          anchors.right: parent.right
                          anchors.rightMargin: 12
                          elide: Text.ElideRight
                          text: netCard.meta ? ("Ch " + netCard.meta.channel + " · " + netCard.meta.frequency + " · " + netCard.meta.rate + " · " + netCard.meta.bssid) : ""
                          font.family: "Mononoki Nerd Font"
                          font.pixelSize: 11
                          color: Theme.on_surface_variant
                        }
                      }
                    }
                  }
                }
              }

              // Saved networks (not currently active)
              ColumnLayout {
                Layout.fillWidth: true
                visible: root.inactiveSavedProfiles.length > 0
                spacing: 2

                Rectangle {
                  Layout.fillWidth: true
                  implicitHeight: 50
                  topLeftRadius: 16
                  topRightRadius: 16
                  bottomLeftRadius: root.showSavedNetworks ? 4 : 16
                  bottomRightRadius: root.showSavedNetworks ? 4 : 16
                  color: savedToggleMouse.containsMouse ? Theme.surface_container_high : Theme.surface_container_low

                  RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 12
                    spacing: 12

                    Text {
                      text: "history"
                      font.family: "Material Symbols Rounded"
                      font.pixelSize: 20
                      color: Theme.on_surface_variant
                    }

                    ColumnLayout {
                      Layout.fillWidth: true
                      spacing: 1
                      Text {
                        text: "Saved networks"
                        font.family: "Roboto"
                        font.pixelSize: 14
                        font.weight: Font.Medium
                        color: Theme.on_surface
                      }
                      Text {
                        text: root.inactiveSavedProfiles.length + " saved profiles"
                        font.family: "Roboto"
                        font.pixelSize: 12
                        color: Theme.on_surface_variant
                      }
                    }

                    Text {
                      text: root.showSavedNetworks ? "expand_less" : "expand_more"
                      font.family: "Material Symbols Rounded"
                      font.pixelSize: 20
                      color: Theme.on_surface_variant
                    }
                  }

                  MouseArea {
                    id: savedToggleMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.showSavedNetworks = !root.showSavedNetworks
                  }
                }

                Repeater {
                  model: root.showSavedNetworks ? root.inactiveSavedProfiles : []

                  delegate: Rectangle {
                    required property var modelData
                    required property int index

                    Layout.fillWidth: true
                    implicitHeight: 54
                    topLeftRadius: 4
                    topRightRadius: 4
                    bottomLeftRadius: index === root.inactiveSavedProfiles.length - 1 ? 16 : 4
                    bottomRightRadius: index === root.inactiveSavedProfiles.length - 1 ? 16 : 4
                    color: Theme.surface_container_low

                    RowLayout {
                      anchors.fill: parent
                      anchors.leftMargin: 16
                      anchors.rightMargin: 12
                      spacing: 10

                      ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                          Layout.fillWidth: true
                          elide: Text.ElideRight
                          text: modelData.name || modelData.ssid
                          font.family: "Roboto"
                          font.pixelSize: 13
                          font.weight: Font.Medium
                          color: Theme.on_surface
                        }

                        Text {
                          text: root.savedSecurityLabel(modelData.security) + " · Auto-connect " + (modelData.autoconnect ? "on" : "off")
                          font.family: "Roboto"
                          font.pixelSize: 11
                          color: Theme.on_surface_variant
                        }
                      }

                      ActionButton {
                        icon: modelData.autoconnect ? "sync" : "sync_disabled"
                        size: 30
                        onClicked: root.setSavedAutoconnect(modelData.uuid, !modelData.autoconnect)
                      }

                      PillButton {
                        label: root.confirmForgetUuid === modelData.uuid ? "Confirm" : "Forget"
                        buttonHeight: 28
                        onClicked: root.forgetSavedProfile(modelData.uuid)
                      }
                    }
                  }
                }
              }

              // More Wi-Fi options
              ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                SectionHeader {
                  Layout.leftMargin: 8
                  Layout.bottomMargin: 4
                  text: "Network tools"
                }

                Rectangle {
                  Layout.fillWidth: true
                  implicitHeight: 52
                  topLeftRadius: 16
                  topRightRadius: 16
                  bottomLeftRadius: 4
                  bottomRightRadius: 4
                  color: checkConnMouse.containsMouse ? Theme.surface_container_high : Theme.surface_container_low

                  RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 14
                    spacing: 12

                    Text {
                      text: "network_check"
                      font.family: "Material Symbols Rounded"
                      font.pixelSize: 20
                      color: Theme.on_surface_variant
                    }

                    ColumnLayout {
                      Layout.fillWidth: true
                      spacing: 1
                      Text {
                        text: "Check internet connectivity"
                        font.family: "Roboto"
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        color: Theme.on_surface
                      }
                      Text {
                        text: root.connectivityLabel(Networking.connectivity)
                        font.family: "Roboto"
                        font.pixelSize: 11
                        color: Theme.on_surface_variant
                      }
                    }

                    PillButton {
                      label: "Check"
                      enabled: Networking.canCheckConnectivity
                      buttonHeight: 28
                      onClicked: {
                        Networking.checkConnectivity()
                        root.refreshWifiDetails()
                      }
                    }
                  }

                  MouseArea {
                    id: checkConnMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.NoButton
                  }
                }

                Rectangle {
                  Layout.fillWidth: true
                  implicitHeight: 52
                  topLeftRadius: 4
                  topRightRadius: 4
                  bottomLeftRadius: 16
                  bottomRightRadius: 16
                  color: advNmMouse.containsMouse ? Theme.surface_container_high : Theme.surface_container_low

                  RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 14
                    spacing: 12

                    Text {
                      text: "settings_ethernet"
                      font.family: "Material Symbols Rounded"
                      font.pixelSize: 20
                      color: Theme.on_surface_variant
                    }

                    ColumnLayout {
                      Layout.fillWidth: true
                      spacing: 1
                      Text {
                        text: "Advanced connection editor"
                        font.family: "Roboto"
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        color: Theme.on_surface
                      }
                      Text {
                        text: "Static IP, VPN, proxy, or custom EAP certificates (nm-connection-editor)"
                        font.family: "Roboto"
                        font.pixelSize: 11
                        color: Theme.on_surface_variant
                      }
                    }

                    Text {
                      text: "open_in_new"
                      font.family: "Material Symbols Rounded"
                      font.pixelSize: 18
                      color: Theme.on_surface_variant
                    }
                  }

                  MouseArea {
                    id: advNmMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.launchDetached(["nm-connection-editor"])
                  }
                }
              }

              Item { Layout.preferredHeight: 8 }
            }

              // ==============================
              // BLUETOOTH PAGE
              // ==============================
              ColumnLayout {
                id: btPage
                width: settingsFlick.width
                visible: opacity > 0.01
                enabled: root.activePage === "bluetooth"
                opacity: root.activePage === "bluetooth" ? 1.0 : 0.0
                transform: Translate {
                  y: root.activePage === "bluetooth" ? 0 : 8
                  Behavior on y { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                }
                spacing: 14

                Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

              Hero {
                Layout.fillWidth: true
                icon: root.btHeaderIcon()
                active: root.btPowered
                title: "Bluetooth"
                meta: root.btAdapter
                  ? (root.btAdapterStateLabel() + " · " + (root.btPowered ? (root.btConnectedDevices.length + " connected · " + root.btPairedDevices.length + " paired") : "Turn on to connect devices"))
                  : "No Bluetooth adapter available"
                trailing: Component {
                  ToggleSwitch {
                    checked: root.btPowered
                    enabled: root.btAvailable
                    onToggled: root.toggleBluetooth()
                  }
                }
              }

              // Adapter controls segmented group
              ColumnLayout {
                Layout.fillWidth: true
                visible: root.btAvailable && root.btPowered
                spacing: 2

                SectionHeader {
                  Layout.leftMargin: 8
                  Layout.bottomMargin: 4
                  text: "Adapter controls"
                }

                Rectangle {
                  Layout.fillWidth: true
                  implicitHeight: 54
                  topLeftRadius: 16
                  topRightRadius: 16
                  bottomLeftRadius: 4
                  bottomRightRadius: 4
                  color: Theme.surface_container_low

                  RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 14
                    spacing: 12

                    Text {
                      text: "radar"
                      font.family: "Material Symbols Rounded"
                      font.pixelSize: 20
                      color: Theme.on_surface_variant
                    }

                    ColumnLayout {
                      Layout.fillWidth: true
                      spacing: 1
                      Text {
                        text: "Device discovery"
                        font.family: "Roboto"
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        color: Theme.on_surface
                      }
                      Text {
                        text: root.btDiscovering ? "Scanning for nearby Bluetooth devices…" : "Start a scan to discover new devices"
                        font.family: "Roboto"
                        font.pixelSize: 11
                        color: Theme.on_surface_variant
                      }
                    }

                    PillButton {
                      label: root.btDiscovering ? "Stop" : "Scan"
                      icon: root.btDiscovering ? "stop" : "bluetooth_searching"
                      filled: root.btDiscovering
                      buttonHeight: 28
                      onClicked: root.toggleBtScan()
                    }
                  }
                }

                Rectangle {
                  Layout.fillWidth: true
                  implicitHeight: 54
                  topLeftRadius: 4
                  topRightRadius: 4
                  bottomLeftRadius: 4
                  bottomRightRadius: 4
                  color: Theme.surface_container_low

                  RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 14
                    spacing: 12

                    Text {
                      text: "visibility"
                      font.family: "Material Symbols Rounded"
                      font.pixelSize: 20
                      color: Theme.on_surface_variant
                    }

                    ColumnLayout {
                      Layout.fillWidth: true
                      spacing: 1
                      Text {
                        text: "Discoverable"
                        font.family: "Roboto"
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        color: Theme.on_surface
                      }
                      Text {
                        text: root.btAdapter && root.btAdapter.discoverable
                          ? "Visible to nearby devices"
                          : "Hidden from nearby device scans"
                        font.family: "Roboto"
                        font.pixelSize: 11
                        color: Theme.on_surface_variant
                      }
                    }

                    ToggleSwitch {
                      checked: root.btAdapter ? root.btAdapter.discoverable : false
                      enabled: root.btPowered
                      onToggled: function(on) { if (root.btAdapter) root.btAdapter.discoverable = on }
                    }
                  }
                }

                Rectangle {
                  Layout.fillWidth: true
                  implicitHeight: 54
                  topLeftRadius: 4
                  topRightRadius: 4
                  bottomLeftRadius: 16
                  bottomRightRadius: 16
                  color: Theme.surface_container_low

                  RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 14
                    spacing: 12

                    Text {
                      text: "link"
                      font.family: "Material Symbols Rounded"
                      font.pixelSize: 20
                      color: Theme.on_surface_variant
                    }

                    ColumnLayout {
                      Layout.fillWidth: true
                      spacing: 1
                      Text {
                        text: "Pairable"
                        font.family: "Roboto"
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        color: Theme.on_surface
                      }
                      Text {
                        text: "Allow other devices to initiate pairing"
                        font.family: "Roboto"
                        font.pixelSize: 11
                        color: Theme.on_surface_variant
                      }
                    }

                    ToggleSwitch {
                      checked: root.btAdapter ? root.btAdapter.pairable : false
                      enabled: root.btPowered
                      onToggled: function(on) { if (root.btAdapter) root.btAdapter.pairable = on }
                    }
                  }
                }
              }

              // Paired / saved Bluetooth devices (visible even while powered off so user can inspect)
              ColumnLayout {
                Layout.fillWidth: true
                visible: root.btPairedDevices.length > 0
                spacing: 2

                SectionHeader {
                  Layout.leftMargin: 8
                  Layout.bottomMargin: 4
                  text: "Your devices"
                }

                Repeater {
                  model: root.btPairedDevices

                  delegate: Rectangle {
                    id: btCard
                    required property var modelData
                    required property int index

                    readonly property bool isExpanded: root.expandedBtAddress === modelData.address

                    Layout.fillWidth: true
                    implicitHeight: btCardCol.implicitHeight + 22
                    topLeftRadius: root.segRadius(index, root.btPairedDevices.length, true)
                    topRightRadius: root.segRadius(index, root.btPairedDevices.length, true)
                    bottomLeftRadius: root.segRadius(index, root.btPairedDevices.length, false)
                    bottomRightRadius: root.segRadius(index, root.btPairedDevices.length, false)
                    color: modelData.connected ? Theme.surface_container_high : Theme.surface_container_low

                    ColumnLayout {
                      id: btCardCol
                      anchors.left: parent.left
                      anchors.right: parent.right
                      anchors.top: parent.top
                      anchors.margins: 8
                      spacing: 8

                      RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 6
                        Layout.rightMargin: 4
                        spacing: 12

                        Rectangle {
                          Layout.preferredWidth: 44
                          Layout.preferredHeight: 44
                          radius: 22
                          color: btCard.modelData.connected ? Theme.primary : Theme.surface_container_high

                          Text {
                            anchors.centerIn: parent
                            text: root.btIconFor(btCard.modelData)
                            font.family: "Material Symbols Rounded"
                            font.pixelSize: 22
                            color: btCard.modelData.connected ? Theme.on_primary : Theme.on_surface_variant
                          }
                        }

                        ColumnLayout {
                          Layout.fillWidth: true
                          spacing: 2

                          Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: btCard.modelData.name || btCard.modelData.deviceName || btCard.modelData.address
                            font.family: "Roboto"
                            font.pixelSize: 16
                            font.weight: btCard.modelData.connected ? Font.DemiBold : Font.Medium
                            color: Theme.on_surface
                          }

                          Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: root.btDeviceStateText(btCard.modelData) + " · " + btCard.modelData.address
                            font.family: "Roboto"
                            font.pixelSize: 14
                            color: Theme.on_surface_variant
                          }
                        }

                        PillButton {
                          label: btCard.modelData.connected ? "Disconnect" : "Connect"
                          filled: !btCard.modelData.connected && root.btPowered
                          enabled: root.btPowered
                          buttonHeight: 34
                          onClicked: {
                            if (btCard.modelData.connected) btCard.modelData.disconnect()
                            else btCard.modelData.connect()
                          }
                        }

                        ActionButton {
                          icon: btCard.isExpanded ? "expand_less" : "settings"
                          size: 36
                          iconSize: 20
                          onClicked: {
                            if (btCard.isExpanded) {
                              root.expandedBtAddress = ""
                              root.btRenameAddress = ""; root.btRenameInput = ""
                            } else {
                              root.expandedBtAddress = btCard.modelData.address
                              root.btRenameAddress = ""; root.btRenameInput = ""
                            }
                          }
                        }
                      }

                      // Expanded per-device settings (alias, trusted, blocked, wakeAllowed, forget)
                      Rectangle {
                        Layout.fillWidth: true
                        visible: btCard.isExpanded
                        implicitHeight: btDetCol.implicitHeight + 20
                        radius: 12
                        color: Theme.surface_container

                        ColumnLayout {
                          id: btDetCol
                          anchors.left: parent.left
                          anchors.right: parent.right
                          anchors.verticalCenter: parent.verticalCenter
                          anchors.margins: 10
                          spacing: 8

                          RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            Text {
                              text: "Advertised name"
                              font.family: "Roboto"
                              font.pixelSize: 12
                              color: Theme.on_surface_variant
                            }
                            Item { Layout.fillWidth: true }
                            Text {
                              text: btCard.modelData.deviceName || "-"
                              font.family: "Roboto"
                              font.pixelSize: 12
                              color: Theme.on_surface
                            }
                          }

                          // Inline alias rename
                          RowLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            visible: root.btRenameAddress === btCard.modelData.address

                            TextField {
                              Layout.fillWidth: true
                              leftPadding: 10
                              rightPadding: 10
                              topPadding: 6
                              bottomPadding: 6
                              placeholderText: "Device alias"
                              text: root.btRenameInput
                              onTextChanged: root.btRenameInput = text
                              font.family: "Roboto"
                              font.pixelSize: 12
                              color: Theme.on_surface
                              placeholderTextColor: Theme.on_surface_variant
                              background: Rectangle {
                                radius: 8
                                color: Theme.surface_container_low
                                border.width: 1
                                border.color: parent.activeFocus ? Theme.primary : Theme.outline_variant
                              }
                            }

                            PillButton {
                              label: "Save"
                              filled: true
                              buttonHeight: 28
                              onClicked: {
                                btCard.modelData.name = root.btRenameInput.trim()
                                root.btRenameAddress = ""; root.btRenameInput = ""
                              }
                            }
                          }

                          Separator { Layout.fillWidth: true }

                          RowLayout {
                            Layout.fillWidth: true
                            Text {
                              Layout.fillWidth: true
                              text: "Trusted (auto-reconnect)"
                              font.family: "Roboto"
                              font.pixelSize: 13
                              color: Theme.on_surface
                            }
                            ToggleSwitch {
                              checked: btCard.modelData.trusted
                              onToggled: function(on) { btCard.modelData.trusted = on }
                            }
                          }

                          RowLayout {
                            Layout.fillWidth: true
                            Text {
                              Layout.fillWidth: true
                              text: "Blocked"
                              font.family: "Roboto"
                              font.pixelSize: 13
                              color: Theme.on_surface
                            }
                            ToggleSwitch {
                              checked: btCard.modelData.blocked
                              onToggled: function(on) { btCard.modelData.blocked = on }
                            }
                          }

                          RowLayout {
                            Layout.fillWidth: true
                            Text {
                              Layout.fillWidth: true
                              text: "Allow wake from suspend"
                              font.family: "Roboto"
                              font.pixelSize: 13
                              color: Theme.on_surface
                            }
                            ToggleSwitch {
                              checked: btCard.modelData.wakeAllowed
                              onToggled: function(on) { btCard.modelData.wakeAllowed = on }
                            }
                          }

                          Separator { Layout.fillWidth: true }

                          RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            PillButton {
                              label: root.btRenameAddress === btCard.modelData.address ? "Cancel rename" : "Rename"
                              icon: "edit"
                              buttonHeight: 28
                              onClicked: {
                                if (root.btRenameAddress === btCard.modelData.address) {
                                  root.btRenameAddress = ""; root.btRenameInput = ""
                                } else {
                                  root.btRenameAddress = btCard.modelData.address
                                  root.btRenameInput = btCard.modelData.name || btCard.modelData.deviceName || ""
                                }
                              }
                            }

                            Item { Layout.fillWidth: true }

                            PillButton {
                              label: root.confirmForgetBtAddress === btCard.modelData.address ? "Confirm forget" : "Forget"
                              icon: "delete"
                              buttonHeight: 28
                              onClicked: root.forgetBtDevice(btCard.modelData)
                            }
                          }
                        }
                      }
                    }
                  }
                }
              }

              // Available (unpaired) Bluetooth devices
              ColumnLayout {
                Layout.fillWidth: true
                visible: root.btAvailable && root.btPowered
                spacing: 2

                RowLayout {
                  Layout.fillWidth: true
                  Layout.leftMargin: 8
                  Layout.rightMargin: 4
                  Layout.bottomMargin: 4
                  spacing: 8

                  SectionHeader { text: "Available devices" }
                  Text {
                    text: root.btAvailableDevices.length + " found"
                    font.family: "Roboto"
                    font.pixelSize: 11
                    color: Theme.on_surface_variant
                  }
                  Item { Layout.fillWidth: true }
                  PillButton {
                    label: root.showUnnamedBtDevices ? "Hide unnamed" : "Show unnamed"
                    buttonHeight: 26
                    onClicked: root.showUnnamedBtDevices = !root.showUnnamedBtDevices
                  }
                }

                Rectangle {
                  Layout.fillWidth: true
                  visible: root.btAvailableDevices.length === 0
                  implicitHeight: 62
                  radius: 16
                  color: Theme.surface_container_low

                  Text {
                    anchors.centerIn: parent
                    text: root.btDiscovering ? "Scanning for nearby devices…" : "No new devices discovered. Start a scan above."
                    font.family: "Roboto"
                    font.pixelSize: 13
                    color: Theme.on_surface_variant
                  }
                }

                Repeater {
                  model: root.btAvailableDevices

                  delegate: Rectangle {
                    id: availBtCard
                    required property var modelData
                    required property int index

                    Layout.fillWidth: true
                    implicitHeight: 68
                    topLeftRadius: root.segRadius(index, root.btAvailableDevices.length, true)
                    topRightRadius: root.segRadius(index, root.btAvailableDevices.length, true)
                    bottomLeftRadius: root.segRadius(index, root.btAvailableDevices.length, false)
                    bottomRightRadius: root.segRadius(index, root.btAvailableDevices.length, false)
                    color: Theme.surface_container_low

                    RowLayout {
                      anchors.fill: parent
                      anchors.leftMargin: 18
                      anchors.rightMargin: 14
                      spacing: 14

                      Text {
                        text: root.btIconFor(availBtCard.modelData)
                        font.family: "Material Symbols Rounded"
                        font.pixelSize: 24
                        color: Theme.on_surface_variant
                      }

                      ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                          Layout.fillWidth: true
                          elide: Text.ElideRight
                          text: availBtCard.modelData.name || availBtCard.modelData.deviceName || availBtCard.modelData.address
                          font.family: "Roboto"
                          font.pixelSize: 16
                          font.weight: Font.Medium
                          color: Theme.on_surface
                        }

                        Text {
                          text: root.btDeviceStateText(availBtCard.modelData) + " · " + availBtCard.modelData.address
                          font.family: "Roboto"
                          font.pixelSize: 14
                          color: Theme.on_surface_variant
                        }
                      }

                      PillButton {
                        label: availBtCard.modelData.pairing ? "Cancel" : "Pair"
                        filled: !availBtCard.modelData.pairing
                        buttonHeight: 34
                        onClicked: {
                          if (availBtCard.modelData.pairing) availBtCard.modelData.cancelPair()
                          else availBtCard.modelData.pair()
                        }
                      }
                    }
                  }
                }
              }

              // Pairing limitation transparency + external BlueZ agent fallback
              Rectangle {
                Layout.fillWidth: true
                implicitHeight: agentRow.implicitHeight + 24
                radius: 16
                color: Theme.surface_container_low
                border.width: 1
                border.color: Theme.outline_variant

                RowLayout {
                  id: agentRow
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  anchors.margins: 14
                  spacing: 12

                  Text {
                    text: "shield"
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: 20
                    color: Theme.on_surface_variant
                  }

                  ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                      text: "Authenticated pairing (PIN / passkey)"
                      font.family: "Roboto"
                      font.pixelSize: 13
                      font.weight: Font.Medium
                      color: Theme.on_surface
                    }
                    Text {
                      Layout.fillWidth: true
                      wrapMode: Text.WordWrap
                      text: "Quickshell 0.3.0 handles non-authenticated pairing directly via BlueZ. Devices requiring a PIN or passkey confirmation need an external BlueZ agent."
                      font.family: "Roboto"
                      font.pixelSize: 11
                      color: Theme.on_surface_variant
                    }
                  }

                  PillButton {
                    label: "Open Blueman"
                    icon: "open_in_new"
                    buttonHeight: 30
                    onClicked: root.launchDetached(["blueman-manager"])
                  }
                }
              }

              // Powered-off card
              Rectangle {
                Layout.fillWidth: true
                visible: root.btAvailable && !root.btPowered
                implicitHeight: 92
                radius: 20
                color: Theme.surface_container_low

                ColumnLayout {
                  anchors.centerIn: parent
                  spacing: 8

                  Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: "Bluetooth is turned off"
                    font.family: "Roboto"
                    font.pixelSize: 14
                    font.weight: Font.Medium
                    color: Theme.on_surface
                  }

                  PillButton {
                    Layout.alignment: Qt.AlignHCenter
                    label: "Turn on Bluetooth"
                    icon: "bluetooth"
                    filled: true
                    onClicked: root.toggleBluetooth()
                  }
                }
              }

              Item { Layout.preferredHeight: 8 }
            }
          }
        }
      }
    }
  }
}
