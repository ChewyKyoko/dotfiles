import QtQuick
import QtQuick.Layouts

Rectangle {
    id: root
    property string text: ""
    property string iconText: ""
    signal clicked()

    implicitWidth: btnRow.implicitWidth + 28
    implicitHeight: 30
    radius: 6
    color: btnMouse.containsMouse && enabled
        ? Qt.rgba(CPTheme.accent.r, CPTheme.accent.g, CPTheme.accent.b, 0.18)
        : Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.06)
    border.color: btnMouse.containsMouse && enabled
        ? CPTheme.accent
        : Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.15)
    border.width: 1
    opacity: enabled ? 1.0 : 0.45

    MouseArea {
        id: btnMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (root.enabled) root.clicked()
        }
    }

    RowLayout {
        id: btnRow
        anchors.centerIn: parent
        spacing: 6

        Text {
            visible: root.iconText.length > 0
            text: root.iconText
            font.family: CPTheme.fontFamily
            font.pixelSize: 15
            color: CPTheme.accent
        }

        Text {
            text: root.text
            font.family: CPTheme.fontFamily
            font.pixelSize: 15
            font.bold: true
            color: CPTheme.foreground
        }
    }
}
