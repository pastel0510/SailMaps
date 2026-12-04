pragma Singleton
import QtQuick 2.6

QtObject {
    // Jolla Phone (2026): 6.36" AMOLED, 1080x2400. Silica's base metrics are
    // defined for the 540 px original Jolla, so a 1080 px device runs at
    // pixelRatio 2.0. Everything below scales from the base metrics.
    readonly property real pixelRatio: 2.0

    readonly property real paddingSmall:  Math.round(4  * pixelRatio)
    readonly property real paddingMedium: Math.round(8  * pixelRatio)
    readonly property real paddingLarge:  Math.round(16 * pixelRatio)
    readonly property real horizontalPageMargin: Math.round(24 * pixelRatio)

    readonly property real itemSizeExtraSmall: Math.round(70  * pixelRatio)
    readonly property real itemSizeSmall:      Math.round(80  * pixelRatio)
    readonly property real itemSizeMedium:     Math.round(100 * pixelRatio)
    readonly property real itemSizeLarge:      Math.round(110 * pixelRatio)
    readonly property real itemSizeExtraLarge: Math.round(135 * pixelRatio)
    readonly property real itemSizeHuge:       Math.round(180 * pixelRatio)

    readonly property real fontSizeTiny:       Math.round(18 * pixelRatio)
    readonly property real fontSizeExtraSmall: Math.round(20 * pixelRatio)
    readonly property real fontSizeSmall:      Math.round(24 * pixelRatio)
    readonly property real fontSizeMedium:     Math.round(28 * pixelRatio)
    readonly property real fontSizeLarge:      Math.round(36 * pixelRatio)
    readonly property real fontSizeExtraLarge: Math.round(48 * pixelRatio)

    // Needed by the real Silica components used in the hybrid module.
    readonly property string fontFamilyHeading: "Sail Sans Pro"
    readonly property real highlightBackgroundOpacity: 0.3
    readonly property real pageStackIndicatorWidth: Math.round(24 * pixelRatio)

    readonly property real iconSizeSmall:  Math.round(24 * pixelRatio)
    readonly property real iconSizeMedium: Math.round(32 * pixelRatio)
    readonly property real iconSizeLarge:  Math.round(48 * pixelRatio)

    // A dark ambience — the default on Sailfish, and on this device's AMOLED
    // panel the black areas are genuinely unlit.
    readonly property color primaryColor: "#ffffff"
    readonly property color secondaryColor: Qt.rgba(1, 1, 1, 0.6)
    readonly property color highlightColor: "#c19fff"
    readonly property color secondaryHighlightColor: Qt.rgba(0.76, 0.62, 1, 0.6)
    readonly property color highlightBackgroundColor: "#8a5cf5"
    readonly property color highlightDimmerColor: "#3a2a5a"
    readonly property color overlayBackgroundColor: Qt.rgba(0, 0, 0, 0.8)
    readonly property color errorColor: "#ff4d4d"

    // Cover size on a 1080 px device.
    readonly property real coverSizeLarge: Math.round(266 * pixelRatio)

    function rgba(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }
}
