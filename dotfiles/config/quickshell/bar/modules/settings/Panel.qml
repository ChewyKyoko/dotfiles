import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.theme

// Omarchy Panel adapted: owns open state, hover/click arming from its bar
// button, and an overlay PanelWindow anchored under the bar. Content
// (<Id>Panel.qml) loads lazily on first hover-arm and stays resident.
Item {
  id: root

  required property var bar
  property var settingsHost: null

  property string panelId: ""
  property int panelWidth: 360
  property int contentHeight: 300

  property bool opened: false
  // Content loads lazily on first hover-arm/open, then stays resident.
  property bool warmed: false
  readonly property bool open: opened

  onOpenedChanged: {
    var hasPanelActive = contentLoader.item && "panelActive" in contentLoader.item
    if (hasPanelActive)
      contentLoader.item.panelActive = opened
    if (opened && contentLoader.item && contentLoader.item.refresh && !hasPanelActive)
      contentLoader.item.refresh()
  }

  // M3-style motion: emphasized decelerate in, faster accelerate out.
  // No overshoot/bounce on utility dropdowns.
  property real shown: opened ? 1 : 0
  property real fade: opened ? 1 : 0

  Behavior on shown {
    NumberAnimation {
      duration: root.opened ? 160 : 120
      easing.type: Easing.OutCubic
    }
  }

  Behavior on fade {
    NumberAnimation {
      duration: root.opened ? 140 : 110
      easing.type: Easing.OutCubic
    }
  }

  readonly property int maxHeight: (win.screen ? win.screen.height : 900) - 140

  IpcHandler {
    target: "settingsPanel-" + root.panelId
    function toggle(): void { root.toggle() }
    function open(): void { root.show() }
    function close(): void { root.hide() }
  }

  Timer {
    id: hoverOpenTimer
    interval: 400
    repeat: false
    onTriggered: root.show()
  }

  Timer {
    id: hoverCloseTimer
    interval: 650
    repeat: false
    onTriggered: root.hide()
  }

  function show() {
    warmed = true
    hoverCloseTimer.stop()
    var pill = root.parent
    if (pill && root.bar && root.bar.contentItem) {
      var p = pill.mapToItem(root.bar.contentItem, 0, 0)
      var cx = p.x + pill.width / 2
      var sw = win.screen ? win.screen.width : 1920
      win.margins.left = Math.max(8, Math.min(cx - root.panelWidth / 2, sw - root.panelWidth - 8))
    }
    opened = true
  }

  function hide() {
    hoverOpenTimer.stop()
    opened = false
  }

  function toggle() {
    if (opened)
      hide()
    else
      show()
  }

  function armHover() {
    warmed = true
    hoverCloseTimer.stop()
    hoverOpenTimer.restart()
  }

  function releaseHover() {
    hoverOpenTimer.stop()
    hoverCloseTimer.restart()
  }

  PanelWindow {
    id: win

    visible: root.opened || card.opacity > 0.01
    anchors { top: true; left: true }
    margins.top: (root.bar ? root.bar.implicitHeight : 50) + 5
    implicitWidth: root.panelWidth
    implicitHeight: Math.min(contentWrap.implicitHeight + 24, root.maxHeight)

    color: "transparent"

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "settings-panel"
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    Rectangle {
      id: card
      anchors.fill: parent
      color: Theme.surface_container
      radius: BarLayout.cornerRadius
      border.color: Theme.outline_variant
      border.width: 1
      opacity: root.fade
      scale: 0.97 + 0.03 * root.shown
      transformOrigin: Item.Top
      transform: Translate { y: (1 - root.shown) * -10 }

      Item {
        id: contentWrap
        width: parent.width
        implicitHeight: contentCol.implicitHeight
        anchors.top: parent.top
        anchors.topMargin: 12
        anchors.left: parent.left
        anchors.leftMargin: 12
        anchors.right: parent.right
        anchors.rightMargin: 12

        ColumnLayout {
          id: contentCol
          width: contentWrap.width
          spacing: 10

          Loader {
            id: contentLoader
            Layout.fillWidth: true
            Layout.preferredHeight: contentLoader.item && contentLoader.item.preferredContentHeight > 0
              ? Math.min(contentLoader.item.preferredContentHeight, root.contentHeight)
              : root.contentHeight
            source: root.panelId.charAt(0).toUpperCase() + root.panelId.slice(1) + "Panel.qml"
            active: root.warmed

            onLoaded: {
              if (item) {
                item.anchors.fill = contentLoader
                if ("openSettingsRequested" in item) {
                  item.openSettingsRequested.connect(function(page) {
                    root.hide()
                    if (root.settingsHost && root.settingsHost.openPage) {
                      root.settingsHost.openPage(page || root.settingsHost.activePage)
                    } else {
                      Quickshell.execDetached(["quickshell", "--config", "quickshell", "ipc", "call", "connectivitySettings", "open", page || ""])
                    }
                  })
                }
              }
            }
          }
        }
      }

      // Topmost hover tracker: the Flickable's internal MouseArea would
      // otherwise win hover and entered would never fire here. NoButton
      // keeps clicks flowing to the tiles/sliders underneath.
      MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
        onEntered: root.show()
        onExited: root.releaseHover()
      }

      Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) {
          root.hide()
          event.accepted = true
        }
      }
    }
  }
}
