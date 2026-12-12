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
  property bool powered: true
  property bool discovering: false
  property var adapter: ({ name: "Bluetooth Adapter", mac: "" })
  property var devices: []
  property string statusMessage: ""

  property bool activeFocusSection: false
  readonly property bool isContentFocused: {
    if (root.panelRoot && root.panelRoot.focusSection !== undefined) {
      return root.panelRoot.focusSection === "content"
    }
    return activeFocusSection
  }
  property int focusedRow: 0   // 0: Power Toggle, 1: Scan, 2..N: Device rows
  onFocusedRowChanged: ensureRowVisible(focusedRow)

  function ensureRowVisible(index) {
    if (!scrollArea || !scrollArea.contentItem) return
    var item = null
    if (index === 0) item = btPowerCard
    else if (index === 1) item = scanCard
    else if (index >= 2 && devicesRepeater && index - 2 < devicesRepeater.count) {
      item = devicesRepeater.itemAt(index - 2)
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
    var maxRow = 1 + root.devices.length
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
    if (focusedRow === 0) {
      togglePower()
    } else if (focusedRow === 1) {
      triggerScan()
    } else {
      var devIdx = focusedRow - 2
      if (devIdx >= 0 && devIdx < root.devices.length) {
        toggleDevice(root.devices[devIdx])
      }
    }
  }

  function handleTextKey(key) {
    if (key === "h" || key === "H") {
      return handleMove(-1, 0)
    } else if (key === "l" || key === "L") {
      return handleMove(1, 0)
    } else if (key === "r" || key === "R") {
      refresh()
      return true
    } else if (key === "b" || key === "B") {
      focusedRow = 0
      togglePower()
      return true
    } else if (key === "s" || key === "S") {
      focusedRow = 1
      triggerScan()
      return true
    }
    return false
  }

  function refresh() {
    if (stateProcess.running) {
      root.pendingRefresh = true
      return
    }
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
    if (root.discovering) return
    notifyStatus("Scanning for Bluetooth devices...")
    root.discovering = true
    scanProcess.command = ["bash", scriptDir + "/controlpanel-bluetooth.sh", "scan-trigger"]
    scanProcess.running = true
    scanTimer.restart()
  }

  Timer {
    id: scanTimer
    interval: 4200
    repeat: false
    onTriggered: {
      root.discovering = false
      root.refresh()
    }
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
          if (data.powered !== undefined) root.powered = data.powered
          if (data.discovering !== undefined && !scanTimer.running) root.discovering = data.discovering
          if (data.adapter) root.adapter = data.adapter
          if (Array.isArray(data.devices)) {
            root.devices = data.devices
          }
        } catch (e) {
          console.warn("BluetoothView: JSON parse error", e)
        }
        if (root.pendingRefresh) {
          root.pendingRefresh = false
          root.refresh()
        }
      }
    }
  }

  Process {
    id: togglePowerProcess
    onRunningChanged: {
      if (!running) {
        root.refresh()
        if (panelRoot && typeof panelRoot.notifySettingChanged === "function") {
          panelRoot.notifySettingChanged()
        }
      }
    }
  }

  Process {
    id: scanProcess
    onRunningChanged: if (!running) root.refresh()
  }

  Process {
    id: deviceToggleProcess
    onRunningChanged: {
      if (!running) {
        root.refresh()
        if (panelRoot && typeof panelRoot.notifySettingChanged === "function") {
          panelRoot.notifySettingChanged()
        }
      }
    }
  }

  Process {
    id: devicePairProcess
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
        id: bluetoothHeroCard
        Layout.fillWidth: true
        implicitHeight: Math.max(76, bluetoothHeroRow.implicitHeight + 28)
        Layout.preferredHeight: implicitHeight
        color: Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.04)
        border.color: Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.08)
        border.width: 1
        radius: 8

        RowLayout {
          id: bluetoothHeroRow
          anchors.top: parent.top
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.margins: 14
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
              text: root.powered ? "󰂯" : "󰂲"
              font.family: CPTheme.fontFamily
              font.pixelSize: 29
              color: root.powered ? CPTheme.accent : CPTheme.muted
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
                text: (root.adapter && root.adapter.name) ? root.adapter.name : "Bluetooth Adapter"
                font.family: CPTheme.fontFamily
                font.pixelSize: 20
                font.bold: true
                color: CPTheme.foreground
              }

              Rectangle {
                width: root.powered ? 76 : 74
                height: 20
                radius: 4
                color: root.powered ? Qt.rgba(CPTheme.accent.r, CPTheme.accent.g, CPTheme.accent.b, 0.20) : Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.08)
                border.color: root.powered ? Qt.rgba(CPTheme.accent.r, CPTheme.accent.g, CPTheme.accent.b, 0.60) : Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.15)
                border.width: 1

                Text {
                  anchors.centerIn: parent
                  text: root.powered ? "Ready" : "Disabled"
                  font.family: CPTheme.fontFamily
                  font.pixelSize: 13
                  font.bold: true
                  color: root.powered ? CPTheme.accent : CPTheme.muted
                }
              }
            }

            Text {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              wrapMode: Text.WordWrap
              text: root.powered
                ? ((root.adapter && root.adapter.mac ? ("Controller MAC: " + root.adapter.mac + "  •  ") : "") + root.devices.length + " devices recorded")
                : "Bluetooth radio is disabled. Enable it to connect devices."
              font.family: CPTheme.fontFamily
              font.pixelSize: 15
              color: CPTheme.muted
            }
          }

          CPButton {
            text: root.discovering ? "Scanning..." : "Scan"
            iconText: ""
            enabled: root.powered && !root.discovering
            onClicked: root.triggerScan()
          }
        }
      }

      Rectangle {
        id: btPowerCard
        Layout.fillWidth: true
        implicitHeight: Math.max(74, btPowerRowLayout.implicitHeight + 28)
        Layout.preferredHeight: implicitHeight
        radius: 8
        readonly property bool isFocused: root.isContentFocused && root.focusedRow === 0
        readonly property bool isHovered: btPowerMouse.containsMouse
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
          id: btPowerMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            if (root.panelRoot) root.panelRoot.focusSection = "content"
            root.focusedRow = 0
            root.togglePower()
          }
        }

        RowLayout {
          id: btPowerRowLayout
          anchors.top: parent.top
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.margins: 14
          spacing: 14

          Rectangle {
            width: 44
            height: 44
            radius: 8
            color: root.powered ? Qt.rgba(CPTheme.accent.r, CPTheme.accent.g, CPTheme.accent.b, 0.15) : Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.08)
            border.color: root.powered ? Qt.rgba(CPTheme.accent.r, CPTheme.accent.g, CPTheme.accent.b, 0.30) : Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.15)
            border.width: 1

            Text {
              anchors.centerIn: parent
              text: root.powered ? "󰂯" : "󰂲"
              font.family: CPTheme.fontFamily
              font.pixelSize: 25
              color: root.powered ? CPTheme.accent : CPTheme.foreground
            }
          }

          ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: 2

            Flow {
              Layout.fillWidth: true
              width: parent.width
              spacing: 8
              Text {
                text: "Bluetooth Power"
                font.family: CPTheme.fontFamily
                font.pixelSize: 18
                font.bold: true
                color: CPTheme.foreground
              }
              Text {
                visible: btPowerCard.isFocused
                text: "• Press [Enter/Space or b] to toggle"
                font.family: CPTheme.fontFamily
                font.pixelSize: 14
                color: CPTheme.accent
              }
            }

            Text {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              wrapMode: Text.WordWrap
              text: root.powered ? "Bluetooth adapter is powered on and receptive." : "Bluetooth radio is completely switched off."
              font.family: CPTheme.fontFamily
              font.pixelSize: 14
              color: CPTheme.muted
            }
          }

          Rectangle {
            width: 90
            height: 32
            Layout.preferredWidth: 90
            Layout.minimumWidth: 90
            Layout.preferredHeight: 32
            radius: 16
            color: root.powered ? Qt.rgba(CPTheme.accent.r, CPTheme.accent.g, CPTheme.accent.b, 0.20) : Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.08)
            border.color: root.powered ? Qt.rgba(CPTheme.accent.r, CPTheme.accent.g, CPTheme.accent.b, 0.60) : Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.15)
            border.width: 1

            Text {
              anchors.centerIn: parent
              text: root.powered ? "ON" : "OFF"
              font.family: CPTheme.fontFamily
              font.pixelSize: 14
              font.bold: true
              color: root.powered ? CPTheme.accent : CPTheme.muted
            }
          }
        }
      }

      Rectangle {
        id: scanCard
        Layout.fillWidth: true
        implicitHeight: Math.max(64, scanRowLayout.implicitHeight + 28)
        Layout.preferredHeight: implicitHeight
        radius: 8
        readonly property bool isFocused: root.isContentFocused && root.focusedRow === 1
        readonly property bool isHovered: scanMouse.containsMouse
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
        visible: root.powered

        MouseArea {
          id: scanMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            if (root.panelRoot) root.panelRoot.focusSection = "content"
            root.focusedRow = 1
            root.triggerScan()
          }
        }

        RowLayout {
          id: scanRowLayout
          anchors.top: parent.top
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.margins: 14
          spacing: 14

          Rectangle {
            width: 36
            height: 36
            radius: 8
            color: root.discovering ? Qt.rgba(CPTheme.accent.r, CPTheme.accent.g, CPTheme.accent.b, 0.15) : Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.08)
            border.color: root.discovering ? Qt.rgba(CPTheme.accent.r, CPTheme.accent.g, CPTheme.accent.b, 0.30) : Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.15)
            border.width: 1

            Text {
              anchors.centerIn: parent
              text: "󰂰"
              font.family: CPTheme.fontFamily
              font.pixelSize: 23
              color: root.discovering ? CPTheme.accent : CPTheme.muted
            }
          }

          ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: 2

            Flow {
              Layout.fillWidth: true
              width: parent.width
              spacing: 8
              Text {
                text: "Device Discovery"
                font.family: CPTheme.fontFamily
                font.pixelSize: 16
                font.bold: true
                color: CPTheme.foreground
              }
              Text {
                visible: scanCard.isFocused
                text: "• Press [Enter/Space or s] to scan"
                font.family: CPTheme.fontFamily
                font.pixelSize: 14
                color: CPTheme.accent
              }
            }

            Text {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              wrapMode: Text.WordWrap
              text: root.discovering ? "Actively scanning for nearby devices..." : "Discover nearby devices in pairing mode."
              font.family: CPTheme.fontFamily
              font.pixelSize: 14
              color: CPTheme.muted
            }
          }

          Rectangle {
            width: 100
            height: 28
            Layout.preferredWidth: 100
            Layout.minimumWidth: 100
            Layout.preferredHeight: 28
            radius: 14
            color: root.discovering ? Qt.rgba(CPTheme.accent.r, CPTheme.accent.g, CPTheme.accent.b, 0.20) : Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.08)
            border.color: root.discovering ? Qt.rgba(CPTheme.accent.r, CPTheme.accent.g, CPTheme.accent.b, 0.60) : (scanCard.isFocused ? CPTheme.accent : Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.15))
            border.width: 1

            Text {
              anchors.centerIn: parent
              text: root.discovering ? "SCANNING..." : "SCAN"
              font.family: CPTheme.fontFamily
              font.pixelSize: 13
              font.bold: true
              color: root.discovering ? CPTheme.accent : CPTheme.foreground
            }
          }
        }
      }

      RowLayout {
        Layout.fillWidth: true
        visible: root.powered
        spacing: 8

        Text {
          text: "BLUETOOTH DEVICES (" + root.devices.length + ")"
          font.family: CPTheme.fontFamily
          font.pixelSize: 14
          font.bold: true
          color: CPTheme.muted
        }

        Item { Layout.fillWidth: true }

        Text {
          text: "[Enter/Space] Connect/Disconnect/Pair"
          font.family: CPTheme.fontFamily
          font.pixelSize: 13
          color: CPTheme.muted
        }
      }

      ColumnLayout {
        Layout.fillWidth: true
        spacing: 6
        visible: root.powered

        Repeater {
          id: devicesRepeater
          model: root.devices

          delegate: Rectangle {
            id: delegateCard
            Layout.fillWidth: true
            implicitHeight: Math.max(52, delegateBtRowLayout.implicitHeight + 16)
            Layout.preferredHeight: implicitHeight
            radius: 6
            readonly property bool isActive: (modelData.connected === true)
            readonly property bool isFocused: root.isContentFocused && root.focusedRow === (index + 2)
            readonly property bool isHovered: devMouseArea.containsMouse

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
              if (delegateCard.isFocused) return CPTheme.accent
              if (isActive) return Qt.rgba(CPTheme.accent.r, CPTheme.accent.g, CPTheme.accent.b, 0.60)
              if (isHovered) return Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.28)
              return "transparent"
            }
            border.width: delegateCard.isFocused ? 2 : 1

            MouseArea {
              id: devMouseArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                if (root.panelRoot) root.panelRoot.focusSection = "content"
                root.focusedRow = index + 2
                root.toggleDevice(modelData)
              }
            }

            RowLayout {
              id: delegateBtRowLayout
              anchors.top: parent.top
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.margins: 8
              anchors.leftMargin: 14
              anchors.rightMargin: 14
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
                  var t = modelData.iconType || ""
                  if (t.indexOf("audio") !== -1) return "󰥰"
                  if (t.indexOf("keyboard") !== -1) return "󰌌"
                  if (t.indexOf("mouse") !== -1) return "󰍽"
                  if (t.indexOf("phone") !== -1) return "󰄋"
                  if (t.indexOf("gaming") !== -1) return "󰄡"
                  return "󰂯"
                }
                font.family: CPTheme.fontFamily
                font.pixelSize: 23
                color: modelData.connected ? CPTheme.accent : (delegateCard.isFocused ? CPTheme.accent : CPTheme.foreground)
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
                    text: modelData.name || modelData.mac
                    font.family: CPTheme.fontFamily
                    font.pixelSize: 16
                    font.bold: modelData.connected || delegateCard.isFocused
                    color: modelData.connected ? CPTheme.accent : CPTheme.foreground
                    elide: Text.ElideRight
                  }

                  Text {
                    visible: modelData.connected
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
                    text: modelData.mac
                    font.family: CPTheme.fontFamily
                    font.pixelSize: 13
                    color: CPTheme.muted
                  }

                  Text {
                    text: "• " + (modelData.paired ? (modelData.connected ? "Connected" : "Paired") : "Available")
                    font.family: CPTheme.fontFamily
                    font.pixelSize: 13
                    color: modelData.connected ? CPTheme.accent : CPTheme.muted
                  }
                }
              }

              Rectangle {
                width: modelData.connected ? 104 : (modelData.paired ? 96 : 74)
                height: 28
                Layout.preferredWidth: modelData.connected ? 104 : (modelData.paired ? 96 : 74)
                Layout.minimumWidth: modelData.connected ? 104 : (modelData.paired ? 96 : 74)
                Layout.preferredHeight: 28
                radius: 14
                color: {
                  if (modelData.connected) {
                    return Qt.rgba(CPTheme.accent.r, CPTheme.accent.g, CPTheme.accent.b, 0.20)
                  }
                  if (delegateCard.isFocused) {
                    return Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.14)
                  }
                  return Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.04)
                }
                border.color: {
                  if (delegateCard.isFocused) return CPTheme.accent
                  if (modelData.connected) return Qt.rgba(CPTheme.accent.r, CPTheme.accent.g, CPTheme.accent.b, 0.60)
                  return Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.12)
                }
                border.width: 1

                Text {
                  anchors.centerIn: parent
                  text: {
                    if (modelData.connected) return "✓ CONNECTED"
                    if (delegateCard.isFocused) return (modelData.paired ? "⏎ CONNECT" : "⏎ PAIR")
                    if (modelData.paired) return "PAIRED"
                    return "PAIR"
                  }
                  font.family: CPTheme.fontFamily
                  font.pixelSize: 13
                  font.bold: modelData.connected || delegateCard.isFocused
                  color: modelData.connected ? CPTheme.accent : (delegateCard.isFocused ? CPTheme.foreground : CPTheme.muted)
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
