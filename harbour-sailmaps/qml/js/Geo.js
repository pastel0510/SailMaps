.pragma library

/*
 * Geo — the maths every other part of SailMaps stands on.
 *
 * Pure functions, no QML types, so tests run them directly in a QML JS engine
 * (test/qml/tst_geo.qml). ES5 only: the phone's Qt 5.6 engine has no
 * let/const/arrow functions to rely on.
 *
 * Coordinates are {lat, lon} in degrees (WGS84). "World pixels" are Web
 * Mercator (EPSG:3857) pixel coordinates at a zoom level for a given tile
 * size: at zoom z the world is tileSize * 2^z pixels square, origin top-left.
 * That is the projection every OSM raster and vector tile set uses.
 */

var EARTH_RADIUS = 6371008.8          // mean radius, metres (IUGG)
var MAX_LAT = 85.0511287798066        // Web Mercator's latitude limit
var DEG = Math.PI / 180

function clamp(v, lo, hi) { return v < lo ? lo : (v > hi ? hi : v) }

/* Wrap a longitude into [-180, 180). */
function wrapLon(lon) {
    var l = ((lon + 180) % 360 + 360) % 360 - 180
    return l
}

/* --- Web Mercator --------------------------------------------------------- */

function worldSize(zoom, tileSize) { return (tileSize || 256) * Math.pow(2, zoom) }

/* {lat, lon} -> {x, y} world pixels at `zoom` (fractional zoom allowed). */
function project(lat, lon, zoom, tileSize) {
    var size = worldSize(zoom, tileSize)
    var la = clamp(lat, -MAX_LAT, MAX_LAT) * DEG
    var x = (lon + 180) / 360 * size
    var y = (1 - Math.log(Math.tan(la) + 1 / Math.cos(la)) / Math.PI) / 2 * size
    return { x: x, y: y }
}

/* World pixels -> {lat, lon}. x wraps around the antimeridian. */
function unproject(x, y, zoom, tileSize) {
    var size = worldSize(zoom, tileSize)
    var lon = x / size * 360 - 180
    var n = Math.PI - 2 * Math.PI * y / size
    var lat = Math.atan(0.5 * (Math.exp(n) - Math.exp(-n))) / DEG
    return { lat: clamp(lat, -MAX_LAT, MAX_LAT), lon: wrapLon(lon) }
}

/* Slippy-map tile containing a coordinate. */
function tileFor(lat, lon, z) {
    var p = project(lat, lon, z, 1)
    var n = Math.pow(2, z)
    return { x: clamp(Math.floor(p.x), 0, n - 1), y: clamp(Math.floor(p.y), 0, n - 1), z: z }
}

/* Ground resolution, metres per (CSS) pixel, at a latitude and zoom. */
function metersPerPixel(lat, zoom, tileSize) {
    return Math.cos(clamp(lat, -MAX_LAT, MAX_LAT) * DEG) * 2 * Math.PI * 6378137
           / worldSize(zoom, tileSize)
}

/*
 * The zoom level at which `bounds` ({south, west, north, east}) fits a
 * viewport of width x height pixels with `padding` pixels on each side.
 */
function zoomToFit(bounds, width, height, padding, tileSize, minZoom, maxZoom) {
    padding = padding || 0
    var w = Math.max(1, width - 2 * padding), h = Math.max(1, height - 2 * padding)
    var a = project(bounds.north, bounds.west, 0, tileSize)
    var b = project(bounds.south, bounds.east, 0, tileSize)
    var dx = Math.abs(b.x - a.x), dy = Math.abs(b.y - a.y)
    var zx = dx > 0 ? Math.log(w / dx) / Math.LN2 : 99
    var zy = dy > 0 ? Math.log(h / dy) / Math.LN2 : 99
    return clamp(Math.min(zx, zy), minZoom === undefined ? 0 : minZoom,
                 maxZoom === undefined ? 19 : maxZoom)
}

