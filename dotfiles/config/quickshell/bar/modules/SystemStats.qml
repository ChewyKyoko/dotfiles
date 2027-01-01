import QtQuick
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import qs.theme
import qs.bar.modules.settings

Rectangle {
    id: root

    required property var windowHandle
    property var settingsWindow: null

    implicitWidth: contentLayout.width + 30
    implicitHeight: contentLayout.height + 18
    color: Theme.surface_container
    radius: height / 2

    readonly property var activeSink: Pipewire.defaultAudioSink
    readonly property bool isMuted: activeSink?.audio?.muted ?? true
    readonly property real volumeLevel: activeSink?.audio?.volume ?? 0.0

    readonly property var wifiDevice: {
        var devs = Networking.devices ? Networking.devices.values : [];
        for (var i = 0; i < devs.length; i++) {
            if (devs[i] && devs[i].type === DeviceType.Wifi)
                return devs[i];
        }
        return null;
    }

    readonly property var activeWifi: {
        if (!wifiDevice || !wifiDevice.networks)
            return null;
        var nets = wifiDevice.networks.values;
        for (var i = 0; i < nets.length; i++) {
            if (nets[i] && nets[i].connected)
                return nets[i];
        }
        return null;
    }

    readonly property var btAdapter: Bluetooth.defaultAdapter
    readonly property bool btPowered: btAdapter ? btAdapter.enabled : false
    readonly property bool btConnected: {
        if (!btAdapter || !btAdapter.devices)
            return false;
        var devs = btAdapter.devices.values;
        for (var i = 0; i < devs.length; i++) {
            if (devs[i] && devs[i].connected)
                return true;
        }
        return false;
    }

    PwObjectTracker {
        objects: root.activeSink ? [root.activeSink] : []
    }

    // Click (outside the volume mute target) or hover opens the control center.
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor

        onPressed: mouse => {
            if (mouse.button === Qt.RightButton) {
                controlCenter.hide()
                if (root.settingsWindow && root.settingsWindow.openPage)
                    root.settingsWindow.openPage("wifi")
                return
            }
            if (mouse.button !== Qt.LeftButton)
                return
            var lx = contentLayout.x + volumeModule.x
            if (mouse.x >= lx && mouse.x <= lx + volumeModule.width)
                return
            controlCenter.toggle()
        }

        onEntered: controlCenter.armHover()
        onExited: controlCenter.releaseHover()
    }

    Panel {
        id: controlCenter
        panelId: "controlCenter"
        panelWidth: 420
        contentHeight: 520
        bar: root.windowHandle
        settingsHost: root.settingsWindow
    }

    Row {
        id: contentLayout
        anchors.centerIn: parent
        spacing: 16

        Row {
            id: connectivityIcons
            anchors.verticalCenter: parent.verticalCenter
            spacing: 12

            Text {
                anchors.verticalCenter: parent.verticalCenter
                font.family: "Material Symbols Rounded"
                font.pixelSize: 18
                color: (Networking.wifiEnabled && root.activeWifi) ? Theme.primary : Theme.on_surface_variant
                text: {
                    if (!Networking.wifiEnabled) return "wifi_off";
                    if (!root.activeWifi) return "wifi_find";
                    var s = Math.round((root.activeWifi.signalStrength || 0) * 100);
                    if (s >= 80) return "signal_wifi_4_bar";
                    if (s >= 55) return "network_wifi_3_bar";
                    if (s >= 30) return "network_wifi_2_bar";
                    return "network_wifi_1_bar";
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                font.family: "Material Symbols Rounded"
                font.pixelSize: 18
                color: root.btConnected ? Theme.primary : Theme.on_surface_variant
                text: !root.btPowered ? "bluetooth_disabled" : (root.btConnected ? "bluetooth_connected" : "bluetooth")
            }
        }

        Item {
            id: volumeModule
            width: volumeIcon.implicitWidth
            height: Math.max(volumeIcon.implicitHeight, 22)
            anchors.verticalCenter: parent.verticalCenter

            Text {
                id: volumeIcon
                anchors.centerIn: parent
                font {
                    family: "Mononoki Nerd Font"
                    pixelSize: 16
                }
                color: root.isMuted ? Theme.critical : Theme.primary

                text: {
                    if (!root.activeSink?.audio)
                        return "";
                    if (root.isMuted)
                        return "";
                    if (root.volumeLevel >= 0.6)
                        return "";
                    if (root.volumeLevel >= 0.3)
                        return "";
                    return "";
                }
            }

            TapHandler {
                onTapped: if (root.activeSink?.audio)
                    root.activeSink.audio.muted = !root.isMuted
                cursorShape: Qt.PointingHandCursor
            }
        }

        Rectangle {
            visible: batteryModule.isVisible
            width: 1
            height: 16
            color: Theme.outline_variant
            anchors.verticalCenter: parent.verticalCenter
        }

        Row {
            id: batteryModule
            spacing: 8

            readonly property bool isVisible: UPower.displayDevice?.isPresent ?? false
            readonly property real capacity: (UPower.displayDevice?.percentage ?? 0) * 100
            readonly property bool isCharging: UPower.displayDevice?.state === UPowerDeviceState.Charging

            visible: isVisible

            Text {
                id: batteryIcon
                anchors.verticalCenter: parent.verticalCenter
                font {
                    family: "Mononoki Nerd Font"
                    pixelSize: 16
                }

                color: !batteryModule.isCharging && batteryModule.capacity <= 20 ? Theme.critical : Theme.primary

                text: {
                    if (!batteryModule.isVisible)
                        return "";
                    if (batteryModule.isCharging && batteryModule.capacity < 100)
                        return "";

                    if (batteryModule.capacity >= 90)
                        return "󰂂";
                    if (batteryModule.capacity >= 70)
                        return "󰂀";
                    if (batteryModule.capacity >= 50)
                        return "󰁾";
                    if (batteryModule.capacity >= 30)
                        return "󰁼";
                    if (batteryModule.capacity >= 10)
                        return "󰁺";
                    return "󰂃";
                }
            }

            Text {
                id: batteryLabel
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.on_surface
                font {
                    family: "Roboto"
                    pixelSize: 16
                    weight: Font.Bold
                }
                text: Math.round(batteryModule.capacity) + "%"
            }
        }
    }
}
