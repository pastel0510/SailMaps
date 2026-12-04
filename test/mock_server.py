#!/usr/bin/env python3
"""Mock geocoding / routing / tile server for SailMaps' off-device tests.

Serves the response *shapes* of the real upstream APIs, including the parts
clients get wrong:

  Photon     GET /photon/api, /photon/reverse      GeoJSON, extent [minLon, maxLat, maxLon, minLat]
                                                    400 for an unsupported lang (as Photon does)
  Nominatim  GET /nominatim/search, /reverse        strings for lat/lon/boundingbox
  Valhalla   POST /valhalla/route                   polyline6 shapes, multi-leg trips, 400 + error body
  OSRM       GET /osrm/routed-<p>/route/v1/<p>/...  polyline6 with geometries=polyline6, else polyline5
  Tiles      GET /tiles/{z}/{x}/{y}.png             a 256x256 PNG, Cache-Control set

GET /__calls returns every request seen (method, path, query, body) so tests
can assert on what was actually sent. GET /__reset clears it.

The geometry is the same L-shaped Helsinki trip test/qml/tst_geo.qml uses:
600 m north, right, 400 m east, left, 300 m north.

Usage: mock_server.py [port]
"""
import json
import math
import struct
import sys
import zlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlsplit as urlparse  # urlparse would split ";params" off OSRM coordinate lists

CALLS = []
R = 6371008.8


def destination(lat, lon, brg, dist):
    d = dist / R
    t = math.radians(brg)
    f1, l1 = math.radians(lat), math.radians(lon)
    f2 = math.asin(math.sin(f1) * math.cos(d) + math.cos(f1) * math.sin(d) * math.cos(t))
    l2 = l1 + math.atan2(math.sin(t) * math.sin(d) * math.cos(f1),
                         math.cos(d) - math.sin(f1) * math.sin(f2))
    return math.degrees(f2), math.degrees(l2)


def haversine(a, b):
    dlat = math.radians(b[0] - a[0])
    dlon = math.radians(b[1] - a[1])
    h = (math.sin(dlat / 2) ** 2 + math.cos(math.radians(a[0])) * math.cos(math.radians(b[0]))
         * math.sin(dlon / 2) ** 2)
    return 2 * R * math.asin(min(1, math.sqrt(h)))


def encode(points, precision):
    factor = 10 ** precision
    out, plat, plon = [], 0, 0
    for lat, lon in points:
        ilat, ilon = round(lat * factor), round(lon * factor)
        for v in (ilat - plat, ilon - plon):
            v = ~(v << 1) if v < 0 else (v << 1)
            while v >= 0x20:
                out.append(chr((0x20 | (v & 0x1f)) + 63))
                v >>= 5
            out.append(chr(v + 63))
        plat, plon = ilat, ilon
    return "".join(out)


def l_route(start):
    """The L-shaped trip from `start`; returns points and corner indices."""
    pts = [start]
    p = start
    for _ in range(12):
        p = destination(p[0], p[1], 0, 50)
        pts.append(p)
    c1 = len(pts) - 1
    for _ in range(8):
        p = destination(p[0], p[1], 90, 50)
        pts.append(p)
    c2 = len(pts) - 1
    for _ in range(6):
        p = destination(p[0], p[1], 0, 50)
        pts.append(p)
    return pts, c1, c2


def length(pts):
    return sum(haversine(pts[i - 1], pts[i]) for i in range(1, len(pts)))


# --- Photon ---------------------------------------------------------------

