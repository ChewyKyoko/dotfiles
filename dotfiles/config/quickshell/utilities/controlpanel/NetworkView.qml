import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.utilities.controlpanel
import qs.theme as ThemeModule

Item {
  id: root
  anchors.fill: parent

  readonly property string scriptDir: Quickshell.shellPath("scripts")
  property var panelRoot: null
  property bool pendingRefresh: false
  property bool connectCancelled: false

  Timer {
    interval: 4000
    repeat: true
    running: root.panelRoot ? root.panelRoot.panelVisible : false
    onTriggered: root.refreshState()
  }
  property bool wifiEnabled: true
  property var activeConnection: null
  property var networks: []
  property string statusMessage: ""
  property bool isScanning: false
  property bool wasScanning: false
  property double lastScanTime: 0

  property string passwordSsid: ""
  property string identityText: ""
  property bool isEnterprise: false
  property string passwordText: ""
  property bool showPasswordText: false
  property string passwordError: ""
  property bool isConnecting: false
  property string connectingSsid: ""
  property bool connectingEnterprise: false
  property Item activeIdentityInput: null
  property Item activePasswordInput: null
  property Item activeShowPwBtn: null
  property Item activeConnectBtn: null
  property Item activeCancelBtn: null
  property int promptFocusIndex: 0 // 0: Username, 1: Password, 2: Show/Hide, 3: Connect, 4: Cancel

  readonly property bool hasActiveInput: passwordSsid !== ""
  readonly property bool canSubmit: passwordText.length > 0 && (!isEnterprise || identityText.length > 0) && !isConnecting

  onActiveFocusSectionChanged: {
    if (activeFocusSection && scrollArea.contentItem) {
      scrollArea.contentItem.contentY = 0
    } else if (!activeFocusSection) {
      blurInput()
    }
  }

  function setPromptFocus(idx) {
    if (passwordSsid === "") return
    promptFocusIndex = (idx % 5 + 5) % 5
    if (!isEnterprise && promptFocusIndex === 0) promptFocusIndex = 1
    if (promptFocusIndex === 0) {
      if (activeIdentityInput) {
        activeIdentityInput.focus = true
        activeIdentityInput.forceActiveFocus()
      }
    } else if (promptFocusIndex === 1) {
      if (activePasswordInput) {
        activePasswordInput.focus = true
        activePasswordInput.forceActiveFocus()
      }
    } else if (promptFocusIndex === 2) {
      if (activeShowPwBtn) {
        activeShowPwBtn.focus = true
        activeShowPwBtn.forceActiveFocus()
      }
    } else if (promptFocusIndex === 3) {
      if (activeConnectBtn) {
        activeConnectBtn.focus = true
        activeConnectBtn.forceActiveFocus()
      }
    } else if (promptFocusIndex === 4) {
      if (activeCancelBtn) {
        activeCancelBtn.focus = true
        activeCancelBtn.forceActiveFocus()
      }
    }
  }

  function focusToInput() {
    if (passwordSsid !== "") {
      setPromptFocus(promptFocusIndex)
    }
  }

  function blurInput() {
    if (activeIdentityInput) activeIdentityInput.focus = false
    if (activePasswordInput) activePasswordInput.focus = false
    if (activeShowPwBtn) activeShowPwBtn.focus = false
    if (activeConnectBtn) activeConnectBtn.focus = false
    if (activeCancelBtn) activeCancelBtn.focus = false
  }

  function openPasswordPrompt(ssid, enterprise) {
    var ent = enterprise === true
    for (var i = 0; i < root.networks.length; i++) {
      if (root.networks[i].ssid === ssid) {
        ent = ent || root.networks[i].requiresEnterprise === true
        root.focusedRow = i + 1
        break
      }
    }
    root.isEnterprise = ent
    if (passwordSsid !== ssid) {
      passwordText = ""
      identityText = ""
      passwordError = ""
      showPasswordText = false
    }
    passwordSsid = ssid
    promptFocusIndex = ent ? 0 : 1
    Qt.callLater(function() {
      ensureRowVisible(root.focusedRow)
    })
  }

  function cancelPasswordPrompt() {
    connectCancelled = true
    passwordSsid = ""
    passwordText = ""
    identityText = ""
    passwordError = ""
    showPasswordText = false
    isEnterprise = false
    connectingEnterprise = false
    promptFocusIndex = 0
    activeIdentityInput = null
    activePasswordInput = null
    activeShowPwBtn = null
    activeConnectBtn = null
    activeCancelBtn = null
  }

  function submitPasswordConnect() {
    if (passwordSsid === "" || passwordText.length === 0 || isConnecting) return
    if (isEnterprise && identityText.length === 0) {
      setPromptFocus(0)
      return
    }
    connectToNetwork(passwordSsid, passwordText, isEnterprise ? identityText : "", isEnterprise)
  }

  property bool activeFocusSection: false

  readonly property bool isContentFocused: {
    if (root.panelRoot && root.panelRoot.focusSection !== undefined) {
      return root.panelRoot.focusSection === "content"
    }
    return activeFocusSection
  }
  property int focusedRow: 0   // 0: Header (Wi-Fi power), 1..N: Network rows
  onFocusedRowChanged: ensureRowVisible(focusedRow)

  function ensureRowVisible(index) {
    if (!scrollArea || !scrollArea.contentItem) return
    var item = null
    if (index === 0) item = networkHeroCard
    else if (index >= 1 && networksRepeater && index - 1 < networksRepeater.count) {
      item = networksRepeater.itemAt(index - 1)
    }
    if (item && item.visible) {
      var flick = scrollArea.contentItem
      var pos = item.mapToItem(scrollArea, 0, 0)
      var maxScroll = Math.max(0, flick.contentHeight - flick.height)
      if (pos.y < 12) {
        flick.contentY = Math.max(0, Math.min(maxScroll, flick.contentY + pos.y - 12))
      } else if (pos.y + item.height > scrollArea.height - 12) {
        if (item.height >= scrollArea.height) {
          flick.contentY = Math.max(0, Math.min(maxScroll, flick.contentY + pos.y - 12))
        } else {
          flick.contentY = Math.max(0, Math.min(maxScroll, flick.contentY + (pos.y + item.height - scrollArea.height + 12)))
        }
      }
    }
  }

  function handleMove(dx, dy) {
    if (hasActiveInput) return true
    var maxRow = root.networks.length
    if (dy !== 0) {
      focusedRow = Math.max(0, Math.min(maxRow, focusedRow + dy))
      ensureRowVisible(focusedRow)
      return true
    }
    if (dx !== 0) {
      if (dx < 0) return false
      return true
    }
    return false
  }

  function handleActivate() {
    if (hasActiveInput) return
    if (focusedRow === 0) {
      toggleWifi()
    } else {
      var netIdx = focusedRow - 1
      if (netIdx >= 0 && netIdx < root.networks.length) {
        toggleNetwork(root.networks[netIdx])
      }
    }
  }

  function handleTextKey(key) {
    if (hasActiveInput) return false
    if (key === "h" || key === "H") {
      return handleMove(-1, 0)
    } else if (key === "l" || key === "L") {
      return handleMove(1, 0)
    } else if (key === "r" || key === "R") {
      rescan(true)
      return true
    } else if (key === "w" || key === "W") {
      focusedRow = 0
      toggleWifi()
      return true
    } else if (key === "d" || key === "D") {
      disconnectActive()
      return true
    }
    return false
  }

  function refresh() {
    refreshState()
    if (root.wifiEnabled) {
      var now = Date.now()
      if (now - lastScanTime >= 4000) {
        rescan(false)
      }
    }
  }

  function refreshState() {
    if (stateProcess.running) {
      root.pendingRefresh = true
      return
    }
    stateProcess.command = ["bash", scriptDir + "/controlpanel-network.sh", "get-state"]
    stateProcess.running = true
  }

  function rescan(force) {
    if (!root.wifiEnabled) return
    var now = Date.now()
    if (!force && root.isScanning) return
    if (!force && (now - lastScanTime < 4000)) return
    lastScanTime = now
    root.isScanning = true
    root.wasScanning = true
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

  function toggleNetwork(net) {
    if (!net) return
    if (net.inUse) {
      disconnectActive()
      return
    }
    var ent = net.requiresEnterprise === true
    if (net.requiresPassword && !net.isKnown) {
      if (passwordSsid === net.ssid) {
        cancelPasswordPrompt()
      } else {
        openPasswordPrompt(net.ssid, ent)
      }
      return
    }
    connectToNetwork(net.ssid, "", "", ent, net.isKnown === true)
  }

  function connectToNetwork(ssid, pass, identity, enterprise, known) {
    var ent = enterprise === true
    var knownProfile = known === true
    if (!ent) {
      for (var i = 0; i < root.networks.length; i++) {
        if (root.networks[i].ssid === ssid) {
          ent = root.networks[i].requiresEnterprise === true
          break
        }
      }
    }
    connectCancelled = false
    isConnecting = true
    connectingSsid = ssid
    connectingEnterprise = ent
    passwordError = ""
    notifyStatus("Connecting to " + ssid + "...")
    connectProcess.secret = pass || ""
    connectProcess.identity = ent ? (identity || "") : ""
    connectProcess.enterprise = ent
    connectProcess.command = ["bash", scriptDir + "/controlpanel-network.sh", "wifi-connect", ssid, knownProfile ? "known" : (ent ? "enterprise" : "")]
    connectProcess.running = true
  }

  function disconnectActive() {
    notifyStatus("Disconnecting from network...")
    disconnectProcess.command = ["bash", scriptDir + "/controlpanel-network.sh", "wifi-disconnect"]
    disconnectProcess.running = true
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

  Component.onCompleted: refresh()

  Process {
    id: stateProcess
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var data = JSON.parse(text)
          if (data.enabled !== undefined) root.wifiEnabled = data.enabled
          root.activeConnection = data.active
          if (Array.isArray(data.networks)) {
            root.networks = data.networks
          }
          if (root.wasScanning) {
            root.wasScanning = false
            root.notifyStatus("Scan complete • " + root.networks.length + " networks found")
          }
        } catch (e) {
          console.warn("NetworkView: JSON parse error", e)
        }
        if (root.pendingRefresh) {
          root.pendingRefresh = false
          root.refreshState()
        }
      }
    }
  }

  Process {
    id: toggleWifiProcess
    onRunningChanged: {
      if (!running) {
        root.refreshState()
        if (root.wifiEnabled) {
          root.rescan(true)
        }
        if (panelRoot && typeof panelRoot.notifySettingChanged === "function") {
          panelRoot.notifySettingChanged()
        }
      }
    }
  }

  Process {
    id: rescanProcess
    onRunningChanged: {
      if (!running) {
        root.isScanning = false
        root.refreshState()
      }
    }
  }

  Process {
    id: connectProcess
    property string secret: ""
    property string identity: ""
    property bool enterprise: false
    stdinEnabled: true
    onStarted: {
      if (enterprise) {
        write(identity + "\n" + secret + "\n")
      } else {
        write(secret + "\n")
      }
      secret = ""
      identity = ""
    }
    stdout: StdioCollector {
      id: connectStdout
      waitForEnd: true
    }
    stderr: StdioCollector {
      id: connectStderr
      waitForEnd: true
    }
    onExited: function(exitCode) {
      root.isConnecting = false
      var outText = String(connectStdout.text || "").trim()
      var errText = String(connectStderr.text || "").trim()
      var res = null
      if (outText.length > 0) {
        try {
          res = JSON.parse(outText)
        } catch (e) {}
      }
      if (exitCode === 0) {
        root.notifyStatus("Connected to " + root.connectingSsid)
        root.cancelPasswordPrompt()
        root.refresh()
        if (panelRoot && typeof panelRoot.notifySettingChanged === "function") {
          panelRoot.notifySettingChanged()
        }
      } else {
        var msg = (res && res.error) ? res.error : (errText || outText || "Connection failed. Please check password.")
        root.passwordError = msg
        root.notifyStatus("Failed: " + msg)
        if (!root.connectCancelled && root.passwordSsid === "" && root.connectingSsid !== "") {
          root.openPasswordPrompt(root.connectingSsid, root.connectingEnterprise)
        }
      }
    }
  }

  Process {
    id: disconnectProcess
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
      id: networkColumn
      anchors {
        top: parent.top
        left: parent.left
        leftMargin: Math.max(0, (scrollArea.availableWidth - width) / 2)
      }
      width: Math.max(200, Math.min(860, scrollArea.availableWidth - 24))
      spacing: 12

      Text {
        Layout.fillWidth: true
        visible: root.statusMessage.length > 0
        text: "✓  " + root.statusMessage
        font.family: CPTheme.fontFamily
        font.pixelSize: 13
        font.bold: true
        color: CPTheme.accent
      }

      Rectangle {
        id: networkHeroCard
        Layout.fillWidth: true
        implicitHeight: Math.max(76, networkHeroRow.implicitHeight + 32)
        Layout.preferredHeight: implicitHeight
            radius: ThemeModule.Layout.cardRadius
        readonly property bool isFocused: root.isContentFocused && root.focusedRow === 0
        readonly property bool isHovered: headerMouse.containsMouse
        color: {
          if (isFocused) return Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, isHovered ? 0.18 : 0.14)
          if (isHovered) return Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.08)
          return Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.04)
        }
        border.color: {
          if (isFocused) return CPTheme.accent
          if (isHovered) return Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.28)
          return Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.15)
        }
        border.width: isFocused ? 2 : 1

        MouseArea {
          id: headerMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            if (root.panelRoot) root.panelRoot.focusSection = "content"
            root.focusedRow = 0
            root.toggleWifi()
          }
        }

        RowLayout {
          id: networkHeroRow
          anchors.top: parent.top
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.margins: 16
          spacing: 14

          Rectangle {
            width: 46
            height: 46
            radius: 8
            color: Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.08)
            border.color: Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.15)
            border.width: 1

            Text {
              anchors.centerIn: parent
              text: root.activeConnection ? "󰤨" : (root.wifiEnabled ? "󰤫" : "󰤮")
              font.family: CPTheme.fontFamily
              font.pixelSize: 29
              color: root.activeConnection ? CPTheme.accent : CPTheme.muted
            }
          }

          ColumnLayout {
            Layout.fillWidth: true
            Layout.preferredWidth: 0
            Layout.minimumWidth: 0
            spacing: 2

            Flow {
              Layout.fillWidth: true
              width: parent.width
              spacing: 8

              Text {
                text: root.activeConnection ? root.activeConnection.ssid : (root.wifiEnabled ? "Wi-Fi Ready" : "Wi-Fi Disabled")
                font.family: CPTheme.fontFamily
                font.pixelSize: 20
                font.bold: true
                color: CPTheme.foreground
              }

              Rectangle {
                width: root.activeConnection ? 80 : 86
                height: 20
                radius: 4
                color: root.activeConnection ? Qt.rgba(CPTheme.accent.r, CPTheme.accent.g, CPTheme.accent.b, 0.20) : Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.08)
                border.color: root.activeConnection ? Qt.rgba(CPTheme.accent.r, CPTheme.accent.g, CPTheme.accent.b, 0.60) : Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.15)
                border.width: 1

                Text {
                  anchors.centerIn: parent
                  text: root.activeConnection ? "Connected" : (root.wifiEnabled ? "Disconnected" : "Disabled")
                  font.family: CPTheme.fontFamily
                  font.pixelSize: 13
                  font.bold: true
                  color: root.activeConnection ? CPTheme.accent : CPTheme.muted
                }
              }
            }

            Text {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              wrapMode: Text.WordWrap
              text: root.activeConnection
                ? ("IP: " + (root.activeConnection.ip || "Obtaining...") + "  •  Signal: " + (root.activeConnection.signal || 100) + "%  •  Band: " + (root.activeConnection.frequency || "2.4GHz"))
                : (root.wifiEnabled ? (root.isScanning ? "Scanning for available wireless networks..." : "Select a network below or press [r] to scan") : "Turn on Wi-Fi interface to discover wireless networks")
              font.family: CPTheme.fontFamily
              font.pixelSize: 15
              color: CPTheme.muted
            }
          }

          RowLayout {
            spacing: 8

            CPButton {
              text: root.isScanning ? "Scanning..." : "Scan"
              iconText: ""
              enabled: root.wifiEnabled && !root.isScanning
              onClicked: root.rescan(true)
            }
          }

          Rectangle {
            width: 90
            height: 32
            Layout.preferredWidth: 90
            Layout.minimumWidth: 90
            Layout.preferredHeight: 32
            radius: 16
            color: root.wifiEnabled ? Qt.rgba(CPTheme.accent.r, CPTheme.accent.g, CPTheme.accent.b, 0.20) : Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.08)
            border.color: root.wifiEnabled ? Qt.rgba(CPTheme.accent.r, CPTheme.accent.g, CPTheme.accent.b, 0.60) : Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.15)
            border.width: 1

            Text {
              anchors.centerIn: parent
              text: root.wifiEnabled ? "ENABLED" : "DISABLED"
              font.family: CPTheme.fontFamily
              font.pixelSize: 14
              font.bold: true
              color: root.wifiEnabled ? CPTheme.accent : CPTheme.soft
            }
          }
        }
      }

      RowLayout {
        Layout.fillWidth: true
        visible: root.wifiEnabled
        spacing: 8

        Text {
          text: "AVAILABLE WI-FI NETWORKS (" + root.networks.length + ")"
          font.family: CPTheme.fontFamily
          font.pixelSize: 14
          font.bold: true
          color: CPTheme.muted
        }

        Item { Layout.fillWidth: true }

        Text {
          text: "[Enter] Connect/Disconnect  •  [r] Rescan"
          font.family: CPTheme.fontFamily
          font.pixelSize: 13
          color: CPTheme.muted
        }
      }

      ColumnLayout {
        Layout.fillWidth: true
        spacing: 6
        visible: root.wifiEnabled

        Repeater {
          id: networksRepeater
          model: root.networks

          delegate: Rectangle {
            id: delegateCard
            Layout.fillWidth: true
            readonly property bool isPasswordOpen: root.passwordSsid !== "" && root.passwordSsid === modelData.ssid

            onIsPasswordOpenChanged: {
              if (isPasswordOpen) {
                root.activeIdentityInput = identityInput
                root.activePasswordInput = passwordInput
                root.activeShowPwBtn = showPwBtn
                root.activeConnectBtn = connectBtn
                root.activeCancelBtn = cancelBtn
                root.promptFocusIndex = root.isEnterprise ? 0 : 1
                Qt.callLater(function() {
                  var field = root.isEnterprise ? identityInput : passwordInput
                  if (field) field.forceActiveFocus()
                })
              }
            }

            Component.onCompleted: {
              if (isPasswordOpen) {
                root.activeIdentityInput = identityInput
                root.activePasswordInput = passwordInput
                root.activeShowPwBtn = showPwBtn
                root.activeConnectBtn = connectBtn
                root.activeCancelBtn = cancelBtn
                root.promptFocusIndex = root.isEnterprise ? 0 : 1
                Qt.callLater(function() {
                  var field = root.isEnterprise ? identityInput : passwordInput
                  if (field) field.forceActiveFocus()
                })
              }
            }

            implicitHeight: Math.max(52, cardColumn.implicitHeight + 16)
            Layout.preferredHeight: implicitHeight
        radius: ThemeModule.Layout.cardRadius
            readonly property bool isActive: (modelData.inUse === true)
            readonly property bool isFocused: root.isContentFocused && root.focusedRow === (index + 1)
            readonly property bool isHovered: netMouseArea.containsMouse

            color: {
              if (delegateCard.isFocused) {
                if (isActive) return Qt.rgba(CPTheme.accent.r, CPTheme.accent.g, CPTheme.accent.b, isHovered ? 0.28 : 0.24)
                return Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, isHovered ? 0.18 : 0.14)
              }
              if (isActive) return Qt.rgba(CPTheme.accent.r, CPTheme.accent.g, CPTheme.accent.b, isHovered ? 0.28 : 0.20)
              if (isHovered) return Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.08)
              return Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.02)
            }
            border.color: {
              if (delegateCard.isFocused || delegateCard.isPasswordOpen) return CPTheme.accent
              if (isActive) return Qt.rgba(CPTheme.accent.r, CPTheme.accent.g, CPTheme.accent.b, 0.60)
              if (isHovered) return Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.28)
              return "transparent"
            }
            border.width: (delegateCard.isFocused || delegateCard.isPasswordOpen) ? 2 : 1

            MouseArea {
              id: netMouseArea
              anchors.top: parent.top
              anchors.left: parent.left
              anchors.right: parent.right
              height: Math.max(48, delegateRowLayout.implicitHeight + 16)
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                if (root.panelRoot) root.panelRoot.focusSection = "content"
                root.focusedRow = index + 1
                root.toggleNetwork(modelData)
              }
            }

            ColumnLayout {
              id: cardColumn
              anchors.top: parent.top
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.margins: 8
              anchors.leftMargin: 14
              anchors.rightMargin: 14
              spacing: 10

              RowLayout {
                id: delegateRowLayout
                Layout.fillWidth: true
                spacing: 12

                Rectangle {
                  visible: delegateCard.isActive
                  width: 5
                  height: 5
                  radius: 2.5
                  color: CPTheme.accent
                }

                Text {
                  text: {
                    var s = modelData.signal || 0
                    if (s >= 75) return "󰤨"
                    if (s >= 50) return "󰤥"
                    if (s >= 25) return "󰤢"
                    return "󰤟"
                  }
                  font.family: CPTheme.fontFamily
                  font.pixelSize: 23
                  color: modelData.inUse ? CPTheme.accent : (delegateCard.isFocused ? CPTheme.accent : CPTheme.foreground)
                }

                ColumnLayout {
                  Layout.fillWidth: true
                  Layout.minimumWidth: 0
                  spacing: 2

                  Flow {
                    Layout.fillWidth: true
                    width: parent.width
                    spacing: 6
                    Text {
                      text: modelData.ssid
                      font.family: CPTheme.fontFamily
                      font.pixelSize: 16
                      font.bold: modelData.inUse || delegateCard.isFocused
                      color: modelData.inUse ? CPTheme.accent : CPTheme.foreground
                      elide: Text.ElideRight
                    }

                    Text {
                      visible: modelData.inUse
                      text: "✓"
                      font.family: CPTheme.fontFamily
                      font.pixelSize: 15
                      font.bold: true
                      color: CPTheme.accent
                    }
                  }

                  Flow {
                    Layout.fillWidth: true
                    width: parent.width
                    spacing: 8
                    Text {
                      text: (modelData.security && modelData.security.length > 0) ? ("󰌾 " + modelData.security) : "󰌿 Open Network"
                      font.family: CPTheme.fontFamily
                      font.pixelSize: 13
                      color: CPTheme.muted
                    }

                    Text {
                      text: "• " + modelData.signal + "% signal"
                      font.family: CPTheme.fontFamily
                      font.pixelSize: 13
                      color: CPTheme.muted
                    }

                    Text {
                      visible: modelData.isKnown && !modelData.inUse
                      text: "• Saved Profile"
                      font.family: CPTheme.fontFamily
                      font.pixelSize: 13
                      color: CPTheme.accent
                    }
                  }
                }

                Rectangle {
                  visible: modelData.requiresPassword && !modelData.inUse
                  width: 28
                  height: 28
                  Layout.preferredWidth: 28
                  Layout.preferredHeight: 28
                  radius: 14
                  color: keyBtnMouse.containsMouse ? Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.08) : "transparent"
                  border.color: delegateCard.isPasswordOpen ? CPTheme.accent : Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.15)
                  border.width: 1

                  Text {
                    anchors.centerIn: parent
                    text: "󰌾"
                    font.family: CPTheme.fontFamily
                    font.pixelSize: 15
                    color: delegateCard.isPasswordOpen ? CPTheme.accent : CPTheme.muted
                  }

                  MouseArea {
                    id: keyBtnMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                      if (root.panelRoot) root.panelRoot.focusSection = "content"
                      root.focusedRow = index + 1
                      if (delegateCard.isPasswordOpen) {
                        root.cancelPasswordPrompt()
                      } else {
                        root.openPasswordPrompt(modelData.ssid, modelData.requiresEnterprise)
                      }
                    }
                  }
                }

                Row {
                  spacing: 2

                  Repeater {
                    model: 4

                    Rectangle {
                      width: 4
                      height: 4 + index * 3
                      radius: 1
                      anchors.bottom: parent.bottom
                      color: (modelData.signal || 0) >= (index + 1) * 25
                        ? (modelData.inUse ? CPTheme.accent : CPTheme.foreground)
                        : Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.15)
                    }
                  }
                }

                Rectangle {
                  width: modelData.inUse ? 96 : (delegateCard.isPasswordOpen ? 76 : (modelData.isKnown ? 80 : 84))
                  height: 28
                  Layout.preferredWidth: width
                  Layout.preferredHeight: 28
                  radius: 14
                  color: {
                    if (modelData.inUse) {
                      return Qt.rgba(CPTheme.accent.r, CPTheme.accent.g, CPTheme.accent.b, 0.20)
                    }
                    if (delegateCard.isFocused) {
                      return Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.14)
                    }
                    return Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.04)
                  }
                  border.color: {
                    if (delegateCard.isFocused) return CPTheme.accent
                    if (modelData.inUse) return Qt.rgba(CPTheme.accent.r, CPTheme.accent.g, CPTheme.accent.b, 0.60)
                    return Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.12)
                  }
                  border.width: 1

                  Text {
                    anchors.centerIn: parent
                    text: {
                      if (modelData.inUse) return "Disconnect"
                      if (delegateCard.isPasswordOpen) return "CLOSE"
                      if (delegateCard.isFocused) return "⏎ CONNECT"
                      if (modelData.isKnown) return "CONNECT"
                      return "CONNECT"
                    }
                    font.family: CPTheme.fontFamily
                    font.pixelSize: 13
                    font.bold: modelData.inUse || delegateCard.isFocused
                    color: modelData.inUse ? CPTheme.accent : (delegateCard.isFocused ? CPTheme.foreground : CPTheme.muted)
                  }

                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                      if (root.panelRoot) root.panelRoot.focusSection = "content"
                      root.focusedRow = index + 1
                      root.toggleNetwork(modelData)
                    }
                  }
                }
              }

              ColumnLayout {
                id: passwordSection
                visible: delegateCard.isPasswordOpen
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                  Layout.fillWidth: true
                  height: 1
                  color: Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.08)
                  opacity: 0.5
                }

                RowLayout {
                  Layout.fillWidth: true
                  visible: root.isEnterprise
                  spacing: 10

                  Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
                    radius: 6
                    color: Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.05)
                    border.color: (identityInput.activeFocus || root.promptFocusIndex === 0) ? CPTheme.accent : Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.15)
                    border.width: (identityInput.activeFocus || root.promptFocusIndex === 0) ? 2 : 1

                    RowLayout {
                      anchors.fill: parent
                      anchors.leftMargin: 10
                      anchors.rightMargin: 6
                      spacing: 8

                      Text {
                        text: "󰀄"
                        font.family: CPTheme.fontFamily
                        font.pixelSize: 18
                        color: (identityInput.activeFocus || root.promptFocusIndex === 0) ? CPTheme.accent : CPTheme.muted
                      }

                      TextField {
                        id: identityInput
                        Layout.fillWidth: true
                        placeholderText: "Enter username / identity for " + modelData.ssid + "..."
                        placeholderTextColor: CPTheme.muted
                        color: CPTheme.foreground
                        font.family: CPTheme.fontFamily
                        font.pixelSize: 15
                        background: Item {}
                        text: root.identityText
                        enabled: !root.isConnecting

                        onTextChanged: {
                          if (delegateCard.isPasswordOpen && root.identityText !== text) {
                            root.identityText = text
                          }
                        }

                        onActiveFocusChanged: {
                          if (activeFocus && delegateCard.isPasswordOpen) {
                            root.promptFocusIndex = 0
                          }
                        }

                        onAccepted: root.setPromptFocus(1)

                        Keys.onTabPressed: function(event) {
                          event.accepted = true
                          root.setPromptFocus(1)
                        }

                        Keys.onBacktabPressed: function(event) {
                          event.accepted = true
                          root.setPromptFocus(4)
                        }

                        Keys.onDownPressed: function(event) {
                          event.accepted = true
                          root.setPromptFocus(1)
                        }

                        Keys.onUpPressed: function(event) {
                          event.accepted = true
                          root.setPromptFocus(4)
                        }

                        Keys.onEscapePressed: function(event) {
                          event.accepted = true
                          root.cancelPasswordPrompt()
                          if (root.panelRoot && typeof root.panelRoot.returnFocusToKeyCatcher === "function") {
                            root.panelRoot.returnFocusToKeyCatcher()
                          }
                        }
                      }
                    }
                  }
                }

                RowLayout {
                  Layout.fillWidth: true
                  spacing: 10

                  Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
                    radius: 6
                    color: Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.05)
                    border.color: (passwordInput.activeFocus || root.promptFocusIndex === 1) ? CPTheme.accent : Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.15)
                    border.width: (passwordInput.activeFocus || root.promptFocusIndex === 1) ? 2 : 1

                    RowLayout {
                      anchors.fill: parent
                      anchors.leftMargin: 10
                      anchors.rightMargin: 6
                      spacing: 8

                      Text {
                        text: "󰌾"
                        font.family: CPTheme.fontFamily
                        font.pixelSize: 18
                        color: (passwordInput.activeFocus || root.promptFocusIndex === 1) ? CPTheme.accent : CPTheme.muted
                      }

                      TextField {
                        id: passwordInput
                        Layout.fillWidth: true
                        placeholderText: "Enter Wi-Fi password for " + modelData.ssid + "... [Enter]"
                        placeholderTextColor: CPTheme.muted
                        color: CPTheme.foreground
                        font.family: CPTheme.fontFamily
                        font.pixelSize: 15
                        echoMode: root.showPasswordText ? TextInput.Normal : TextInput.Password
                        background: Item {}
                        text: root.passwordText
                        enabled: !root.isConnecting

                        onTextChanged: {
                          if (delegateCard.isPasswordOpen && root.passwordText !== text) {
                            root.passwordText = text
                          }
                        }

                        onActiveFocusChanged: {
                          if (activeFocus && delegateCard.isPasswordOpen) {
                            root.promptFocusIndex = 1
                          }
                        }

                        onAccepted: root.submitPasswordConnect()

                        Keys.onTabPressed: function(event) {
                          event.accepted = true
                          root.setPromptFocus(2)
                        }

                        Keys.onBacktabPressed: function(event) {
                          event.accepted = true
                          root.setPromptFocus(root.isEnterprise ? 0 : 4)
                        }

                        Keys.onDownPressed: function(event) {
                          event.accepted = true
                          root.setPromptFocus(3) // Jump directly to Connect button
                        }

                        Keys.onEscapePressed: function(event) {
                          event.accepted = true
                          root.cancelPasswordPrompt()
                          if (root.panelRoot && typeof root.panelRoot.returnFocusToKeyCatcher === "function") {
                            root.panelRoot.returnFocusToKeyCatcher()
                          }
                        }

                        Keys.onPressed: function(event) {
                          if ((event.modifiers & Qt.ControlModifier) && (event.key === Qt.Key_H || event.key === Qt.Key_P)) {
                            event.accepted = true
                            root.showPasswordText = !root.showPasswordText
                          }
                        }
                      }

                      Rectangle {
                        id: showPwBtn
                        width: 28
                        height: 28
                        radius: 4
                        focus: root.promptFocusIndex === 2
                        color: (root.promptFocusIndex === 2 || showPwMouse.containsMouse)
                          ? Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.08)
                          : "transparent"
                        border.color: (root.promptFocusIndex === 2) ? CPTheme.accent : "transparent"
                        border.width: (root.promptFocusIndex === 2) ? 2 : 0

                        Text {
                          anchors.centerIn: parent
                          text: root.showPasswordText ? "󰈈" : "󰈉"
                          font.family: CPTheme.fontFamily
                          font.pixelSize: 18
                          color: (root.showPasswordText || root.promptFocusIndex === 2) ? CPTheme.accent : CPTheme.muted
                        }

                        MouseArea {
                          id: showPwMouse
                          anchors.fill: parent
                          hoverEnabled: true
                          cursorShape: Qt.PointingHandCursor
                          onClicked: {
                            root.setPromptFocus(2)
                            root.showPasswordText = !root.showPasswordText
                          }
                        }

                        Keys.onTabPressed: function(event) {
                          event.accepted = true
                          root.setPromptFocus(3)
                        }

                        Keys.onBacktabPressed: function(event) {
                          event.accepted = true
                          root.setPromptFocus(1)
                        }

                        Keys.onLeftPressed: function(event) {
                          event.accepted = true
                          root.setPromptFocus(1)
                        }

                        Keys.onRightPressed: function(event) {
                          event.accepted = true
                          root.setPromptFocus(3)
                        }

                        Keys.onUpPressed: function(event) {
                          event.accepted = true
                          root.setPromptFocus(1)
                        }

                        Keys.onDownPressed: function(event) {
                          event.accepted = true
                          root.setPromptFocus(3)
                        }

                        Keys.onReturnPressed: function(event) {
                          event.accepted = true
                          root.showPasswordText = !root.showPasswordText
                        }

                        Keys.onEnterPressed: function(event) {
                          event.accepted = true
                          root.showPasswordText = !root.showPasswordText
                        }

                        Keys.onSpacePressed: function(event) {
                          event.accepted = true
                          root.showPasswordText = !root.showPasswordText
                        }

                        Keys.onEscapePressed: function(event) {
                          event.accepted = true
                          root.cancelPasswordPrompt()
                          if (root.panelRoot && typeof root.panelRoot.returnFocusToKeyCatcher === "function") {
                            root.panelRoot.returnFocusToKeyCatcher()
                          }
                        }
                      }
                    }
                  }

                  Rectangle {
                    id: connectBtn
                    Layout.preferredWidth: 84
                    Layout.preferredHeight: 36
                    radius: 6
                    focus: root.promptFocusIndex === 3
                    color: root.canSubmit
                      ? Qt.rgba(CPTheme.accent.r, CPTheme.accent.g, CPTheme.accent.b, 0.25)
                      : Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.05)
                    opacity: root.canSubmit ? 1.0 : 0.6
                    border.color: (root.promptFocusIndex === 3)
                      ? CPTheme.accent
                      : (root.canSubmit ? Qt.rgba(CPTheme.accent.r, CPTheme.accent.g, CPTheme.accent.b, 0.60) : "transparent")
                    border.width: (root.promptFocusIndex === 3) ? 2 : 1

                    Text {
                      anchors.centerIn: parent
                      text: root.isConnecting ? "Connecting..." : "Connect"
                      font.family: CPTheme.fontFamily
                      font.pixelSize: 14
                      font.bold: true
                      color: root.canSubmit ? CPTheme.accent : CPTheme.muted
                    }

                    MouseArea {
                      id: connectMouse
                      anchors.fill: parent
                      hoverEnabled: true
                      enabled: root.canSubmit
                      cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                      onClicked: {
                        root.setPromptFocus(3)
                        root.submitPasswordConnect()
                      }
                    }

                    Keys.onTabPressed: function(event) {
                      event.accepted = true
                      root.setPromptFocus(4)
                    }

                    Keys.onBacktabPressed: function(event) {
                      event.accepted = true
                      root.setPromptFocus(2)
                    }

                    Keys.onLeftPressed: function(event) {
                      event.accepted = true
                      root.setPromptFocus(2)
                    }

                    Keys.onRightPressed: function(event) {
                      event.accepted = true
                      root.setPromptFocus(4)
                    }

                    Keys.onUpPressed: function(event) {
                      event.accepted = true
                      root.setPromptFocus(1)
                    }

                    Keys.onDownPressed: function(event) {
                      event.accepted = true
                      root.setPromptFocus(4)
                    }

                    Keys.onReturnPressed: function(event) {
                      event.accepted = true
                      root.submitPasswordConnect()
                    }

                    Keys.onEnterPressed: function(event) {
                      event.accepted = true
                      root.submitPasswordConnect()
                    }

                    Keys.onSpacePressed: function(event) {
                      event.accepted = true
                      root.submitPasswordConnect()
                    }

                    Keys.onEscapePressed: function(event) {
                      event.accepted = true
                      root.cancelPasswordPrompt()
                      if (root.panelRoot && typeof root.panelRoot.returnFocusToKeyCatcher === "function") {
                        root.panelRoot.returnFocusToKeyCatcher()
                      }
                    }
                  }

                  Rectangle {
                    id: cancelBtn
                    Layout.preferredWidth: 70
                    Layout.preferredHeight: 36
                    radius: 6
                    focus: root.promptFocusIndex === 4
                    color: (root.promptFocusIndex === 4)
                      ? Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.14)
                      : (cancelMouse.containsMouse ? Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.08) : Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.03))
                    border.color: (root.promptFocusIndex === 4) ? CPTheme.accent : Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.15)
                    border.width: (root.promptFocusIndex === 4) ? 2 : 1

                    Text {
                      anchors.centerIn: parent
                      text: "Cancel"
                      font.family: CPTheme.fontFamily
                      font.pixelSize: 14
                      color: (root.promptFocusIndex === 4) ? CPTheme.accent : CPTheme.muted
                    }

                    MouseArea {
                      id: cancelMouse
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onClicked: {
                        root.setPromptFocus(4)
                        root.cancelPasswordPrompt()
                        if (root.panelRoot && typeof root.panelRoot.returnFocusToKeyCatcher === "function") {
                          root.panelRoot.returnFocusToKeyCatcher()
                        }
                      }
                    }

                    Keys.onTabPressed: function(event) {
                      event.accepted = true
                      root.setPromptFocus(0)
                    }

                    Keys.onBacktabPressed: function(event) {
                      event.accepted = true
                      root.setPromptFocus(3)
                    }

                    Keys.onLeftPressed: function(event) {
                      event.accepted = true
                      root.setPromptFocus(3)
                    }

                    Keys.onRightPressed: function(event) {
                      event.accepted = true
                      root.setPromptFocus(0)
                    }

                    Keys.onUpPressed: function(event) {
                      event.accepted = true
                      root.setPromptFocus(1)
                    }

                    Keys.onDownPressed: function(event) {
                      event.accepted = true
                      root.setPromptFocus(1)
                    }

                    Keys.onReturnPressed: function(event) {
                      event.accepted = true
                      root.cancelPasswordPrompt()
                      if (root.panelRoot && typeof root.panelRoot.returnFocusToKeyCatcher === "function") {
                        root.panelRoot.returnFocusToKeyCatcher()
                      }
                    }

                    Keys.onEnterPressed: function(event) {
                      event.accepted = true
                      root.cancelPasswordPrompt()
                      if (root.panelRoot && typeof root.panelRoot.returnFocusToKeyCatcher === "function") {
                        root.panelRoot.returnFocusToKeyCatcher()
                      }
                    }

                    Keys.onSpacePressed: function(event) {
                      event.accepted = true
                      root.cancelPasswordPrompt()
                      if (root.panelRoot && typeof root.panelRoot.returnFocusToKeyCatcher === "function") {
                        root.panelRoot.returnFocusToKeyCatcher()
                      }
                    }

                    Keys.onEscapePressed: function(event) {
                      event.accepted = true
                      root.cancelPasswordPrompt()
                      if (root.panelRoot && typeof root.panelRoot.returnFocusToKeyCatcher === "function") {
                        root.panelRoot.returnFocusToKeyCatcher()
                      }
                    }
                  }
                }

                RowLayout {
                  Layout.fillWidth: true
                  visible: root.passwordError.length > 0
                  spacing: 6

                  Text {
                    text: "⚠ " + root.passwordError
                    font.family: CPTheme.fontFamily
                    font.pixelSize: 14
                    color: CPTheme.urgent
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                  }
                }
              }
            }
          }
        }
      }

      Item { Layout.preferredHeight: 12 }
    }
  }
}
