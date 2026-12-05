.pragma library
.import QtQuick.LocalStorage 2.0 as LS

/*
 * SQLite storage (QtQuick.LocalStorage), in ~/.local/share/org.sailmaps/
 * SailMaps/ — the path follows from the Sailjail names set in main().
 *
 *   prefs(key PK, value)                   settings, JSON-encoded values
 *   bookmarks(id PK, name, lat, lon, category, note, created)
 *   recents(id PK, name, label, lat, lon, placeId, used)  search history
 *
 * `schemaVersion` in prefs drives migrations, as in NzbSail.
 */

var SCHEMA_VERSION = 1
var _db = null

var DEFAULTS = {
    tileSource: "osm",
    customTileUrl: "",
    geocoder: "photon",
    geocoderUrl: "",
    router: "valhalla",
    routerUrl: "",
    mapServer: "",          // CoMaps map downloads; "" = CoMaps' own mirrors
    profile: "car",
    units: "metric",
    voice: true,
    avoidTolls: false,
    avoidHighways: false,
    avoidFerries: false,
    keepScreenOn: true,
    autoRotate: true,
    lastLat: 60.1699,
    lastLon: 24.9384,
    lastZoom: 12
}

function db() {
    if (_db) return _db
    _db = LS.LocalStorage.openDatabaseSync("sailmaps", "", "SailMaps", 2000000)
    _db.transaction(function (tx) {
        tx.executeSql("CREATE TABLE IF NOT EXISTS prefs(key TEXT PRIMARY KEY, value TEXT)")
        tx.executeSql("CREATE TABLE IF NOT EXISTS bookmarks(id INTEGER PRIMARY KEY AUTOINCREMENT, " +
                      "name TEXT, lat REAL, lon REAL, category TEXT, note TEXT, created INTEGER)")
        tx.executeSql("CREATE TABLE IF NOT EXISTS recents(id INTEGER PRIMARY KEY AUTOINCREMENT, " +
                      "name TEXT, label TEXT, lat REAL, lon REAL, placeId TEXT, used INTEGER)")
        var r = tx.executeSql("SELECT value FROM prefs WHERE key='schemaVersion'")
        var v = r.rows.length ? parseInt(r.rows.item(0).value, 10) : 0
        // Future migrations go here: if (v < 2) { ... }
        if (v < SCHEMA_VERSION)
            tx.executeSql("INSERT OR REPLACE INTO prefs(key, value) VALUES('schemaVersion', ?)",
                          [String(SCHEMA_VERSION)])
    })
    return _db
}

/* --- prefs ---------------------------------------------------------------- */

function get(key) {
    var out
    db().readTransaction(function (tx) {
        var r = tx.executeSql("SELECT value FROM prefs WHERE key=?", [key])
        if (r.rows.length) {
            try { out = JSON.parse(r.rows.item(0).value) } catch (e) { out = r.rows.item(0).value }
        }
    })
    return out === undefined ? DEFAULTS[key] : out
}

function set(key, value) {
    db().transaction(function (tx) {
        tx.executeSql("INSERT OR REPLACE INTO prefs(key, value) VALUES(?, ?)", [key, JSON.stringify(value)])
    })
}

/* Every setting with its default filled in. */
function settings() {
    var s = {}
    for (var k in DEFAULTS) s[k] = DEFAULTS[k]
    db().readTransaction(function (tx) {
        var r = tx.executeSql("SELECT key, value FROM prefs")
        for (var i = 0; i < r.rows.length; i++) {
            var row = r.rows.item(i)
            if (!(row.key in DEFAULTS)) continue
            try { s[row.key] = JSON.parse(row.value) } catch (e) {}
        }
    })
    return s
}

/* --- bookmarks ------------------------------------------------------------- */

function bookmarks() {
    var out = []
    db().readTransaction(function (tx) {
        var r = tx.executeSql("SELECT * FROM bookmarks ORDER BY category, name COLLATE NOCASE")
        for (var i = 0; i < r.rows.length; i++) {
            var b = r.rows.item(i)
            out.push({ id: b.id, name: b.name, lat: b.lat, lon: b.lon,
                       category: b.category || "", note: b.note || "", created: b.created })
        }
    })
    return out
}

function addBookmark(b) {
    var id = -1
    db().transaction(function (tx) {
        var r = tx.executeSql("INSERT INTO bookmarks(name, lat, lon, category, note, created) VALUES(?,?,?,?,?,?)",
                              [b.name || "", b.lat, b.lon, b.category || "", b.note || "", Date.now()])
        id = parseInt(r.insertId, 10)
    })
    return id
}

function updateBookmark(b) {
    db().transaction(function (tx) {
        tx.executeSql("UPDATE bookmarks SET name=?, category=?, note=? WHERE id=?",
                      [b.name || "", b.category || "", b.note || "", b.id])
    })
}

function removeBookmark(id) {
    db().transaction(function (tx) { tx.executeSql("DELETE FROM bookmarks WHERE id=?", [id]) })
}

/* A bookmark within `meters`-ish of a coordinate (place page star state). */
function bookmarkAt(lat, lon) {
    var found = null
    var d = 0.0002   // ~20 m
    db().readTransaction(function (tx) {
        var r = tx.executeSql("SELECT * FROM bookmarks WHERE lat BETWEEN ? AND ? AND lon BETWEEN ? AND ? LIMIT 1",
                              [lat - d, lat + d, lon - d * 2, lon + d * 2])
        if (r.rows.length) found = r.rows.item(0)
    })
    return found
}

/* --- recents ---------------------------------------------------------------- */

var MAX_RECENTS = 30

function recents() {
    var out = []
    db().readTransaction(function (tx) {
        var r = tx.executeSql("SELECT * FROM recents ORDER BY used DESC, id DESC LIMIT ?", [MAX_RECENTS])
        for (var i = 0; i < r.rows.length; i++) {
            var x = r.rows.item(i)
            out.push({ name: x.name, label: x.label, lat: x.lat, lon: x.lon, id: x.placeId })
        }
    })
    return out
}

function addRecent(p) {
    db().transaction(function (tx) {
        // One row per place: re-using a result moves it to the top.
        tx.executeSql("DELETE FROM recents WHERE placeId=? OR (abs(lat-?) < 0.00001 AND abs(lon-?) < 0.00001)",
                      [p.id || "", p.lat, p.lon])
        tx.executeSql("INSERT INTO recents(name, label, lat, lon, placeId, used) VALUES(?,?,?,?,?,?)",
                      [p.name || "", p.label || "", p.lat, p.lon, p.id || "", Date.now()])
        tx.executeSql("DELETE FROM recents WHERE id NOT IN (SELECT id FROM recents ORDER BY used DESC, id DESC LIMIT ?)",
                      [MAX_RECENTS])
    })
}

function clearRecents() {
    db().transaction(function (tx) { tx.executeSql("DELETE FROM recents") })
}