function boundsOf(points) {
    if (!points || !points.length) return null
    var b = { south: 90, west: 180, north: -90, east: -180 }
    for (var i = 0; i < points.length; i++) {
        var p = points[i]
        if (p.lat < b.south) b.south = p.lat
        if (p.lat > b.north) b.north = p.lat
        if (p.lon < b.west) b.west = p.lon
        if (p.lon > b.east) b.east = p.lon
    }
    return b
}

/* --- Distances and bearings on the sphere --------------------------------- */

function distance(a, b) {
    var dLat = (b.lat - a.lat) * DEG, dLon = (b.lon - a.lon) * DEG
    var s = Math.sin(dLat / 2), t = Math.sin(dLon / 2)
    var h = s * s + Math.cos(a.lat * DEG) * Math.cos(b.lat * DEG) * t * t
    return 2 * EARTH_RADIUS * Math.asin(Math.min(1, Math.sqrt(h)))
}

/* Initial bearing a -> b, degrees clockwise from north, [0, 360). */
function bearing(a, b) {
    var f1 = a.lat * DEG, f2 = b.lat * DEG, dl = (b.lon - a.lon) * DEG
    var y = Math.sin(dl) * Math.cos(f2)
    var x = Math.cos(f1) * Math.sin(f2) - Math.sin(f1) * Math.cos(f2) * Math.cos(dl)
    return (Math.atan2(y, x) / DEG + 360) % 360
}

/* Smallest signed difference b - a between two bearings, in (-180, 180]. */
function angleDiff(a, b) {
    var d = ((b - a) % 360 + 540) % 360 - 180
    return d === -180 ? 180 : d
}

/* Point `dist` metres from `p` along `brg` degrees. */
function destination(p, brg, dist) {
    var d = dist / EARTH_RADIUS, t = brg * DEG
    var f1 = p.lat * DEG, l1 = p.lon * DEG
    var f2 = Math.asin(Math.sin(f1) * Math.cos(d) + Math.cos(f1) * Math.sin(d) * Math.cos(t))
    var l2 = l1 + Math.atan2(Math.sin(t) * Math.sin(d) * Math.cos(f1),
                             Math.cos(d) - Math.sin(f1) * Math.sin(f2))
    return { lat: f2 / DEG, lon: wrapLon(l2 / DEG) }
}

function interpolate(a, b, t) {
    return { lat: a.lat + (b.lat - a.lat) * t, lon: a.lon + (b.lon - a.lon) * t }
}

/*
 * Project p onto segment a-b. Uses a local equirectangular frame centred on p,
 * which is accurate to well under a metre for the segment lengths a route is
 * made of, and much cheaper than great-circle cross-track maths.
 * Returns {t (0..1 along the segment), point, distance (metres)}.
 */
function projectOnSegment(p, a, b) {
    var k = Math.cos(p.lat * DEG)
    var ax = (a.lon - p.lon) * k, ay = a.lat - p.lat
    var bx = (b.lon - p.lon) * k, by = b.lat - p.lat
    var dx = bx - ax, dy = by - ay
    var len2 = dx * dx + dy * dy
    var t = len2 > 0 ? clamp(-(ax * dx + ay * dy) / len2, 0, 1) : 0
    var q = interpolate(a, b, t)
    return { t: t, point: q, distance: distance(p, q) }
}

/* Cumulative distance (metres) at each vertex of a polyline. */
function cumulative(points) {
    var out = [0]
    for (var i = 1; i < points.length; i++)
        out.push(out[i - 1] + distance(points[i - 1], points[i]))
    return out
}

/*
 * Nearest point on a polyline to p.
 *   points: [{lat, lon}], cum: cumulative(points) (optional, computed if absent)
 *   from, to: vertex index window to search (defaults: whole line). Navigation
 *   passes a window around the last match so a route that doubles back on
 *   itself does not snap to the wrong carriageway.
 * Returns {index (segment start), t, point, distance, along (metres from start)}.
 */