PHOTON_FEATURES = [
    {"type": "Feature", "geometry": {"type": "Point", "coordinates": [24.9525, 60.1695]},
     "properties": {"osm_id": 2532125, "osm_type": "R", "osm_key": "place", "osm_value": "square",
                    "name": "Senaatintori", "city": "Helsinki", "country": "Finland",
                    "countrycode": "FI", "postcode": "00170",
                    "extent": [24.9515, 60.1700, 24.9535, 60.1690], "type": "other"}},
    {"type": "Feature", "geometry": {"type": "Point", "coordinates": [24.9414, 60.1719]},
     "properties": {"osm_id": 1234567, "osm_type": "N", "osm_key": "amenity", "osm_value": "cafe",
                    "name": "Café Mock", "street": "Mannerheimintie", "housenumber": "5",
                    "city": "Helsinki", "country": "Finland", "countrycode": "fi", "type": "house"}},
    {"type": "Feature", "geometry": {"type": "Point", "coordinates": [24.9384, 60.1699]},
     "properties": {"osm_id": 999, "osm_type": "W", "osm_key": "building", "osm_value": "yes",
                    "street": "Kaivokatu", "housenumber": "1", "city": "Helsinki",
                    "country": "Finland", "countrycode": "FI", "type": "house"}},
]

# --- Nominatim ------------------------------------------------------------

NOMINATIM_RESULTS = [
    {"place_id": 123, "osm_type": "relation", "osm_id": 34914, "lat": "60.1674881",
     "lon": "24.9427473", "category": "boundary", "type": "administrative",
     "name": "Helsinki", "display_name": "Helsinki, Helsinki sub-region, Uusimaa, Finland",
     "boundingbox": ["59.9224887", "60.2978389", "24.7828476", "25.2544292"],
     "address": {"city": "Helsinki", "state": "Uusimaa", "country": "Finland", "country_code": "fi"}},
    {"place_id": 456, "osm_type": "node", "osm_id": 42, "lat": "60.1719", "lon": "24.9414",
     "category": "amenity", "type": "cafe", "name": "",
     "display_name": "5, Mannerheimintie, Kluuvi, Helsinki, Finland",
     "boundingbox": ["60.1718", "60.1720", "24.9413", "24.9415"],
     "address": {"road": "Mannerheimintie", "house_number": "5", "town": "Helsinki",
                 "country": "Finland", "country_code": "fi"}},
]

# --- OSM Scout Server (examples/search_v2.json in rinigus/osmscout-server) --

OSMSCOUT_RESULTS = [
    {"admin_levels": 6, "admin_region": "1, Tartu mnt, Kesklinna linnaosa, Tallinn, Harju maakond, Eesti",
     "lat": 59.43489498969089, "levels_resolved": 3, "lng": 24.758684372594075, "object_id": 39412,
     "phone": "", "postal_code": "", "title": "1, Tartu mnt", "type": "address", "website": ""},
    {"admin_region": "Tallinn, Kesklinna linnaosa, Tallinna linn, Harju maakond, Eesti",
     "lat": 59.437215, "lng": 24.745370, "object_id": "Node 621858", "title": "Tallinn",
     "type": "place_bigcity"},
]

# --- Valhalla -------------------------------------------------------------


def valhalla_leg(start, units):
    pts, c1, c2 = l_route(start)
    k = 1609.344 if units == "miles" else 1000.0
    seg = lambda a, b: length(pts[a:b + 1]) / k
    n = len(pts) - 1
    man = [
        {"type": 2, "instruction": "Drive north on Testikatu.",
         "verbal_pre_transition_instruction": "Drive north on Testikatu.",
         "street_names": ["Testikatu"], "time": 60, "length": seg(0, c1),
         "begin_shape_index": 0, "end_shape_index": c1, "travel_mode": "drive"},
        {"type": 10, "instruction": "Turn right onto Itäkatu.",
         "verbal_transition_alert_instruction": "Turn right onto Itäkatu.",
         "verbal_pre_transition_instruction": "Turn right onto Itäkatu.",
         "street_names": ["Itäkatu"], "time": 40, "length": seg(c1, c2),
         "begin_shape_index": c1, "end_shape_index": c2, "travel_mode": "drive"},
        {"type": 15, "instruction": "Turn left onto Pohjoiskatu.",
         "verbal_transition_alert_instruction": "Turn left onto Pohjoiskatu.",
         "verbal_pre_transition_instruction": "Turn left onto Pohjoiskatu.",
         "street_names": ["Pohjoiskatu"], "time": 30, "length": seg(c2, n),
         "begin_shape_index": c2, "end_shape_index": n, "travel_mode": "drive"},
        {"type": 4, "instruction": "You have arrived at your destination.",
         "verbal_pre_transition_instruction": "You have arrived at your destination.",
         "time": 0, "length": 0, "begin_shape_index": n, "end_shape_index": n,
         "travel_mode": "drive"},
    ]
    return pts, {"shape": encode(pts, 6), "maneuvers": man,
                 "summary": {"length": length(pts) / k, "time": 130}}


