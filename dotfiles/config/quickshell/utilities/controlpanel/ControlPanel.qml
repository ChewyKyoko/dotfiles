import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.utilities.controlpanel
import qs.theme as ThemeModule

Item {
  id: root

  IpcHandler {
    target: "controlPanel"
    function toggle(): void {
      root.toggle()
    }
  }

  property string currentCategory: "sound"
  property string focusSection: "content" // "sidebar" or "content"
  property int panelWidth: 1280
  property int panelHeight: 760

  function toggleFocusSection() {
    root.focusSection = (root.focusSection === "sidebar" ? "content" : "sidebar")
  }

  onFocusSectionChanged: {
    if (focusSection === "sidebar") {
      if (categoryLoader.item && typeof categoryLoader.item.blurInput === "function") {
        categoryLoader.item.blurInput()
      }
      returnFocusToKeyCatcher()
    } else {
      if (categoryLoader.item && typeof categoryLoader.item.focusToInput === "function") {
        categoryLoader.item.focusToInput()
      } else {
        returnFocusToKeyCatcher()
      }
    }
  }

  readonly property bool isCompactScreen: window.screen ? (window.screen.height < 650 || window.screen.width < 1000) : false
  property int lastScreenWidth: 0
  property int lastScreenHeight: 0

  function fitWindowToScreen(forceReset) {
    if (!window.screen) return
    var scrW = window.screen.width
    var scrH = window.screen.height
    if (scrW <= 0 || scrH <= 0) return

    var screenChanged = (lastScreenWidth !== 0 && lastScreenHeight !== 0) && (lastScreenWidth !== scrW || lastScreenHeight !== scrH)
    lastScreenWidth = scrW
    lastScreenHeight = scrH

    var marginH = scrW < 800 ? 16 : 34
    var marginV = scrH < 600 ? 48 : (scrH < 800 ? 64 : 80)

    var maxW = Math.max(320, scrW - marginH)
    var maxH = Math.max(260, scrH - marginV)

    var desiredW = 1280
    var desiredH = root.isCompactScreen ? 620 : 760

    var targetW = Math.min(desiredW, maxW)
    var targetH = Math.min(desiredH, maxH)

    if (forceReset || screenChanged || root.panelWidth > maxW || root.panelHeight > maxH || root.panelWidth <= 0 || root.panelHeight <= 0) {
      root.panelWidth = targetW
      root.panelHeight = targetH
    }
  }

  Timer {
    id: screenRefitTimer
    interval: 250
    repeat: false
    onTriggered: root.fitWindowToScreen(true)
  }

  Timer {
    id: screenRefitSecondaryTimer
    interval: 650
    repeat: false
    onTriggered: root.fitWindowToScreen(true)
  }

  function notifySettingChanged() {
    root.fitWindowToScreen(true)
    screenRefitTimer.restart()
    screenRefitSecondaryTimer.restart()
  }

  readonly property var categories: [
    { id: "sound", label: "Sound", icon: "󰕾", key: "1", view: "SoundView.qml" },
    { id: "network", label: "Network & Wi-Fi", icon: "󰤨", key: "2", view: "NetworkView.qml" },
    { id: "bluetooth", label: "Bluetooth", icon: "󰂯", key: "3", view: "BluetoothView.qml" },
    { id: "power", label: "Power & Battery", icon: "󰂄", key: "4", view: "PowerView.qml" },
    { id: "displays", label: "Displays", icon: "󰍹", key: "5", view: "DisplaysView.qml" }
  ]

  readonly property var categoryMap: {
    var map = {}
    for (var i = 0; i < categories.length; i++) {
      map[categories[i].id] = categories[i]
    }
    return map
  }

  readonly property bool panelVisible: window.visible
  readonly property int currentIndex: Math.max(0, categories.findIndex(function(c) { return c.id === root.currentCategory }))

  function open() {
    root.fitWindowToScreen(false)
    window.visible = true
    if (categoryLoader.item && typeof categoryLoader.item.refresh === "function") {
      categoryLoader.item.refresh()
    }
    Qt.callLater(function() {
      if (root.focusSection === "sidebar" && keyCatcher) {
        keyCatcher.forceActiveFocus()
      } else if (root.focusSection === "content") {
        if (categoryLoader.item && typeof categoryLoader.item.focusToInput === "function") {
          categoryLoader.item.focusToInput()
        } else if (keyCatcher) {
          keyCatcher.forceActiveFocus()
        }
      }
    })
  }

  function close() {
    window.visible = false
  }

  function dismiss() {
    close()
  }

  function toggle() {
    if (window.visible) {
      close()
    } else {
      open()
    }
  }

  function cycleCategory(delta) {
    var ids = categories.map(function(c) { return c.id })
    var idx = ids.indexOf(currentCategory)
    if (idx < 0) idx = 0
    var nextIdx = (idx + delta + ids.length) % ids.length
    currentCategory = ids[nextIdx]
    ensureSidebarCategoryVisible(nextIdx)
  }

  function ensureSidebarCategoryVisible(index) {
    if (!sidebarScroll || !sidebarScroll.contentItem) return
    var flick = sidebarScroll.contentItem
    var itemY = index * 50
    var itemH = 44
    var viewH = sidebarScroll.availableHeight > 50 ? sidebarScroll.availableHeight : (sidebarScroll.height > 50 ? sidebarScroll.height : 500)
    var margin = 16

    if (itemY - margin < flick.contentY) {
      flick.contentY = Math.max(0, itemY - margin)
    } else if (itemY + itemH + margin > flick.contentY + viewH) {
      var maxScroll = Math.max(0, flick.contentHeight - viewH)
      flick.contentY = Math.min(maxScroll, Math.max(0, itemY + itemH + margin - viewH))
    }
  }

  onCurrentCategoryChanged: {
    var ids = categories.map(function(c) { return c.id })
    var idx = ids.indexOf(currentCategory)
    if (idx >= 0) {
      Qt.callLater(function() {
        ensureSidebarCategoryVisible(idx)
      })
    }
  }

  function returnFocusToKeyCatcher() {
    if (keyCatcher) keyCatcher.forceActiveFocus()
    Qt.callLater(function() {
      if (keyCatcher && root.focusSection === "sidebar") {
        keyCatcher.forceActiveFocus()
      }
    })
  }

  PanelWindow {
    id: window
    visible: false
    color: "transparent"

    anchors {
      top: true
      bottom: true
      left: true
      right: true
    }

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "controlpanel"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
    exclusiveZone: -1

    onScreenChanged: {
      root.fitWindowToScreen(true)
    }

    Connections {
      target: Quickshell
      ignoreUnknownSignals: true
      function onScreensChanged() {
        root.fitWindowToScreen(true)
      }
    }

    onVisibleChanged: {
      if (visible) {
        root.fitWindowToScreen(false)
        Qt.callLater(function() {
          if (root.focusSection === "sidebar" && keyCatcher) {
            keyCatcher.forceActiveFocus()
          } else if (root.focusSection === "content") {
            if (categoryLoader.item && typeof categoryLoader.item.focusToInput === "function") {
              categoryLoader.item.focusToInput()
            } else if (keyCatcher) {
              keyCatcher.forceActiveFocus()
            }
          }
        })
      }
    }

    MouseArea {
      anchors.fill: parent
      onClicked: root.dismiss()
    }

    Rectangle {
      id: panelCard
      anchors {
        top: parent.top
        horizontalCenter: parent.horizontalCenter
        topMargin: Math.max(16, (parent.height - height) / 2)
      }

      Behavior on anchors.topMargin {
        NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
      }
      width: Math.min(root.panelWidth, window.width - 32)
      height: Math.min(root.panelHeight, window.height - 32)
      radius: ThemeModule.Layout.cornerRadius
      color: CPTheme.background
      border.color: Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.15)
      border.width: 1

      MouseArea {
        anchors.fill: parent
        onClicked: function(mouse) { mouse.accepted = true }
      }


    Item {
      id: keyCatcher
      anchors.fill: parent
      focus: true

      readonly property bool inputBlocked: categoryLoader.item && categoryLoader.item.hasActiveInput === true

      function doMove(dx, dy) {
        if (root.focusSection === "sidebar") {
          if (dy !== 0) {
            root.cycleCategory(dy)
          } else if (dx > 0) {
            root.focusSection = "content"
            if (categoryLoader.item && typeof categoryLoader.item.focusToInput === "function") {
              categoryLoader.item.focusToInput()
            }
          }
        } else {
          if (categoryLoader.item && typeof categoryLoader.item.handleMove === "function") {
            var handled = categoryLoader.item.handleMove(dx, dy)
            if (handled === false && dx < 0) {
              root.focusSection = "sidebar"
            }
          } else if (dx < 0) {
            root.focusSection = "sidebar"
          }
        }
      }

      function doTextKey(key) {
        if (root.focusSection === "content" && categoryLoader.item && typeof categoryLoader.item.handleTextKey === "function") {
          var handled = categoryLoader.item.handleTextKey(key)
          if (handled === true) return true
          if (handled === false && (key === "h" || key === "H")) {
            root.focusSection = "sidebar"
            return true
          }
          return handled
        }

        if (root.focusSection === "sidebar") {
          if (key === "1") { root.currentCategory = "sound" }
          else if (key === "2") { root.currentCategory = "network" }
          else if (key === "3") { root.currentCategory = "bluetooth" }
          else if (key === "4") { root.currentCategory = "power" }
          else if (key === "5") { root.currentCategory = "displays" }
          else { return false }
          return true
        }
        return false
      }

      function doActivate() {
        if (root.focusSection === "sidebar") {
          root.focusSection = "content"
        } else {
          if (categoryLoader.item && typeof categoryLoader.item.handleActivate === "function") {
            categoryLoader.item.handleActivate()
          }
        }
      }

      function doScroll(key, modifiers) {
        if (categoryLoader.item && categoryLoader.item.hasActiveInput === true) return false

        var targetScroll = null
        if (root.focusSection === "sidebar") {
          targetScroll = sidebarScroll
        } else if (categoryLoader.item) {
          if (categoryLoader.item.scrollArea) targetScroll = categoryLoader.item.scrollArea
        }

        if (!targetScroll || !targetScroll.contentItem) return false
        var flick = targetScroll.contentItem
        var pageStep = Math.max(120, targetScroll.height * 0.7)
        var maxScroll = Math.max(0, flick.contentHeight - flick.height)

        if (key === Qt.Key_PageDown) {
          flick.contentY = Math.max(0, Math.min(maxScroll, flick.contentY + pageStep))
          return true
        } else if (key === Qt.Key_PageUp) {
          flick.contentY = Math.max(0, Math.min(maxScroll, flick.contentY - pageStep))
          return true
        } else if (key === Qt.Key_Home && !(modifiers & (Qt.ControlModifier | Qt.AltModifier))) {
          flick.contentY = 0
          if (root.focusSection === "sidebar") {
            root.cycleCategory(-100)
          } else if (categoryLoader.item && "focusedRow" in categoryLoader.item) {
            categoryLoader.item.focusedRow = 0
          }
          return true
        } else if (key === Qt.Key_End && !(modifiers & (Qt.ControlModifier | Qt.AltModifier))) {
          flick.contentY = maxScroll
          if (root.focusSection === "sidebar") {
            root.cycleCategory(100)
          } else if (categoryLoader.item && "focusedRow" in categoryLoader.item) {
            categoryLoader.item.focusedRow = 999
          }
          return true
        }
        return false
      }

      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
          root.toggleFocusSection()
          event.accepted = true
          return
        }
        if (event.key === Qt.Key_Escape) {
          root.dismiss()
          event.accepted = true
          return
        }
        if (keyCatcher.inputBlocked) return
        if (event.key === Qt.Key_Up) { keyCatcher.doMove(0, -1); event.accepted = true; return }
        if (event.key === Qt.Key_Down) { keyCatcher.doMove(0, 1); event.accepted = true; return }
        if (event.key === Qt.Key_Left) { keyCatcher.doMove(-1, 0); event.accepted = true; return }
        if (event.key === Qt.Key_Right) { keyCatcher.doMove(1, 0); event.accepted = true; return }
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
          keyCatcher.doActivate()
          event.accepted = true
          return
        }
        if (event.key === Qt.Key_PageDown || event.key === Qt.Key_PageUp || event.key === Qt.Key_Home || event.key === Qt.Key_End) {
          if (keyCatcher.doScroll(event.key, event.modifiers)) event.accepted = true
          return
        }
        if (event.text.length === 1) {
          var k = event.text
          if (k === "j") { keyCatcher.doMove(0, 1); event.accepted = true; return }
          if (k === "k") { keyCatcher.doMove(0, -1); event.accepted = true; return }
          if (k === "h" && root.focusSection === "sidebar") { event.accepted = true; return }
          if (k === "l" && root.focusSection === "sidebar") { root.focusSection = "content"; event.accepted = true; return }
          if (keyCatcher.doTextKey(k)) event.accepted = true
        }
      }

      ColumnLayout {
        anchors.fill: parent
        anchors.margins: 8
        spacing: 8

        RowLayout {
          Layout.fillWidth: true
          spacing: 12

          Text {
            text: "󰘵"
            font.family: CPTheme.fontFamily
            font.pixelSize: 23
            color: CPTheme.accent
          }

          Text {
            text: "Control Panel"
            font.family: CPTheme.fontFamily
            font.pixelSize: 23
            font.bold: true
            color: CPTheme.foreground
          }

          Item { Layout.fillWidth: true }

          Rectangle {
            Layout.preferredHeight: 35
            Layout.preferredWidth: 35
            implicitWidth: 35
            implicitHeight: 35
            radius: 18
            color: closeBtnMouse.containsMouse ? Qt.rgba(CPTheme.urgent.r, CPTheme.urgent.g, CPTheme.urgent.b, 0.25) : Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.03)
            border.color: closeBtnMouse.containsMouse ? CPTheme.urgent : Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.10)
            border.width: 1

            MouseArea {
              id: closeBtnMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.dismiss()
            }

            Text {
              anchors.centerIn: parent
              text: "✕"
              font.family: CPTheme.fontFamily
              font.pixelSize: 17
              color: closeBtnMouse.containsMouse ? CPTheme.urgent : CPTheme.muted
            }
          }
        }

        RowLayout {
          id: mainRow
          Layout.fillWidth: true
          Layout.preferredWidth: 0
          Layout.fillHeight: true
          spacing: 8

          Item {
            Layout.preferredWidth: root.isCompactScreen ? 170 : 216
            Layout.minimumWidth: 150
            Layout.fillHeight: true

            Rectangle {
              id: navIndicator
              anchors {
                left: parent.left
                top: parent.top
                topMargin: root.currentIndex * 56
              }
              width: parent.width
              height: 56
              radius: 28
              color: root.focusSection === "sidebar" ? ThemeModule.Theme.primary_container : ThemeModule.Theme.secondary_container

              Behavior on anchors.topMargin {
                NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
              }
            }

            ColumnLayout {
              anchors.fill: parent
              spacing: 0

              Repeater {
                model: root.categories

                delegate: Rectangle {
                  id: sidebarItem
                  Layout.fillWidth: true
                  Layout.preferredHeight: 56
                  radius: 28

                  readonly property bool isActive: (root.currentCategory === modelData.id)
                  readonly property bool isFocused: isActive && (root.focusSection === "sidebar")
                  readonly property bool isHovered: mouseArea.containsMouse

                  color: (isHovered && !isActive) ? Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.08) : "transparent"
                  border.width: 0

                  MouseArea {
                    id: mouseArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                      root.currentCategory = modelData.id
                      root.focusSection = "sidebar"
                    }
                  }

                  RowLayout {
                    anchors.fill: parent
                    spacing: 6

                    Item {
                      Layout.preferredWidth: 56
                      Layout.fillHeight: true

                      Text {
                        anchors.centerIn: parent
                        text: modelData.icon
                        font.family: CPTheme.fontFamily
                        font.pixelSize: 24
                        color: sidebarItem.isActive ? CPTheme.accent : (sidebarItem.isHovered ? CPTheme.foreground : CPTheme.soft)
                      }
                    }

                    Text {
                      Layout.fillWidth: true
                      Layout.minimumWidth: 0
                      elide: Text.ElideRight
                      text: modelData.label
                      font.family: CPTheme.fontFamily
                      font.pixelSize: 14
                      font.bold: sidebarItem.isActive
                      color: sidebarItem.isActive ? (sidebarItem.isFocused ? CPTheme.accent : CPTheme.foreground) : (sidebarItem.isHovered ? CPTheme.foreground : CPTheme.soft)
                    }

                    Rectangle {
                      width: 18
                      height: 18
                      radius: 3
                      color: sidebarItem.isActive ? Qt.rgba(CPTheme.accent.r, CPTheme.accent.g, CPTheme.accent.b, 0.20) : Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.08)

                      Text {
                        anchors.centerIn: parent
                        text: modelData.key
                        font.family: CPTheme.fontFamily
                        font.pixelSize: 13
                        font.bold: sidebarItem.isActive
                        color: sidebarItem.isActive ? CPTheme.accent : CPTheme.soft
                      }
                    }
                  }
                }
              }

              Item { Layout.fillHeight: true }
            }
          }

          Rectangle {
            id: rightPanelView
            Layout.fillWidth: true
            Layout.preferredWidth: 0
            Layout.minimumWidth: root.isCompactScreen ? 240 : 320
            Layout.fillHeight: true
            clip: true
            color: ThemeModule.Theme.surface_container_low
            radius: ThemeModule.Layout.cornerRadius - 8

            DragHandler {
              id: touchSwipeHandler
              target: null
              xAxis.enabled: true
              yAxis.enabled: false
              dragThreshold: 50
              onActiveChanged: {
                if (!active) {
                  if (translation.x < -dragThreshold) {
                    root.cycleCategory(1)
                  } else if (translation.x > dragThreshold) {
                    root.cycleCategory(-1)
                  }
                }
              }
            }

            MouseArea {
              anchors.fill: parent
              onPressed: root.focusSection = "content"
            }

            ColumnLayout {
              anchors.fill: parent
              anchors.margins: 16
              spacing: 12

              RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                  Layout.fillWidth: true
                  text: root.categoryMap[root.currentCategory] ? root.categoryMap[root.currentCategory].label : "Settings"
                  font.family: CPTheme.fontFamily
                  font.pixelSize: 20
                  font.bold: true
                  color: CPTheme.foreground
                }
              }

              Loader {
                id: categoryLoader
                Layout.fillWidth: true
                Layout.preferredWidth: 0
                Layout.fillHeight: true

                source: root.categoryMap[root.currentCategory] ? root.categoryMap[root.currentCategory].view : "SoundView.qml"

                onLoaded: {
                  if (item) {
                    item.width = Qt.binding(function() { return categoryLoader.width })
                    item.height = Qt.binding(function() { return categoryLoader.height })
                  }
                  if (item && "activeFocusSection" in item) {
                    item.activeFocusSection = Qt.binding(function() { return root.focusSection === "content" })
                  }
                  if (item && "panelRoot" in item) {
                    item.panelRoot = root
                  }
                  if (item && typeof item.refresh === "function") {
                    item.refresh()
                  }
                }

                Rectangle {
                  anchors.fill: parent
                  visible: categoryLoader.status !== Loader.Ready
                  color: Qt.rgba(CPTheme.foreground.r, CPTheme.foreground.g, CPTheme.foreground.b, 0.04)
                  radius: 8

                  Text {
                    anchors.centerIn: parent
                    text: "Loading " + root.currentCategory + "..."
                    color: CPTheme.muted
                    font.family: CPTheme.fontFamily
                    font.pixelSize: 16
                  }
                }
              }
            }
          }
        }
      }
    }
  }
}
}
