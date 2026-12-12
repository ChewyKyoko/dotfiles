import QtQuick
import QtQuick.Controls
import qs.utilities.controlpanel

Item {
    id: root
    property real minimum: 0
    property real maximum: 100
    property real step: 1
    property bool integer: true
    property real value: 50
    signal moved(real v)
    signal released(real v)

    implicitWidth: slider.implicitWidth
    implicitHeight: slider.implicitHeight

    function coerced() {
        return root.integer ? Math.round(slider.value) : slider.value
    }

    Slider {
        id: slider
        anchors.fill: parent
        from: root.minimum
        to: root.maximum
        stepSize: root.step
        snapMode: Slider.SnapAlways
        value: root.value
        onMoved: root.moved(root.coerced())
        onPressedChanged: {
            if (!pressed) root.released(root.coerced())
        }

        background: Rectangle {
            x: slider.leftPadding
            width: slider.availableWidth
            anchors.verticalCenter: parent.verticalCenter
            implicitHeight: 4
            radius: 2
            color: Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.25)

            Rectangle {
                width: slider.visualPosition * parent.width
                height: parent.height
                radius: 2
                color: CPTheme.accent
            }
        }

        handle: Rectangle {
            anchors.centerIn: parent
            implicitWidth: 14
            implicitHeight: 14
            radius: 7
            color: CPTheme.accent
            border.width: 2
            border.color: CPTheme.background
        }
    }
}
