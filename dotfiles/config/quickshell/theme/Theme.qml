pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root

    // Wallpaper path (file:// prefix + path). Empty until shell.qml's FileView
    // watcher reads the state file that Mango autostart seeds from the store
    // wallpaper before Quickshell launches.
    property string wallpaper: ""

    property alias primary: colors.primary
    property alias on_primary: colors.on_primary
    property alias primary_container: colors.primary_container
    property alias on_primary_container: colors.on_primary_container

    property alias secondary: colors.secondary
    property alias secondary_container: colors.secondary_container
    property alias on_secondary_container: colors.on_secondary_container

    property alias tertiary: colors.tertiary
    property alias on_tertiary: colors.on_tertiary
    property alias tertiary_container: colors.tertiary_container
    property alias on_tertiary_container: colors.on_tertiary_container

    property alias surface: colors.surface
    property alias on_surface: colors.on_surface
    property alias inverse_surface: colors.inverse_surface
    property alias inverse_on_surface: colors.inverse_on_surface
    property alias surface_container_lowest: colors.surface_container_lowest
    property alias surface_variant: colors.surface_variant
    property alias on_surface_variant: colors.on_surface_variant

    property alias surface_container_low: colors.surface_container_low
    property alias surface_container: colors.surface_container
    property alias surface_container_high: colors.surface_container_high
    property alias surface_container_highest: colors.surface_container_highest

    property alias outline: colors.outline
    property alias outline_variant: colors.outline_variant

    property alias critical: colors.critical
    property alias on_critical: colors.on_critical

    property alias shadow: colors.shadow
    property alias scrim: colors.scrim

    JsonAdapter {
        id: colors

        property color primary: "#c5c5c5"
        property color on_primary: "#181818"
        property color primary_container: "#2c2c2c"
        property color on_primary_container: "#c5c5c5"

        property color secondary: "#a2a2a2"
        property color secondary_container: "#2c2c2c"
        property color on_secondary_container: "#c5c5c5"

        property color tertiary: "#999999"
        property color on_tertiary: "#181818"
        property color tertiary_container: "#2c2c2c"
        property color on_tertiary_container: "#c5c5c5"

        property color surface: "#181818"
        property color on_surface: "#c5c5c5"
        property color surface_variant: "#2c2c2c"
        property color on_surface_variant: "#a2a2a2"

        property color surface_container_lowest: "#131313"
        property color surface_container_low: "#222222"
        property color surface_container: "#262626"
        property color surface_container_high: "#2c2c2c"
        property color surface_container_highest: "#303030"

        property color outline: "#5f5f5f"
        property color outline_variant: "#393939"

        property color critical: "#888888"
        property color on_critical: "#181818"

        property color inverse_surface: "#c5c5c5"
        property color inverse_on_surface: "#181818"
        property color shadow: "#000000"
        property color scrim: "#000000"
    }
}
