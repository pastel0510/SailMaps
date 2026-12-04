.pragma library
.import "Http.js" as Http

/*
 * Photon geocoder (komoot, Apache-2.0; https://photon.komoot.io), built from
 * OSM data via Nominatim. Search-as-you-type is what Photon is designed for,
 * unlike Nominatim, whose usage policy forbids autocomplete.
 *
 *   GET /api?q=…&lat=…&lon=…&limit=…&lang=…
 *   GET /reverse?lat=…&lon=…&lang=…
 * Both answer a GeoJSON FeatureCollection. `extent` is
 * [minLon, maxLat, maxLon, minLat] — note the odd order.
 *
 * Photon's own languages are default/en/de/fr; any other `lang` is answered
 * with HTTP 400, so it is filtered here rather than surfaced as an error.
 */

var ID = "photon"
var LANGS = ["en", "de", "fr"]

function _lang(lang) {
    var l = String(lang || "").substring(0, 2).toLowerCase()
    return LANGS.indexOf(l) !== -1 ? l : undefined
}

var OSM_TYPES = { N: "N", W: "W", R: "R", node: "N", way: "W", relation: "R" }

function normalise(f) {
    var p = f.properties || {}
    var c = (f.geometry && f.geometry.coordinates) || [0, 0]
    var streetLine = [p.street, p.housenumber].filter(function (x) { return !!x }).join(" ")
    var name = p.name || streetLine || p.city || p.county || p.state || p.country || ""
    var parts = []
    if (p.name && streetLine) parts.push(streetLine)
    var locality = p.city || p.district || p.county
    if (locality && locality !== name) parts.push(locality)
    if (p.state && p.state !== name && p.state !== locality && !locality) parts.push(p.state)
    if (p.country && p.country !== name) parts.push(p.country)
    var e = p.extent
    return {
        id: p.osm_type && p.osm_id ? "osm:" + (OSM_TYPES[p.osm_type] || p.osm_type) + p.osm_id : "photon:" + c[1] + "," + c[0],
        name: name,
        label: parts.join(", "),
        lat: c[1], lon: c[0],
        bounds: e && e.length === 4 ? { west: e[0], north: e[1], east: e[2], south: e[3] } : null,
        category: p.osm_key && p.osm_value ? p.osm_key + "/" + p.osm_value : "",
        address: { street: p.street, housenumber: p.housenumber, postcode: p.postcode,
                   city: p.city, state: p.state, country: p.country,
                   countrycode: p.countrycode ? String(p.countrycode).toUpperCase() : undefined },
        source: ID
    }
}

function search(cfg, query, opts, onOk, onErr) {
    opts = opts || {}
    var params = { q: query, limit: opts.limit || 15, lang: _lang(opts.lang) }
    if (opts.near) { params.lat = opts.near.lat.toFixed(5); params.lon = opts.near.lon.toFixed(5) }
    return Http.request({ base: cfg.baseUrl, path: "/api", params: params }, function (data) {
        var fs = (data && data.features) || []
        onOk(fs.map(normalise))
    }, onErr)
}

function reverse(cfg, lat, lon, opts, onOk, onErr) {
    opts = opts || {}
    return Http.request({ base: cfg.baseUrl, path: "/reverse",
                          params: { lat: lat.toFixed(6), lon: lon.toFixed(6), lang: _lang(opts.lang) } },
                        function (data) {
        var fs = (data && data.features) || []
        onOk(fs.length ? normalise(fs[0]) : null)
    }, onErr)
}
