#!/usr/bin/env python3
"""Download one map from CoMaps' servers the way the app's MapDownloader does
(<server>/maps/<map_series>/<v>/<id>.mwm, size and SHA-1 from countries.txt).
Used by CI to test the engine on a current map. Exit 0 on success, 2 when
no server answered (the caller treats that as "skip", not as a failure).

Usage: fetch-map.py <prebuilt>/data/countries.txt <id> <out-dir>
"""
import base64, hashlib, json, os, sys, urllib.parse, urllib.request

SERVERS = ["https://cdn-fi-1.comaps.app/", "https://comaps.firewall-gateway.de/",
           "https://comaps.openstreetmap.fr/", "https://cdn-us-2.comaps.tech/"]

def find(node, ident):
    if node.get("id") == ident and "g" not in node:
        return node
    for c in node.get("g", []):
        r = find(c, ident)
        if r:
            return r
    return None

def main():
    countries, ident, out = sys.argv[1:4]
    root = json.load(open(countries, encoding="utf-8"))
    entry = find(root, ident)
    if not entry:
        sys.exit("no map %s in %s" % (ident, countries))
    path = "maps/%s/%d/%s.mwm" % (root["map_series"], root["v"], urllib.parse.quote(ident))
    target = os.path.join(out, ident + ".mwm")
    os.makedirs(out, exist_ok=True)
    for server in SERVERS:
        url = server + path
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "SailMaps-CI (+https://github.com/pastel0510/SailMaps)"})
            data = urllib.request.urlopen(req, timeout=120).read()
        except Exception as e:  # try the next mirror
            print("%s: %s" % (url, e))
            continue
        sha = base64.b64encode(hashlib.sha1(data).digest()).decode()
        if len(data) != entry["s"] or sha != entry["sha1_base64"]:
            print("%s: size or checksum mismatch" % url)
            continue
        open(target, "wb").write(data)
        print("%s: %d bytes, map series %s, version %d" % (url, len(data), root["map_series"], root["v"]))
        return 0
    return 2

if __name__ == "__main__":
    sys.exit(main())