def valhalla_route(req):
    locs = req.get("locations") or []
    if len(locs) < 2:
        return 400, {"error_code": 120, "error": "Insufficient number of locations provided",
                     "status_code": 400}
    if any(abs(l.get("lat", 0)) > 85 for l in locs) or locs[0].get("lat") == 0:
        return 400, {"error_code": 442, "error": "No path could be found for input",
                     "status_code": 400}
    units = (req.get("directions_options") or {}).get("units", "kilometers")
    units = "miles" if units in ("miles", "mi") else "kilometers"
    legs, start, total_len, total_time = [], (locs[0]["lat"], locs[0]["lon"]), 0, 0
    for _ in range(len(locs) - 1):
        pts, leg = valhalla_leg(start, units)
        legs.append(leg)
        total_len += leg["summary"]["length"]
        total_time += leg["summary"]["time"]
        start = pts[-1]          # the next leg starts where this one ended
    return 200, {"trip": {"locations": locs, "legs": legs, "status": 0, "units": units,
                          "language": (req.get("directions_options") or {}).get("language", "en-US"),
                          "summary": {"length": total_len, "time": total_time}}}


# --- OSRM -----------------------------------------------------------------


def osrm_route(path, q):
    # .../route/v1/<profile>/<lon,lat;lon,lat>
    coords = path.rsplit("/", 1)[1]
    try:
        ll = [tuple(float(v) for v in c.split(",")) for c in coords.split(";")]
    except ValueError:
        return 400, {"code": "InvalidUrl", "message": "URL string malformed"}
    if len(ll) < 2:
        return 400, {"code": "InvalidQuery", "message": "Query string malformed"}
    if ll[0][1] == 0:
        return 400, {"code": "NoRoute", "message": "Impossible route between points"}
    precision = 6 if q.get("geometries", ["polyline"])[0] == "polyline6" else 5
    pts, c1, c2 = l_route((ll[0][1], ll[0][0]))
    loc = lambda i: [round(pts[i][1], 6), round(pts[i][0], 6)]
    steps = [
        {"distance": length(pts[:c1 + 1]), "duration": 60, "name": "Testikatu", "mode": "driving",
         "geometry": encode(pts[:c1 + 1], precision),
         "maneuver": {"type": "depart", "location": loc(0), "bearing_before": 0, "bearing_after": 0}},
        {"distance": length(pts[c1:c2 + 1]), "duration": 40, "name": "Itäkatu", "mode": "driving",
         "geometry": encode(pts[c1:c2 + 1], precision),
         "maneuver": {"type": "turn", "modifier": "right", "location": loc(c1),
                      "bearing_before": 0, "bearing_after": 90}},
        {"distance": 0, "duration": 0, "name": "Itäkatu", "mode": "driving",
         "geometry": encode([pts[c1 + 2]], precision),
         "maneuver": {"type": "notification", "location": loc(c1 + 2)}},
        {"distance": length(pts[c2:]), "duration": 30, "name": "", "ref": "Pohjoiskatu", "mode": "driving",
         "geometry": encode(pts[c2:], precision),
         "maneuver": {"type": "end of road", "modifier": "left", "location": loc(c2),
                      "bearing_before": 90, "bearing_after": 0}},
        {"distance": 0, "duration": 0, "name": "Pohjoiskatu", "mode": "driving",
         "geometry": encode([pts[-1], pts[-1]], precision),
         "maneuver": {"type": "arrive", "location": loc(len(pts) - 1)}},
    ]
    total = length(pts)
    return 200, {"code": "Ok",
                 "routes": [{"distance": total, "duration": 130, "weight": 130,
                             "geometry": encode(pts, precision),
                             "legs": [{"distance": total, "duration": 130, "steps": steps}]}],
                 "waypoints": [{"location": [p[0], p[1]], "name": ""} for p in ll]}


