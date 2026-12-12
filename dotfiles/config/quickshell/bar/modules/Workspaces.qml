import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme
import qs.bar.widgets

Rectangle {
    id: root

    property string targetMonitor: ""

    readonly property int animDurationShort: 150
    readonly property int animDurationLong: 200
    readonly property int dotHeight: 20
    readonly property int spacingAmount: 10

    property var tags: []
    property int retryDelay: 1000

    implicitWidth: mainLayout.width + 30
    implicitHeight: mainLayout.height + 18
    color: Theme.surface_container
    radius: height / 2

    function updateFromJson(jsonText) {
        try {
            var data = JSON.parse(jsonText);
            var allTags = data.all_tags;
            if (!allTags) return;

            for (var mi = 0; mi < allTags.length; mi++) {
                if (allTags[mi].monitor === root.targetMonitor) {
                    // Show only tags 1-6 (index >= 1 && <= 6)
                    var all = allTags[mi].tags || [];
                    root.tags = all.filter(function(t) { return t.index >= 1 && t.index <= 6; });
                    return;
                }
            }
            root.tags = [];
        } catch (e) {
            console.error("Workspaces: failed to parse tags JSON", e);
        }
    }

    Process {
        id: watchProcess
        command: ["mmsg", "watch", "all-tags"]
        running: true
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: function(data) {
                root.retryDelay = 1000;
                root.updateFromJson(data.trim());
            }
        }
        onRunningChanged: {
            if (!running) {
                respawnTimer.interval = root.retryDelay;
                respawnTimer.restart();
                root.retryDelay = Math.min(root.retryDelay * 2, 30000);
            }
        }
    }

    Timer {
        id: respawnTimer
        interval: 1000
        onTriggered: watchProcess.running = true
    }

    Row {
        id: mainLayout
        anchors.centerIn: parent
        spacing: root.spacingAmount

        Repeater {
            model: root.tags

            delegate: Rectangle {
                id: workspaceDot

                visible: modelData.index >= 1

                width: {
                    if (!visible) return 0;
                    if (modelData.is_active) return 40;
                    if (dotMouseArea.hovered) return 32;
                    return 24;
                }

                height: root.dotHeight
                radius: height / 2

                color: {
                    if (modelData.is_urgent) return Theme.critical;
                    if (modelData.is_active) return Theme.primary;
                    if (modelData.client_count > 0) return Theme.secondary;
                    return dotMouseArea.hovered ? Theme.on_surface_variant : Theme.outline;
                }

                Behavior on width {
                    NumberAnimation {
                        duration: root.animDurationLong
                        easing.type: Easing.OutBack
                    }
                }

                Behavior on color {
                    ColorAnimation {
                        duration: root.animDurationShort
                    }
                }

                Ripple {
                    id: dotRipple
                    cornerRadius: height / 2
                    rippleColor: workspaceDot.color
                }

                TapHandler {
                    onPressedChanged: if (pressed)
                        dotRipple.trigger(point.position.x, point.position.y)
                    onTapped: {
                        Quickshell.execDetached({
                            command: ["mmsg", "dispatch", "view," + modelData.index + ",0"]
                        });
                    }
                }

                HoverHandler {
                    id: dotMouseArea
                    cursorShape: Qt.PointingHandCursor
                }
            }
        }
    }
}
