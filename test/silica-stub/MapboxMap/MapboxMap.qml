/*
 * Test stand-in for rinigus' MapboxMap (mapbox-gl-qml 3.x), only the API
 * VectorLayer uses. Like the real item it reports metersPerPixel (meters per
 * Qt pixel at the centre) asynchronously, after a "render", and its map
 * pixels are NOT Qt pixels: _mapToQt is deliberately odd so a calibration
 * that assumed a ratio would fail the test.
 */
import QtQuick 2.6

Item {
    property var center
    property real zoomLevel: 0
    property real bearing: 0
    property real pitch: 0
    property real minimumZoomLevel: 0
    property real maximumZoomLevel: 20
    property string styleUrl: ""
    property real pixelRatio: 1
    property bool cacheDatabaseDefaultPath: false
    property bool cacheDatabaseStoreSettings: true
    property int cacheDatabaseMaximalSize: 0
    property real metersPerPixelTolerance: 0
    readonly property real metersPerPixel: _mpp
    readonly property real mapToQtPixelRatio: _mapToQt

    property real _mapToQt: 1.37
    property real _mpp: -1
    property int _renders: 0

    function _render() {
        if (!center) return
        _renders++
        // 512 px MapLibre tiles, in map pixels, converted to Qt pixels.
        var mapMpp = 40075016.686 * Math.cos(center.latitude * Math.PI / 180) / (512 * Math.pow(2, zoomLevel))
        var mpp = mapMpp / _mapToQt
        if (_mpp < 0 || Math.abs(mpp - _mpp) / _mpp > metersPerPixelTolerance) _mpp = mpp
    }
    Timer { id: frame; interval: 16; onTriggered: parent._render() }
    onCenterChanged: frame.restart()
    onZoomLevelChanged: frame.restart()
    Component.onCompleted: frame.restart()
}
