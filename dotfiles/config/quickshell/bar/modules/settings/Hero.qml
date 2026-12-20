import QtQuick
import QtQuick.Layouts
import qs.theme

// Omarchy PanelHero adapted: big status icon left, title/meta labels, and
// an optional trailing control (toggle switch) pinned to the right edge.
Item {
  id: root

  property string icon: ""
  property color iconColor: Theme.primary
  property real iconSize: 28
  property string title: ""
  property string meta: ""
  property Component trailing: null

  implicitWidth: 300
  implicitHeight: Math.max(iconText.implicitHeight, labels.implicitHeight, trailingLoader.implicitHeight)

  Text {
    id: iconText
    anchors.left: parent.left
    anchors.verticalCenter: parent.verticalCenter
    text: root.icon
    font.family: "Mononoki Nerd Font"
    font.pixelSize: root.iconSize
    color: root.iconColor
  }

  Column {
    id: labels
    anchors.left: iconText.right
    anchors.leftMargin: 12
    anchors.right: trailingLoader.left
    anchors.rightMargin: trailingLoader.item ? 12 : 0
    anchors.verticalCenter: parent.verticalCenter
    spacing: 2

    Text {
      width: parent.width
      visible: root.title !== ""
      text: root.title
      textFormat: Text.PlainText
      elide: Text.ElideRight
      font.family: "Inter SemiBold"
      font.pixelSize: 17
      font.bold: true
      color: Theme.on_surface
    }

    Text {
      width: parent.width
      visible: root.meta !== ""
      text: root.meta
      textFormat: Text.PlainText
      elide: Text.ElideRight
      font.family: "Mononoki Nerd Font"
      font.pixelSize: 13
      color: Theme.on_surface_variant
    }
  }

  Loader {
    id: trailingLoader
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    sourceComponent: root.trailing
    visible: item !== null
  }
}
