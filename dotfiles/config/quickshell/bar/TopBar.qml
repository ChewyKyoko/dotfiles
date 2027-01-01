import Quickshell
import Quickshell.Wayland
import QtQuick
import "modules"
import qs.theme

Variants {
    id: root
    model: Quickshell.screens
    property var settingsWindow: null

    delegate: PanelWindow {
        id: mainBar

        required property var modelData
        screen: modelData

        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "quickshell-topbar"

        anchors {
            top: true
            left: true
            right: true
        }

        color: "transparent"
        implicitHeight: BarLayout.topBarHeight

        Workspaces {
            id: workspaceModule
            targetMonitor: modelData.name

            anchors {
                left: parent.left
                leftMargin: 15
                verticalCenter: parent.verticalCenter
            }
        }

        Calendar {
            id: calendarModule
            anchors.centerIn: parent
        }

        SystemTray {
            id: trayModule
            windowHandle: mainBar

            anchors {
                right: statusModule.left
                rightMargin: 24
                verticalCenter: parent.verticalCenter
            }
        }

        SystemStats {
            id: statusModule
            windowHandle: mainBar
            settingsWindow: root.settingsWindow

            anchors {
                right: parent.right
                rightMargin: 15
                verticalCenter: parent.verticalCenter
            }
        }
    }
}
