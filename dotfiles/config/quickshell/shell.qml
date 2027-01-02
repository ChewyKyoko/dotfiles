//@ pragma IconTheme Papirus
//@ pragma UseQApplication

import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import "bar"
import "bar/modules/settings"
import "theme"
import qs.utilities.clipboard
import qs.utilities.emoji
import qs.utilities.launcher
import qs.utilities.wallpaper
import qs.popups
import qs.services

ShellRoot {
	id: root

	BezelsMask {
        id: desktopBezels
    }

    TopBar {
        id: topBar
        settingsWindow: connectivitySettingsWindow
    }

    // Standalone Connectivity Settings window (Windows/Android Settings style)
    PanelWindow {
        id: connectivitySettingsWindow

        property string activePage: "wifi"
        property bool isOpen: false
        property bool contentWarmed: false
        property real reveal: isOpen ? 1.0 : 0.0

        Behavior on reveal {
            NumberAnimation {
                duration: connectivitySettingsWindow.isOpen ? 160 : 120
                easing.type: Easing.OutCubic
            }
        }

        visible: isOpen || reveal > 0.01
        color: "transparent"

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "connectivity-settings"
        WlrLayershell.keyboardFocus: isOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        exclusiveZone: -1

        function openPage(page) {
            if (page === "bluetooth" || page === "wifi")
                activePage = page;
            isOpen = true;
            settingsCard.forceActiveFocus();
        }

        function closeWindow() {
            isOpen = false;
        }

        function toggleWindow() {
            if (isOpen)
                closeWindow();
            else
                openPage(activePage);
        }

        IpcHandler {
            target: "connectivitySettings"
            function toggle(): void { connectivitySettingsWindow.toggleWindow() }
            function open(page: string): void { connectivitySettingsWindow.openPage(page) }
            function openWifi(): void { connectivitySettingsWindow.openPage("wifi") }
            function openBluetooth(): void { connectivitySettingsWindow.openPage("bluetooth") }
            function close(): void { connectivitySettingsWindow.closeWindow() }
        }

        // Scrim backdrop - click outside to close
        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(Theme.scrim.r, Theme.scrim.g, Theme.scrim.b, 0.42)
            opacity: connectivitySettingsWindow.reveal

            MouseArea {
                anchors.fill: parent
                enabled: connectivitySettingsWindow.isOpen
                onClicked: connectivitySettingsWindow.closeWindow()
            }
        }

        // Centered M3 Expressive surface card
        Rectangle {
            id: settingsCard
            anchors.centerIn: parent
            width: Math.min(1180, parent.width - 48)
            height: Math.min(820, parent.height - 64)
            radius: 32
            color: Theme.surface_container
            border.width: 1
            border.color: Theme.outline_variant
            focus: true
            opacity: connectivitySettingsWindow.reveal
            scale: 0.96 + 0.04 * connectivitySettingsWindow.reveal
            transform: Translate { y: (1 - connectivitySettingsWindow.reveal) * 14 }

            // Swallow clicks so backdrop doesn't dismiss when clicking card
            MouseArea { anchors.fill: parent }

            LazyLoader {
                id: settingsContentLoader
                activeAsync: connectivitySettingsWindow.visible || connectivitySettingsWindow.contentWarmed

                component: Component {
                    ControlCenterPanel {
                        parent: settingsCard
                        anchors.fill: parent
                        anchors.margins: 24
                        mode: "settings"
                        Component.onCompleted: connectivitySettingsWindow.contentWarmed = true
                        activePage: connectivitySettingsWindow.activePage
                        panelActive: connectivitySettingsWindow.isOpen
                        onPageRequested: page => connectivitySettingsWindow.activePage = page
                        onCloseRequested: connectivitySettingsWindow.closeWindow()
                    }
                }
            }
        }
    }

    NotifPopup {
        id: notificationOverlay
    }

    Clipboard {
        id: clipboardWindow
    }

    EmojiPicker {
        id: emojiPickerWindow
    }

    Launcher {
        id: launcherWindow
    }

    WallpaperSelector {
        id: wallpaperSelectorWindow
    }

    VolumePopup {
        id: volumePopupWindow
    }

    BrightnessPopup {
        id: brightnessPopupWindow
    }

    // Wallpaper state watcher - reacts instantly on file change, zero polling
    property string _cachePath: Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache"

    FileView {
        id: wallpaperWatcher
        path: root._cachePath + "/quickshell/wallpaper-state.json"
        watchChanges: true
        onFileChanged: reload()

        JsonAdapter {
            property string wallpaper_path: ""
            onWallpaper_pathChanged: {
                if (wallpaper_path)
                    Theme.wallpaper = "file://" + wallpaper_path.split('/').map(encodeURIComponent).join('/');
            }
        }
    }
}