function nearestOnLine(p, points, cum, from, to) {
    if (!points || points.length === 0) return null
    if (points.length === 1)
        return { index: 0, t: 0, point: points[0], distance: distance(p, points[0]), along: 0 }
    cum = cum || cumulative(points)
    var lo = Math.max(0, from || 0)
    var hi = Math.min(points.length - 2, to === undefined ? points.length - 2 : to)
    var best = null
    for (var i = lo; i <= hi; i++) {
        var r = projectOnSegment(p, points[i], points[i + 1])
        if (!best || r.distance < best.distance) {
            best = { index: i, t: r.t, point: r.point, distance: r.distance,
                     along: cum[i] + (cum[i + 1] - cum[i]) * r.t }
        }
    }
    return best
}

/* Point at `along` metres from the start of a polyline. */
function pointAlong(points, cum, along) {
    cum = cum || cumulative(points)
    if (along <= 0) return points[0]
    var last = points.length - 1
    if (along >= cum[last]) return points[last]
    var lo = 0, hi = last
    while (hi - lo > 1) {
        var mid = (lo + hi) >> 1
        if (cum[mid] <= along) lo = mid; else hi = mid
    }
    var seg = cum[hi] - cum[lo]
    return interpolate(points[lo], points[hi], seg > 0 ? (along - cum[lo]) / seg : 0)
}

/*
 * Douglas-Peucker simplification with a tolerance in metres. Used to thin a
 * route or recorded track before drawing it at low zoom.
 */
function simplify(points, tolerance) {
    if (!points || points.length <= 2) return points ? points.slice() : []
    var keep = []
    for (var i = 0; i < points.length; i++) keep.push(false)
    keep[0] = keep[points.length - 1] = true
    var stack = [[0, points.length - 1]]
    while (stack.length) {
        var r = stack.pop(), a = r[0], b = r[1], maxD = -1, idx = -1
        for (var j = a + 1; j < b; j++) {
            var d = projectOnSegment(points[j], points[a], points[b]).distance
            if (d > maxD) { maxD = d; idx = j }
        }
        if (maxD > tolerance) {
            keep[idx] = true
            stack.push([a, idx]); stack.push([idx, b])
        }
    }
    var out = []
    for (var k = 0; k < points.length; k++) if (keep[k]) out.push(points[k])
    return out
}

/* --- Parsing --------------------------------------------------------------- */

/*
 * Parse a geo: URI (RFC 5870) as other apps hand it over, plus the common
 * Android extensions: geo:0,0?q=lat,lon(label) and geo:0,0?q=search+text.
 * Returns {lat, lon, zoom, label, query} with absent fields undefined, or null.
 */
function parseGeoUri(uri) {
    var m = /^geo:([^?;]*)([^?]*)(?:\?(.*))?$/i.exec(String(uri || "").trim())
    if (!m) return null
    var res = {}
    var c = m[1].split(",")
    if (c.length >= 2) {
        var lat = parseFloat(c[0]), lon = parseFloat(c[1])
        if (!isNaN(lat) && !isNaN(lon) && !(lat === 0 && lon === 0 && m[3])) {
            res.lat = lat; res.lon = lon
        }
    }
    if (m[3]) {
        var params = m[3].split("&")
        for (var i = 0; i < params.length; i++) {
            var kv = params[i].split("=")
            var key = decodeURIComponent(kv[0]).toLowerCase()
            var val = decodeURIComponent((kv.slice(1).join("=") || "").replace(/\+/g, " "))
            if (key === "z") res.zoom = clamp(parseFloat(val), 0, 21)
            else if (key === "q") {
                var q = /^\s*(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)\s*(?:\((.*)\))?\s*$/.exec(val)
                if (q) {
                    res.lat = parseFloat(q[1]); res.lon = parseFloat(q[2])
                    if (q[3]) res.label = q[3]
                } else if (val) res.query = val
            }
        }
    }
    if (res.lat === undefined && res.query === undefined) return null
    if (res.lat !== undefined && (Math.abs(res.lat) > 90 || Math.abs(res.lon) > 180)) return null
    return res
}

/*
 * Recognise a typed coordinate pair: "60.17, 24.94", "60.17 24.94",
 * "60°10'12\"N 24°56'24\"E", "N 60.17 E 24.94". Returns {lat, lon} or null.
 */
