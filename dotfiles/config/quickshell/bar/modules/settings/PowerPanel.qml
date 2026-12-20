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

  Process {
    id: stateProcess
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
        } catch (e) { console.warn("PowerPanel: JSON parse error", e) }
      }
    }
  }

  Process {
    id: setProfileProcess
    onRunningChanged: {
      if (!running) {
        stateProcess.command = ["bash", scriptDir + "/controlpanel-power.sh", "get-state"]
        stateProcess.running = true
      }
    }
  }

  Process {
    id: setStayAwakeProcess
    onRunningChanged: {
      if (!running) {
        stateProcess.command = ["bash", scriptDir + "/controlpanel-power.sh", "get-state"]
        stateProcess.running = true
      }
    }
  }

  function refresh() {
    if (stateProcess.running) return
    stateProcess.command = ["bash", scriptDir + "/controlpanel-power.sh", "get-state"]
    stateProcess.running = true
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

  Component.onCompleted: refresh()

  ColumnLayout {
    anchors.fill: parent
    spacing: 10

    Hero {
      Layout.fillWidth: true
      icon: root.acOnline ? "󰂄" : "󰂅"
      iconColor: root.acOnline ? Theme.primary : (root.batteryCapacity > 20 ? Theme.on_surface : Theme.urgent)
      title: root.batteryPresent ? ("Battery: " + root.batteryCapacity + "%") : "AC Power"
      meta: root.acOnline ? (root.batteryPresent ? "Charging • " + root.batteryStatus : "AC Connected") : ("On Battery • " + root.batteryStatus)
      trailing: Component {
        Rectangle {
          implicitWidth: 56
          implicitHeight: 22
          width: 56
          height: 22
          radius: 8
          color: root.acOnline ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.20) : Theme.surface_container_high
          Text {
            anchors.centerIn: parent
            text: root.acOnline ? "AC" : "BAT"
            font.pixelSize: 12; font.bold: true
            color: root.acOnline ? Theme.primary : Theme.on_surface_variant
          }
        }
      }
    }

    Separator { Layout.fillWidth: true }

    ColumnLayout {
      visible: root.profilesAvailable
      Layout.fillWidth: true
      spacing: 6

      SectionHeader { text: "POWER PROFILE" }

      Repeater {
        model: root.powerProfiles

        delegate: Rectangle {
          Layout.fillWidth: true
          implicitHeight: 46
          radius: 8
          color: (modelData.id === root.profile) ? Theme.surface_container_high : (profHover ? Theme.surface_container : "transparent")
          readonly property bool profHover: profMouse.containsMouse

          MouseArea { id: profMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.setProfile(modelData.id) }

          RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            spacing: 10

            Text {
              text: modelData.icon
              font.family: "Mononoki Nerd Font"
              font.pixelSize: 16
              color: modelData.id === root.profile ? Theme.primary : Theme.on_surface_variant
            }

            Text { Layout.fillWidth: true; text: modelData.label; font.family: "Inter SemiBold"; font.pixelSize: 15; color: Theme.on_surface }

            Rectangle {
              implicitWidth: 14; implicitHeight: 14; radius: 8
              color: modelData.id === root.profile ? Theme.primary : "transparent"
              border.color: Theme.outline_variant
              border.width: modelData.id === root.profile ? 0 : 1
              Text {
                anchors.centerIn: parent
                text: "✓"
                font.pixelSize: 10
                color: Theme.on_primary
                visible: modelData.id === root.profile
              }
            }
          }
        }
      }
    }

    Rectangle {
      Layout.fillWidth: true
      implicitHeight: 46
      radius: 8
      color: awakeHover ? Theme.surface_container_high : "transparent"
      readonly property bool awakeHover: awakeMouse.containsMouse

      MouseArea { id: awakeMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleStayAwake() }

      RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 12
        spacing: 10

        Text { text: "\uf186"; font.family: "Mononoki Nerd Font"; font.pixelSize: 16; color: root.stayAwake ? Theme.primary : Theme.on_surface_variant }
        Text { Layout.fillWidth: true; text: "Stay Awake"; font.family: "Inter SemiBold"; font.pixelSize: 15; color: Theme.on_surface }

        ToggleSwitch {
          checked: root.stayAwake
          onToggled: function(on) { if (on !== root.stayAwake) root.toggleStayAwake() }
        }
      }
    }
  }
}
