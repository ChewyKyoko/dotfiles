import QtQuick
import QtQuick.Layouts
import qs.theme

// Material 3 Expressive page hero / status card: rounded leading icon badge,
// Roboto title + supporting text, and an optional trailing control (switch or
// action button). Strictly monochrome Theme tokens.
Rectangle {
  id: root

  property string icon: ""
  property bool active: false
  property color iconColor: active ? Theme.on_primary : Theme.on_surface_variant
  property color badgeColor: active ? Theme.primary : Theme.surface_container_high
  property real iconSize: 28
  property string title: ""
  property string meta: ""
  property Component trailing: null
  property bool cardStyle: true

  implicitWidth: 360
  implicitHeight: row.implicitHeight + (cardStyle ? 34 : 0)
  radius: cardStyle ? 24 : 0
  color: cardStyle ? Theme.surface_container_low : "transparent"

  Behavior on color { ColorAnimation { duration: 160; easing.type: Easing.OutCubic } }

  RowLayout {
    id: row
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    anchors.leftMargin: root.cardStyle ? 20 : 0
    anchors.rightMargin: root.cardStyle ? 20 : 0
    spacing: 16

    Rectangle {
      id: badge
      visible: root.icon !== ""
      Layout.preferredWidth: 52
      Layout.preferredHeight: 52
      radius: root.active ? 26 : 16
      color: root.badgeColor

      Behavior on radius { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
      Behavior on color { ColorAnimation { duration: 160; easing.type: Easing.OutCubic } }

      Text {
        anchors.centerIn: parent
        text: root.icon
        font.family: "Material Symbols Rounded"
        font.pixelSize: root.iconSize
        color: root.iconColor
      }
    }

    ColumnLayout {
      Layout.fillWidth: true
      spacing: 3

      Text {
        Layout.fillWidth: true
        visible: root.title !== ""
        text: root.title
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font.family: "Roboto"
        font.pixelSize: 24
        font.weight: Font.DemiBold
        color: Theme.on_surface
      }

      Text {
        Layout.fillWidth: true
        visible: root.meta !== ""
        text: root.meta
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font.family: "Roboto"
        font.pixelSize: 15
        color: Theme.on_surface_variant
      }
    }

    Loader {
      id: trailingLoader
      Layout.alignment: Qt.AlignVCenter
      sourceComponent: root.trailing
      visible: item !== null
    }
  }
}
