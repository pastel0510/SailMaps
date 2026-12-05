.pragma library

/*
 * Raster tile sources for MapView.
 *
 * url template fields: {z} {x} {y}, {s} (subdomain, rotated per tile),
 * {r} ("@2x" on high-density screens when the source has retina tiles,
 * else ""), {scale} (1 or 2, for servers that take a scale parameter).
 *
 * `bulk: false` marks sources whose usage policy forbids downloading areas
 * in advance (the OSM Foundation's tile servers are the prime example), so
 * the offline-area downloader refuses them; they are still cached as viewed.
 */

var SOURCES = {
    osm: {
        name: "OpenStreetMap",
        url: "https://tile.openstreetmap.org/{z}/{x}/{y}.png",
        minZoom: 0, maxZoom: 19,
        attribution: "© OpenStreetMap contributors",
        bulk: false,
        retina: false
    },
    opentopomap: {
        // The closest thing to CoMaps' outdoor style: contours and hill shading.
        name: "OpenTopoMap (outdoors)",
        url: "https://{s}.tile.opentopomap.org/{z}/{x}/{y}.png",
        subdomains: ["a", "b", "c"],
        minZoom: 0, maxZoom: 17,
        attribution: "© OpenStreetMap contributors, SRTM · style © OpenTopoMap (CC-BY-SA)",
        bulk: false,
        retina: false
    },
    cyclosm: {
        name: "CyclOSM (cycling)",
        url: "https://{s}.tile-cyclosm.openstreetmap.fr/cyclosm/{z}/{x}/{y}.png",
        subdomains: ["a", "b", "c"],
        minZoom: 0, maxZoom: 20,
        attribution: "© OpenStreetMap contributors · CyclOSM",
        bulk: false,
        retina: false
    },
    osmscout: {
        // OSM Scout Server on the phone: offline tiles rendered from map
        // data the user downloaded in that app. Local, so bulk is fine.
        name: "OSM Scout Server (offline)",
        url: "http://127.0.0.1:8553/v1/tile?style=default&daylight=1&shift=0&scale={scale}&z={z}&x={x}&y={y}",
        minZoom: 0, maxZoom: 19,
        attribution: "© OpenStreetMap contributors · OSM Scout Server",
        bulk: true,
        retina: true,
        local: true
    }
}

/*
 * Vector styles (`vector: true`): drawn by MapLibre through the mapbox-gl-qml
 * plugin, only in the Chum build and only when the plugin is installed
 * (MapView.vectorSupported). `style` is a MapLibre style URL.
 */
var VECTOR = {
    openfreemap: {
        // No key, no request limits; offline downloads only in small areas
        // (OpenFreeMap terms), so no bulk.
        name: "OpenFreeMap Liberty (vector)",
        style: "https://tiles.openfreemap.org/styles/liberty",
        vector: true,
        minZoom: 0, maxZoom: 20,
        attribution: "© OpenMapTiles © OpenStreetMap contributors",
        bulk: false
    },
    "osmscout-vector": {
        name: "OSM Scout Server (offline, vector)",
        style: "http://127.0.0.1:8553/v1/mbgl/style?style=osmbright",
        vector: true,
        minZoom: 0, maxZoom: 20,
        attribution: "© OpenStreetMap contributors · OSM Scout Server",
        bulk: true,
        local: true
    }
}

var DEFAULT = "osm"

function source(id, customUrl) {
    if (id === "custom" && customUrl)
        return { name: "Custom", url: customUrl, minZoom: 0, maxZoom: 20,
                 attribution: "© OpenStreetMap contributors", bulk: false, retina: false }
    return SOURCES[id] || VECTOR[id] || SOURCES[DEFAULT]
}

/* Source ids for the settings menu; vector ones only when they can be drawn. */
function ids(withVector) {
    var r = Object.keys(SOURCES)
    return withVector ? r.concat(Object.keys(VECTOR)) : r
}

/* The concrete URL of one tile. x is wrapped into range here. */
function tileUrl(src, z, x, y, hiDpi) {
    var n = Math.pow(2, z)
    var wx = ((x % n) + n) % n
    var s = ""
    if (src.subdomains && src.subdomains.length)
        s = src.subdomains[(wx + y) % src.subdomains.length]
    var retina = !!(hiDpi && src.retina)
    return src.url.replace("{z}", z).replace("{x}", wx).replace("{y}", y)
                  .replace("{s}", s).replace("{r}", retina ? "@2x" : "")
                  .replace("{scale}", retina ? 2 : 1)
}

/*
 * The tile pyramid level to fetch for a fractional zoom. Rounding (not
 * flooring) keeps each tile between 0.71x and 1.41x its native size.
 */
function levelFor(src, zoom) {
    return Math.max(src.minZoom || 0, Math.min(src.maxZoom, Math.round(zoom)))
}

/*
 * The tiles covering a circle of `radiusPx` display pixels around the
 * centre (a circle, so it stays correct when the map is rotated).
 *   c0: centre in zoom-0 world pixels (256 px world); k: display px per
 *   zoom-0 px (= pixelRatio * 2^zoom)
 * Returns [{key, z, x, y}] with x unwrapped (may be < 0 or >= 2^z near the
 * antimeridian; tileUrl wraps it) and y clamped to the world.
 */
function visibleTiles(src, zoom, c0, k, radiusPx) {
    var z = levelFor(src, zoom)
    var n = Math.pow(2, z)
    var tileW = 256 / n * k             // display size of one tile at level z
    var cx = c0.x / 256 * n, cy = c0.y / 256 * n   // centre in tile units
    var r = radiusPx / tileW
    var x0 = Math.floor(cx - r), x1 = Math.floor(cx + r)
    var y0 = Math.max(0, Math.floor(cy - r)), y1 = Math.min(n - 1, Math.floor(cy + r))
    var out = []
    for (var y = y0; y <= y1; y++) {
        for (var x = x0; x <= x1; x++) {
            // Skip tiles wholly outside the circle (the box's corners).
            var dx = Math.max(0, Math.abs(x + 0.5 - cx) - 0.5)
            var dy = Math.max(0, Math.abs(y + 0.5 - cy) - 0.5)
            if (dx * dx + dy * dy > r * r) continue
            out.push({ key: z + "/" + x + "/" + y, z: z, x: x, y: y })
        }
    }
    // Load the centre first: it is what the user is looking at.
    out.sort(function (a, b) {
        var da = Math.pow(a.x + 0.5 - cx, 2) + Math.pow(a.y + 0.5 - cy, 2)
        var db = Math.pow(b.x + 0.5 - cx, 2) + Math.pow(b.y + 0.5 - cy, 2)
        return da - db
    })
    return out
}
