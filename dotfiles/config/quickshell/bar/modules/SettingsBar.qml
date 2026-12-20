import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.theme
import qs.bar.modules.settings

// Bar pills in the existing capsule style; each pill owns one Panel
// (Omarchy bar-widget + panel pairing). Hover arms, press toggles.
Item {
  id: root

  required property var bar

  readonly property var defs: [
    { id: "network", icon: "", title: "Network & Wi-Fi", height: 360 },
    { id: "bluetooth", icon: "󰂯", title: "Bluetooth", height: 340 },
    { id: "displays", icon: "󰍹", title: "Displays", height: 230 },
    { id: "power", icon: "󰂄", title: "Power & Battery", height: 340 }
  ]

  implicitWidth: contentRow.implicitWidth + 24
  implicitHeight: contentRow.implicitHeight + 18

  function closeOthers(except) {
    for (var i = 0; i < pillRepeater.count; i++) {
      var it = pillRepeater.itemAt(i)
      if (!it)
        continue
      for (var j = 0; j < it.children.length; j++) {
        var c = it.children[j]
        if (c !== except && "opened" in c)
          c.hide()
      }
    }
  }

  Row {
    id: contentRow
    anchors.centerIn: parent
    spacing: 6

    Repeater {
      id: pillRepeater
      model: root.defs

      delegate: Rectangle {
        id: pill

        width: 36
        height: 36
        color: Theme.surface_container
        radius: height / 2

        Text {
          anchors.centerIn: parent
          text: root.defs[index].icon
          font.family: "Mononoki Nerd Font"
          font.pixelSize: 16
          color: Theme.primary
        }

        Panel {
          id: panel
          panelId: root.defs[index].id
          title: root.defs[index].title
          icon: root.defs[index].icon
          contentHeight: root.defs[index].height
          bar: root.bar
        }

        Connections {
          target: panel
          function onAboutToOpen() { root.closeOthers(panel) }
        }

        MouseArea {
          anchors.fill: parent
          hoverEnabled: true

          onPressed: mouse => {
            if (mouse.button === Qt.LeftButton)
              panel.toggle()
          }

          onEntered: panel.armHover()
          onExited: panel.releaseHover()
        }
      }
    }
  }
}
