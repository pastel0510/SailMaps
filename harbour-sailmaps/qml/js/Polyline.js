.pragma library

/*
 * Encoded polyline codec (the "Google" algorithm), which both routers
 * SailMaps talks to use for route geometry:
 *   - Valhalla: precision 6 (1e6), the `shape` field of each leg
 *   - OSRM:     precision 5 by default (`geometries=polyline`),
 *               precision 6 with `geometries=polyline6`
 * Getting the precision wrong does not fail loudly: it puts the route ten
 * times too close to (0, 0). tst_geo.qml pins both.
 */

function decode(str, precision) {
    var factor = Math.pow(10, precision === undefined ? 5 : precision)
    var points = []
    var index = 0, lat = 0, lon = 0
    var len = str ? str.length : 0
    while (index < len) {
        var shift = 0, result = 0, b
        do {
            b = str.charCodeAt(index++) - 63
            result |= (b & 0x1f) << shift
            shift += 5
        } while (b >= 0x20 && index < len)
        lat += (result & 1) ? ~(result >> 1) : (result >> 1)
        shift = 0; result = 0
        do {
            b = str.charCodeAt(index++) - 63
            result |= (b & 0x1f) << shift
            shift += 5
        } while (b >= 0x20 && index < len)
        lon += (result & 1) ? ~(result >> 1) : (result >> 1)
        points.push({ lat: lat / factor, lon: lon / factor })
    }
    return points
}

function _encodeValue(v) {
    v = v < 0 ? ~(v << 1) : (v << 1)
    var out = ""
    while (v >= 0x20) {
        out += String.fromCharCode((0x20 | (v & 0x1f)) + 63)
        v >>= 5
    }
    return out + String.fromCharCode(v + 63)
}

/*
 * Encode [{lat, lon}]. Precision 6 values fit a 32-bit int (±180e6 < 2^31),
 * which is what JS bit operators work on, so both precisions are safe.
 */
function encode(points, precision) {
    var factor = Math.pow(10, precision === undefined ? 5 : precision)
    var out = "", pLat = 0, pLon = 0
    for (var i = 0; i < points.length; i++) {
        var lat = Math.round(points[i].lat * factor)
        var lon = Math.round(points[i].lon * factor)
        out += _encodeValue(lat - pLat) + _encodeValue(lon - pLon)
        pLat = lat; pLon = lon
    }
    return out
}
