/*
 * VectorLayer — MapLibre vector rendering under MapView (Chum build only).
 *
 * MapView stays in charge: its gestures, view state (centre, zoom, bearing),
 * coordinate maths and QML overlays are the same for raster and vector
 * maps. This item only paints the base map, slaved to MapView's state, with
 * rinigus' mapbox-gl-qml plugin (package mapboxgl-qml in SailfishOS:Chum;
 * docs/04-vector-maps.md). Its own gestures are not used.
 *
 * Not packaged in the Harbour build: `MapboxMap` is not on Harbour's QML
 * allowlist (the spec removes qml/chum/, tools/check-harbour-imports.py
 * skips it). MapView loads this file only when main() found the plugin.
 *
 * Matching the scales. MapView's zoom is for a 256 px world scaled by its
 * pixelRatio; MapLibre's zoomLevel is for 512 px tiles in its own logical
 * pixels, whose size relative to Qt pixels the plugin says not to assume.
 * So zoomLevel = view.zoom + zoomOffset, and zoomOffset is calibrated from
 * the plugin's metersPerPixel (meters per Qt pixel, reported after each
 * render) against MapView's. The scale is linear in 2^zoom, so one
 * correction converges.
 */
import QtQuick 2.6
import QtPositioning 5.4
import MapboxMap 1.0

MapboxMap {
    id: mbgl

    // Set by MapView's Loader.
    property Item view: null

    // Initial guess: 512 px tiles, map pixels the size of Qt pixels / ratio.
    property real zoomOffset: -1
    readonly property bool calibrated: _calibrations > 0
    property int _calibrations: 0

    // The coordinate under the middle of this item. MapView may put its own
    // centre lower on screen (navigation), so convert rather than copy.
    readonly property var _mid: view ? view.pointToCoordinate(width / 2, height / 2) : null

    center: _mid ? QtPositioning.coordinate(_mid.lat, _mid.lon) : QtPositioning.coordinate(0, 0)
    zoomLevel: view ? view.zoom + zoomOffset : 0
    // Both mean "the direction that points up": the map turns counter-clockwise.
    bearing: view ? view.bearing : 0
    pitch: 0
    minimumZoomLevel: 0
    maximumZoomLevel: 20

    styleUrl: view && view.source ? view.source.style : ""
    pixelRatio: view ? Math.max(1, view.pixelRatio) : 1

    cacheDatabaseDefaultPath: true
    cacheDatabaseStoreSettings: false
    cacheDatabaseMaximalSize: 100 * 1024 * 1024

    metersPerPixelTolerance: 0.0001

    onMetersPerPixelChanged: _calibrate()
    function _calibrate() {
        if (!view || !(metersPerPixel > 0)) return
        // MapView's metersPerPixel is at its own centre's latitude; ours is
        // at this item's middle. Compare at the same latitude.
        var cosMid = Math.cos(center.latitude * Math.PI / 180)
        var cosView = Math.cos(view.centerLat * Math.PI / 180)
        if (!(cosMid > 0) || !(cosView > 0)) return
        var want = view.metersPerPixel / cosView * cosMid
        var err = Math.log(metersPerPixel / want) / Math.LN2
        if (Math.abs(err) > 0.002) {
            zoomOffset += err
            _calibrations++
        } else if (_calibrations === 0) {
            _calibrations = 1
        }
    }
}
