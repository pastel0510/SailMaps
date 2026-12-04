.pragma library
.import "Http.js" as Http

/*
 * OSM Scout Server geocoder (rinigus/osmscout-server), running on the phone
 * at 127.0.0.1:8553: offline search over map data downloaded in that app.
 * API reference: README.api.md in that repository.
 *
 *   GET /v2/search?search=…&limit=…&lat=…&lng=…&zoom=…
 *   -> {query, parsed, result: [{title, lat, lng, admin_region, type,
 *       object_id, postal_code, phone, website}]}
 *
 * Note `lng`, not `lon`. There is no reverse geocoding endpoint, so reverse()
 * answers null and the place page falls back to coordinates.
 */

var ID = "osmscout"

function normalise(r) {
    var title = String(r.title || "").trim()
    var region = String(r.admin_region || "")
    // admin_region starts with the title for addresses ("1, Tartu mnt, …");
    // drop that prefix so the label does not repeat the name.
    if (title && region.indexOf(title) === 0) region = region.substring(title.length).replace(/^[,\s]+/, "")
    return {
        id: "osmscout:" + r.object_id,
        name: title || region.split(",")[0],
        label: region,
        lat: Number(r.lat), lon: Number(r.lng),
        bounds: null,
        category: r.type ? String(r.type).replace("_", "/") : "",
        address: { postcode: r.postal_code || undefined },
        phone: r.phone || "",
        website: r.website || "",
        source: ID
    }
}

function search(cfg, query, opts, onOk, onErr) {
    opts = opts || {}
    var params = { search: query, limit: opts.limit || 15 }
    if (opts.near) { params.lat = opts.near.lat.toFixed(5); params.lng = opts.near.lon.toFixed(5) }
    return Http.request({ base: cfg.baseUrl, path: "/v2/search", params: params }, function (data) {
        var rs = (data && (data.result || (data instanceof Array ? data : []))) || []
        onOk(rs.map(normalise))
    }, onErr)
}

function reverse(cfg, lat, lon, opts, onOk, onErr) {
    onOk(null)
    return { cancel: function () {} }
}
