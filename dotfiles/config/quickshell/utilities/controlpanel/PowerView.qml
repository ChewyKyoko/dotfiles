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
  property string currentProfile: "balanced"
  property bool profilesAvailable: false
  property bool stayAwake: false
  property int batteryCapacity: 100
  property string batteryStatus: "Unknown"
  property bool batteryPresent: false
  property bool acOnline: true
  property string statusMessage: ""

  property int profileFocusIndex: -1

  onCurrentProfileChanged: profileFocusIndex = currentProfileIndex()

  readonly property var powerProfiles: [
    {
      id: "power-saver",
      title: "Power Saver",
      icon: "",
      description: "Low power draw, reduces CPU frequency to extend battery life."
    },
    {
      id: "balanced",
      title: "Balanced",
      icon: "󰾅",
      description: "Standard dynamic scaling balancing performance and power."
    },
    {
      id: "performance",
      title: "Performance",
      icon: "󰓅",
      description: "Maximum responsiveness and CPU clock speeds for heavy workloads."
    }
  ]

  property int focusedRow: 0
  onFocusedRowChanged: {
    ensureRowVisible(focusedRow)
  }

  property bool activeFocusSection: false
  readonly property bool isContentFocused: {
    if (root.panelRoot && root.panelRoot.focusSection !== undefined) {
      return root.panelRoot.focusSection === "content"
    }
    return true
  }

  function ensureRowVisible(index) {
    if (!scrollArea || !scrollArea.contentItem) return
    var targets = [stayAwakeCard, profileCard]
    if (index >= 0 && index < targets.length) {
      var item = targets[index]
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
  }

  function currentProfileIndex() {
    for (var i = 0; i < powerProfiles.length; i++) {
      if (powerProfiles[i].id === root.currentProfile) return i
    }
    return 1
  }

  function cycleProfile(delta) {
    var cur = (profileFocusIndex >= 0) ? profileFocusIndex : currentProfileIndex()
    if (delta < 0 && cur === 0) return false
    var next = Math.max(0, Math.min(powerProfiles.length - 1, cur + delta))
    if (next === cur) return false
    profileFocusIndex = next
    return true
  }

  function maxRow() {
    return root.profilesAvailable ? 1 : 0
  }

  function handleMove(dx, dy) {
    if (dy !== 0) {
      focusedRow = Math.max(0, Math.min(maxRow(), focusedRow + dy))
      ensureRowVisible(focusedRow)
      return true
    }
    if (dx !== 0) {
      if (focusedRow === 0) {
        if (dx < 0) return false
        toggleStayAwake()
        return true
      } else if (focusedRow === 1) {
        return cycleProfile(dx)
      }
    }
    return false
  }

  function handleActivate() {
    if (focusedRow === 0) {
      toggleStayAwake()
    } else if (focusedRow === 1) {
      var curProf = (profileFocusIndex >= 0) ? profileFocusIndex : currentProfileIndex()
      if (curProf >= 0 && curProf < powerProfiles.length) {
        setProfile(powerProfiles[curProf].id)
      }
    }
  }

  function handleTextKey(key) {
    if (key === "r" || key === "R") {
      refresh()
      return true
    } else if (key === "p" || key === "P") {
      focusedRow = root.profilesAvailable ? 1 : 0
      return true
    } else if (key === "a" || key === "A") {
      focusedRow = 0
      toggleStayAwake()
      return true
    } else if (key === "h" || key === "H") {
      return handleMove(-1, 0)
    } else if (key === "l" || key === "L") {
      return handleMove(1, 0)
    } else if (key >= "1" && key <= "6") {
      var n = parseInt(key) - 1
      if (focusedRow === 1 && n < powerProfiles.length) {
        setProfile(powerProfiles[n].id)
        return true
      }
    }
    return false
  }

  function refresh() {
    if (stateProcess.running) {
      root.pendingRefresh = true
      return
    }
    stateProcess.command = ["bash", scriptDir + "/controlpanel-power.sh", "get-state"]
    stateProcess.running = true
  }

  function toggleStayAwake() {
    root.stayAwake = !root.stayAwake
    setStayAwakeProcess.command = ["bash", scriptDir + "/controlpanel-power.sh", "stay-awake-toggle"]
    setStayAwakeProcess.running = true
    notifyStatus(root.stayAwake ? "Stay Awake Enabled (Idle Inhibited)" : "Stay Awake Disabled")
  }

  function setProfile(profileId) {
    if (!root.profilesAvailable) return
    root.currentProfile = profileId
    root.profileFocusIndex = currentProfileIndex()
    setProfileProcess.command = ["bash", scriptDir + "/controlpanel-power.sh", "set-profile", profileId]
    setProfileProcess.running = true
    notifyStatus("Power Profile: " + profileId)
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
          if (data.profile) root.currentProfile = data.profile
          if (data.profilesAvailable !== undefined) root.profilesAvailable = (data.profilesAvailable === true)
          if (data.stayAwake !== undefined) root.stayAwake = (data.stayAwake === true)
          if (data.battery) {
            root.batteryPresent = data.battery.present === true
            root.batteryCapacity = (data.battery.capacity !== undefined && data.battery.capacity !== null) ? Number(data.battery.capacity) : 100
            root.batteryStatus = String(data.battery.status || "Unknown")
            root.acOnline = data.battery.acOnline === true
          }
        } catch (e) {
          console.warn("PowerView: JSON parse error", e)
        }
        if (root.pendingRefresh) {
          root.pendingRefresh = false
          root.refresh()
        }
      }
    }
  }

  Process {
    id: setProfileProcess
    onExited: function(exitCode) {
      if (exitCode !== 0) root.notifyStatus("Failed to set power profile")
    }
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
    id: setStayAwakeProcess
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
        id: powerHeroCard
        Layout.fillWidth: true
        implicitHeight: Math.max(76, powerHeroRow.implicitHeight + 28)
        Layout.preferredHeight: implicitHeight
        color: Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.04)
        radius: 8

        RowLayout {
          id: powerHeroRow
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

            Text {
              anchors.centerIn: parent
              text: root.acOnline ? "󰂄" : (root.batteryCapacity > 20 ? "󰁹" : "󰂃")
              font.family: CPTheme.fontFamily
              font.pixelSize: 29
              color: root.acOnline ? CPTheme.accent : (root.batteryCapacity > 20 ? CPTheme.foreground : CPTheme.urgent)
            }
          }

          ColumnLayout {
            Layout.fillWidth: true
            Layout.preferredWidth: 0
            Layout.minimumWidth: 0
            spacing: 2

            Flow {
              Layout.fillWidth: true
              spacing: 8

              Text {
                text: root.batteryPresent ? ("Battery: " + root.batteryCapacity + "%") : "External Power"
                font.family: CPTheme.fontFamily
                font.pixelSize: 20
                font.bold: true
                color: CPTheme.foreground
              }

              Rectangle {
                width: 80
                height: 20
                radius: 4
                color: root.acOnline ? Qt.rgba(CPTheme.accent.r, CPTheme.accent.g, CPTheme.accent.b, 0.20) : Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.08)

                Text {
                  anchors.centerIn: parent
                  text: root.acOnline ? "AC Connected" : "On Battery"
                  font.family: CPTheme.fontFamily
                  font.pixelSize: 13
                  font.bold: true
                  color: root.acOnline ? CPTheme.accent : CPTheme.muted
                }
              }
            }

            Text {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              wrapMode: Text.WordWrap
              text: root.batteryPresent ? ("Status: " + root.batteryStatus) : "Direct AC supply active"
              font.family: CPTheme.fontFamily
              font.pixelSize: 15
              color: CPTheme.muted
            }
          }

          CPButton {
            text: "Refresh"
            iconText: ""
            onClicked: root.refresh()
          }
        }
      }

      Rectangle {
        id: stayAwakeCard
        Layout.fillWidth: true
        implicitHeight: Math.max(74, stayAwakeRowLayout.implicitHeight + 28)
        Layout.preferredHeight: implicitHeight
        radius: 8
        readonly property bool isFocused: root.isContentFocused && root.focusedRow === 0
        readonly property bool isHovered: stayAwakeMouse.containsMouse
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
          id: stayAwakeMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            if (root.panelRoot) root.panelRoot.focusSection = "content"
            root.focusedRow = 0
            root.toggleStayAwake()
          }
        }

        RowLayout {
          id: stayAwakeRowLayout
          anchors.top: parent.top
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.margins: 14
          spacing: 14

          Rectangle {
            width: 44
            height: 44
            radius: 8
            color: root.stayAwake ? Qt.rgba(CPTheme.accent.r, CPTheme.accent.g, CPTheme.accent.b, 0.15) : Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.08)
            border.color: root.stayAwake ? Qt.rgba(CPTheme.accent.r, CPTheme.accent.g, CPTheme.accent.b, 0.30) : Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.15)
            border.width: 1

            Text {
              anchors.centerIn: parent
              text: "󰒲"
              font.family: CPTheme.fontFamily
              font.pixelSize: 25
              color: root.stayAwake ? CPTheme.accent : CPTheme.muted
            }
          }

          ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            Text {
              text: "Stay Awake (Inhibit Idle)"
              font.family: CPTheme.fontFamily
              font.pixelSize: 18
              font.bold: true
              color: CPTheme.foreground
            }

            Text {
              Layout.fillWidth: true
              wrapMode: Text.WordWrap
              text: root.stayAwake ? "Idle inhibition active: screen will remain on and will not lock." : "Prevent idle sleep and screen lock while enabled."
              font.family: CPTheme.fontFamily
              font.pixelSize: 15
              color: CPTheme.muted
            }
          }

          Rectangle {
            Layout.preferredWidth: 76
            Layout.preferredHeight: 28
            radius: 14
            color: root.stayAwake ? Qt.rgba(CPTheme.accent.r, CPTheme.accent.g, CPTheme.accent.b, 0.25) : Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.08)
            border.color: root.stayAwake ? CPTheme.accent : Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.15)
            border.width: 1

            Text {
              anchors.centerIn: parent
              text: root.stayAwake ? "AWAKE" : "NORMAL"
              font.family: CPTheme.fontFamily
              font.pixelSize: 14
              font.bold: true
              color: root.stayAwake ? CPTheme.accent : CPTheme.muted
            }
          }
        }
      }

      Rectangle {
        id: profileCard
        visible: root.profilesAvailable
        Layout.fillWidth: true
        implicitHeight: Math.max(116, profileColLayout.implicitHeight + 28)
        Layout.preferredHeight: implicitHeight
        radius: 8
        readonly property bool isFocused: root.isContentFocused && root.focusedRow === 1
        readonly property bool isHovered: profileCardMouseArea.containsMouse
        color: profileCard.isFocused ? Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.07) : (profileCard.isHovered ? Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.05) : Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.02))
        border.color: profileCard.isFocused ? CPTheme.accent : (profileCard.isHovered ? Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.2) : "transparent")
        border.width: profileCard.isFocused ? 2 : 1

        MouseArea {
          id: profileCardMouseArea
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            root.focusedRow = 1
            if (root.panelRoot) root.panelRoot.focusSection = "content"
          }
        }

        ColumnLayout {
          id: profileColLayout
          anchors.top: parent.top
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.margins: 14
          spacing: 10

          RowLayout {
            Layout.fillWidth: true
            spacing: 12

            Text {
              text: {
                for (var i = 0; i < root.powerProfiles.length; i++) {
                  if (root.powerProfiles[i].id === root.currentProfile) return root.powerProfiles[i].icon
                }
                return "󰾅"
              }
              font.family: CPTheme.fontFamily
              font.pixelSize: 23
              color: profileCard.isFocused ? CPTheme.accent : CPTheme.foreground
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
                  text: "Power Profile"
                  font.family: CPTheme.fontFamily
                  font.pixelSize: 18
                  font.bold: true
                  color: CPTheme.foreground
                }

                Text {
                  visible: profileCard.isFocused
                  text: "• Use [←/→ or h/l] to navigate • [Enter/Space] to set"
                  font.family: CPTheme.fontFamily
                  font.pixelSize: 14
                  color: CPTheme.accent
                  topPadding: 2
                  width: Math.min(implicitWidth, parent.width)
                  wrapMode: Text.WordWrap
                }
              }

              Text {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: {
                  for (var i = 0; i < root.powerProfiles.length; i++) {
                    if (root.powerProfiles[i].id === root.currentProfile) return root.powerProfiles[i].description
                  }
                  return ""
                }
                font.family: CPTheme.fontFamily
                font.pixelSize: 14
                color: CPTheme.muted
                wrapMode: Text.WordWrap
              }
            }

            RowLayout {
              spacing: 6

              CPButton {
                text: "◀"
                implicitWidth: 32
                implicitHeight: 32
                onClicked: {
                  root.focusedRow = 1
                  if (root.panelRoot) root.panelRoot.focusSection = "content"
                  var cur = (root.profileFocusIndex >= 0) ? root.profileFocusIndex : root.currentProfileIndex()
                  var next = Math.max(0, cur - 1)
                  root.profileFocusIndex = next
                  root.setProfile(root.powerProfiles[next].id)
                }
              }

              CPButton {
                text: "▶"
                implicitWidth: 32
                implicitHeight: 32
                onClicked: {
                  root.focusedRow = 1
                  if (root.panelRoot) root.panelRoot.focusSection = "content"
                  var cur = (root.profileFocusIndex >= 0) ? root.profileFocusIndex : root.currentProfileIndex()
                  var next = Math.min(root.powerProfiles.length - 1, cur + 1)
                  root.profileFocusIndex = next
                  root.setProfile(root.powerProfiles[next].id)
                }
              }
            }
          }

          Flow {
            id: profileFlow
            Layout.fillWidth: true
            width: parent.width
            spacing: 8

            readonly property int count: root.powerProfiles.length
            readonly property int minItemWidth: 110
            readonly property int cols: Math.max(1, Math.min(count, Math.floor((width + spacing) / (minItemWidth + spacing))))
            readonly property real itemWidth: Math.max(70, Math.floor((width - (cols - 1) * spacing) / cols))

            Repeater {
              model: root.powerProfiles

              delegate: Rectangle {
                id: profileChip
                width: profileFlow.itemWidth
                height: 34
                radius: 6

                readonly property bool isActive: (root.currentProfile === modelData.id)
                readonly property bool isFocused: root.isContentFocused && (root.focusedRow === 1) && ((root.profileFocusIndex >= 0 ? root.profileFocusIndex : root.currentProfileIndex()) === index)
                readonly property bool isHovered: profileChipMouse.containsMouse

                color: {
                  if (isActive) {
                    return isHovered ? Qt.rgba(CPTheme.accent.r, CPTheme.accent.g, CPTheme.accent.b, 0.28)
                                     : Qt.rgba(CPTheme.accent.r, CPTheme.accent.g, CPTheme.accent.b, 0.20)
                  }
                  if (isFocused) {
                    return Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.14)
                  }
                  if (isHovered) {
                    return Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.08)
                  }
                  return Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.03)
                }

                border.color: {
                  if (isFocused) {
                    return CPTheme.accent
                  }
                  if (isActive) {
                    return Qt.rgba(CPTheme.accent.r, CPTheme.accent.g, CPTheme.accent.b, 0.6)
                  }
                  if (isHovered) {
                    return Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.28)
                  }
                  return Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.08)
                }
                border.width: isFocused ? 2 : 1

                MouseArea {
                  id: profileChipMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    root.focusedRow = 1
                    root.profileFocusIndex = index
                    if (root.panelRoot) root.panelRoot.focusSection = "content"
                    root.setProfile(modelData.id)
                  }
                }

                RowLayout {
                  anchors.centerIn: parent
                  width: Math.min(implicitWidth, parent.width - 8)
                  spacing: 4

                  Rectangle {
                    visible: profileChip.isActive
                    width: 5
                    height: 5
                    radius: 2.5
                    color: CPTheme.accent
                  }

                  Text {
                    text: modelData.icon
                    font.family: CPTheme.fontFamily
                    font.pixelSize: 16
                    color: profileChip.isActive ? CPTheme.accent : (profileChip.isFocused || profileChip.isHovered ? CPTheme.foreground : CPTheme.muted)
                  }

                  Text {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    elide: Text.ElideRight
                    text: modelData.title
                    font.family: CPTheme.fontFamily
                    font.pixelSize: 14
                    font.bold: profileChip.isActive || profileChip.isFocused
                    color: profileChip.isActive ? CPTheme.accent : (profileChip.isFocused || profileChip.isHovered ? CPTheme.foreground : CPTheme.muted)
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