function parseCoordinates(text) {
    var s = String(text || "").trim().toUpperCase().replace(/[′’]/g, "'").replace(/[″”]/g, "\"")
    var dec = /^([NS])?\s*(-?\d+(?:[.,]\d+)?)\s*([NS])?\s*[,; ]\s*([EW])?\s*(-?\d+(?:[.,]\d+)?)\s*([EW])?$/.exec(s)
    if (dec) {
        var la = parseFloat(dec[2].replace(",", ".")), lo = parseFloat(dec[5].replace(",", "."))
        if ((dec[1] || dec[3]) === "S") la = -Math.abs(la)
        if ((dec[4] || dec[6]) === "W") lo = -Math.abs(lo)
        if (Math.abs(la) <= 90 && Math.abs(lo) <= 180) return { lat: la, lon: lo }
        return null
    }
    var part = "(\\d+(?:\\.\\d+)?)\\s*°\\s*(?:(\\d+(?:\\.\\d+)?)\\s*'\\s*)?(?:(\\d+(?:\\.\\d+)?)\\s*\"\\s*)?([NSEW])"
    var dms = new RegExp("^" + part + "\\s*,?\\s*" + part + "$").exec(s)
    if (dms) {
        function val(d, m, sec, h) {
            var v = parseFloat(d) + (m ? parseFloat(m) / 60 : 0) + (sec ? parseFloat(sec) / 3600 : 0)
            return (h === "S" || h === "W") ? -v : v
        }
        var v1 = val(dms[1], dms[2], dms[3], dms[4]), v2 = val(dms[5], dms[6], dms[7], dms[8])
        var latFirst = dms[4] === "N" || dms[4] === "S"
        var r = latFirst ? { lat: v1, lon: v2 } : { lat: v2, lon: v1 }
        if (Math.abs(r.lat) <= 90 && Math.abs(r.lon) <= 180) return r
    }
    return null
}

/* --- Formatting ------------------------------------------------------------ */

/*
 * Distances as a navigation app says them: rounded harder the further away,
 * because "1.237 km" is noise while driving.
 *   units: "metric" | "imperial"
 */
function formatDistance(m, units) {
    if (m === undefined || m === null || isNaN(m)) return ""
    if (units === "imperial") {
        var ft = m * 3.28084
        if (ft < 1000) return (ft < 100 ? Math.round(ft / 10) * 10 : Math.round(ft / 50) * 50) + " ft"
        var mi = m / 1609.344
        return (mi < 10 ? mi.toFixed(1) : Math.round(mi)) + " mi"
    }
    if (m < 1000) {
        var r = m < 100 ? Math.round(m / 10) * 10 : Math.round(m / 50) * 50
        if (r >= 1000) return "1 km"
        return r + " m"
    }
    var km = m / 1000
    return (km < 10 ? km.toFixed(1) : Math.round(km)) + " km"
}

/* Seconds -> "45 s", "12 min", "1 h 05 min". */
function formatDuration(s) {
    if (s === undefined || s === null || isNaN(s)) return ""
    s = Math.max(0, Math.round(s))
    if (s < 60) return s + " s"
    var min = Math.round(s / 60)
    if (min < 60) return min + " min"
    var h = Math.floor(min / 60), mm = min % 60
    return h + " h " + (mm < 10 ? "0" : "") + mm + " min"
}

function formatSpeed(ms, units) {
    if (ms === undefined || ms === null || isNaN(ms) || ms < 0) return ""
    return units === "imperial" ? Math.round(ms * 2.236936) + " mph"
                                : Math.round(ms * 3.6) + " km/h"
}

function formatCoordinates(lat, lon, digits) {
    digits = digits === undefined ? 5 : digits
    return lat.toFixed(digits) + ", " + lon.toFixed(digits)
}

/* Bearing -> 8-point compass label. */
function compassPoint(brg) {
    var names = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
    return names[Math.round(((brg % 360) + 360) % 360 / 45) % 8]
}