# --- Tiles ----------------------------------------------------------------


def png(w, h, rgb):
    raw = b"".join(b"\x00" + bytes(rgb) * w for _ in range(h))
    def chunk(t, d):
        c = struct.pack(">I", len(d)) + t + d
        return c + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b""))


TILE = png(256, 256, (0xaa, 0xd3, 0xdf))


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *a):
        pass

    def send(self, status, body, ctype="application/json", headers=None):
        data = body if isinstance(body, bytes) else json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(data)))
        for k, v in (headers or {}).items():
            self.send_header(k, v)
        self.end_headers()
        self.wfile.write(data)

    def record(self, body=None):
        u = urlparse(self.path)
        CALLS.append({"method": self.command, "path": u.path, "query": parse_qs(u.query),
                      "body": body, "ua": self.headers.get("User-Agent", "")})
        return u, parse_qs(u.query)

    def do_GET(self):
        if self.path.startswith("/__calls"):
            return self.send(200, CALLS)
        if self.path.startswith("/__reset"):
            CALLS.clear()
            return self.send(200, {"ok": True})
        u, q = self.record()
        p = u.path
        if p == "/photon/api":
            lang = q.get("lang", [""])[0]
            if lang and lang not in ("default", "en", "de", "fr"):
                return self.send(400, {"message": "Language is not supported. Supported are: default, de, en, fr"})
            text = q.get("q", [""])[0].lower()
            feats = [f for f in PHOTON_FEATURES
                     if not text or text in json.dumps(f, ensure_ascii=False).lower()] or PHOTON_FEATURES
            return self.send(200, {"type": "FeatureCollection",
                                   "features": feats[: int(q.get("limit", ["15"])[0])]})
        if p == "/photon/reverse":
            return self.send(200, {"type": "FeatureCollection", "features": PHOTON_FEATURES[2:3]})
        if p == "/nominatim/search":
            if q.get("format", [""])[0] != "jsonv2":
                return self.send(200, "<xml/>".encode(), "text/xml")
            return self.send(200, NOMINATIM_RESULTS)
        if p == "/nominatim/reverse":
            if float(q.get("lat", ["0"])[0]) == 0:
                return self.send(200, {"error": "Unable to geocode"})
            return self.send(200, NOMINATIM_RESULTS[1])
        if p == "/osmscout/v2/search":
            if "lng" in q and "lon" in q:
                return self.send(400, {"error": "lon is not a parameter"})
            return self.send(200, {"query": q.get("search", [""])[0], "parsed": [],
                                   "result": OSMSCOUT_RESULTS[: int(q.get("limit", ["15"])[0])]})
        if p == "/osmscout/v2/route":
            try:
                req = json.loads(q.get("json", [""])[0])
            except ValueError:
                return self.send(400, {"error": "bad json"})
            status, body = valhalla_route(req)
            return self.send(status, body)
        if p.startswith("/osrm/") and "/route/v1/" in p:
            status, body = osrm_route(p, q)
            return self.send(status, body)
        if p.startswith("/tiles/") and p.endswith(".png"):
            return self.send(200, TILE, "image/png", {"Cache-Control": "max-age=86400"})
        if p == "/slow":
            import time
            time.sleep(5)
            return self.send(200, {})
        return self.send(404, {"error": "not found: " + p})

    def do_POST(self):
        n = int(self.headers.get("Content-Length", "0") or 0)
        raw = self.rfile.read(n) if n else b""
        try:
            body = json.loads(raw or b"{}")
        except ValueError:
            body = None
        u, q = self.record(body)
        if u.path == "/valhalla/route":
            if body is None:
                return self.send(400, {"error_code": 100, "error": "Failed to parse json request",
                                       "status_code": 400})
            status, resp = valhalla_route(body)
            return self.send(status, resp)
        return self.send(404, {"error": "not found"})


if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8421
    ThreadingHTTPServer(("127.0.0.1", port), Handler).serve_forever()
