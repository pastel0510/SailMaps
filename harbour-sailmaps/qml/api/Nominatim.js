.pragma library
.import "Http.js" as Http

/*
 * Nominatim geocoder (https://nominatim.org). The public instance at
 * nominatim.openstreetmap.org allows at most 1 request per second and
 * forbids autocomplete, so the search page only sends to this module on an
 * explicit Enter, never per keystroke (see `autocomplete` in Providers.js).
 *
 *   GET /search?q=…&format=jsonv2&addressdetails=1&limit=…&viewbox=…
 *   GET /reverse?lat=…&lon=…&format=jsonv2&addressdetails=1
 * `boundingbox` is [south, north, west, east] as strings.
 */

var ID = "nominatim"

var OSM_TYPES = { node: "N", way: "W", relation: "R" }

function normalise(r) {
    var a = r.address || {}
    var city = a.city || a.town || a.village || a.municipality || a.hamlet
    var streetLine = [a.road, a.house_number].filter(function (x) { return !!x }).join(" ")
    var name = r.name || streetLine || city || a.state || a.country ||
               String(r.display_name || "").split(",")[0]
    var parts = []
    if (r.name && streetLine) parts.push(streetLine)
    if (city && city !== name) parts.push(city)
    if (a.country && a.country !== name) parts.push(a.country)
    var bb = r.boundingbox
    return {
        id: r.osm_type && r.osm_id ? "osm:" + (OSM_TYPES[r.osm_type] || r.osm_type) + r.osm_id : "nominatim:" + r.place_id,
        name: name,
        label: parts.length ? parts.join(", ") : String(r.display_name || ""),
        lat: parseFloat(r.lat), lon: parseFloat(r.lon),
        bounds: bb && bb.length === 4 ? { south: parseFloat(bb[0]), north: parseFloat(bb[1]),
                                          west: parseFloat(bb[2]), east: parseFloat(bb[3]) } : null,
        category: r.category && r.type ? r.category + "/" + r.type : "",
        address: { street: a.road, housenumber: a.house_number, postcode: a.postcode, city: city,
                   state: a.state, country: a.country,
                   countrycode: a.country_code ? String(a.country_code).toUpperCase() : undefined },
        source: ID
    }
}

function search(cfg, query, opts, onOk, onErr) {
    opts = opts || {}
    var params = { q: query, format: "jsonv2", addressdetails: 1, limit: opts.limit || 15,
                   "accept-language": opts.lang }
    if (opts.near) {
        // A ~50 km box around the map centre biases results without
        // excluding the rest of the world (bounded=0 is the default).
        var d = 0.5
        params.viewbox = [opts.near.lon - d, opts.near.lat + d, opts.near.lon + d, opts.near.lat - d]
                         .map(function (v) { return v.toFixed(4) }).join(",")
    }
    return Http.request({ base: cfg.baseUrl, path: "/search", params: params }, function (data) {
        onOk((data instanceof Array ? data : []).map(normalise))
    }, onErr)
}

function reverse(cfg, lat, lon, opts, onOk, onErr) {
    opts = opts || {}
    return Http.request({ base: cfg.baseUrl, path: "/reverse",
                          params: { lat: lat.toFixed(6), lon: lon.toFixed(6), format: "jsonv2",
                                    addressdetails: 1, "accept-language": opts.lang } },
                        function (data) {
        onOk(data && !data.error && data.lat !== undefined ? normalise(data) : null)
    }, onErr)
}
