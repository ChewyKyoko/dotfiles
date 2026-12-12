pragma Singleton
import QtQuick
import Quickshell
import qs.theme

QtObject {
    property color background: Theme.surface
    property color foreground: Theme.on_surface
    property color accent: Theme.primary
    property color muted: Theme.outline
    property color soft: Theme.on_surface_variant
    property color urgent: Theme.critical
    property string fontFamily: "Mononoki Nerd Font"
}
