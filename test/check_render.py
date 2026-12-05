#!/usr/bin/env python3
"""Pixel assertions on the frame tst_mapview.qml renders.

Expected positions come from the same maths the test uses (centre
60.1690 N 24.9370 E, zoom 15, 256 px tiles, 540x960): the route's corner
at 60.16960 N 24.93300 E is ~93 px left and ~28 px above the centre.
Exit code is the number of failures. Needs no third-party modules.
"""
import struct
import sys
import zlib


def read_png(path):
    data = open(path, "rb").read()
    assert data[:8] == b"\x89PNG\r\n\x1a\n", "not a PNG"
    pos, idat, w = 8, b"", 0
    while pos < len(data):
        n, = struct.unpack(">I", data[pos:pos + 4])
        typ, body = data[pos + 4:pos + 8], data[pos + 8:pos + 8 + n]
        if typ == b"IHDR":
            w, h, depth, ctype = struct.unpack(">IIBB", body[:10])
            assert depth == 8 and ctype in (2, 6), "unsupported PNG"
            bpp = 4 if ctype == 6 else 3
        elif typ == b"IDAT":
            idat += body
        pos += 12 + n
    raw = zlib.decompress(idat)
    stride = w * bpp
    rows, prev = [], bytearray(stride)
    for y in range(h):
        f = raw[y * (stride + 1)]
        line = bytearray(raw[y * (stride + 1) + 1:(y + 1) * (stride + 1)])
        for i in range(stride):
            a = line[i - bpp] if i >= bpp else 0
            b = prev[i]
            c = prev[i - bpp] if i >= bpp else 0
            if f == 1: line[i] = (line[i] + a) & 255
            elif f == 2: line[i] = (line[i] + b) & 255
            elif f == 3: line[i] = (line[i] + (a + b) // 2) & 255
            elif f == 4:
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                line[i] = (line[i] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 255
        rows.append(line)
        prev = line
    return w, h, lambda x, y: tuple(rows[y][x * bpp:x * bpp + 3])


def main():
    path = sys.argv[1] if len(sys.argv) > 1 else "/tmp/sailmaps-mapview.png"
    w, h, px = read_png(path)
    fails = 0

    def check(name, cond, got):
        nonlocal fails
        print(("  PASS  " if cond else "  FAIL  ") + name + ("" if cond else "  -- got %s" % (got,)))
        fails += 0 if cond else 1

    close = lambda c, ref, tol=24: all(abs(a - b) <= tol for a, b in zip(c, ref, strict=False))
    check("frame is 540x960", (w, h) == (540, 960), (w, h))
    for (x, y) in [(5, 5), (530, 5), (5, 900), (450, 800)]:
        check("tile colour at (%d,%d) (no gaps, no seams)" % (x, y), close(px(x, y), (0xaa, 0xd3, 0xdf)), px(x, y))
    check("position dot at the centre", close(px(270, 480), (0, 255, 0), 40), px(270, 480))
    check("route vertical leg left of centre", close(px(177, 540), (255, 0, 0), 40), px(177, 540))
    check("route horizontal leg above centre", close(px(260, 452), (255, 0, 0), 40), px(260, 452))
    check("no route right of its end", close(px(380, 452), (0xaa, 0xd3, 0xdf)), px(380, 452))
    print("\n%d render check(s) failed" % fails if fails else "\nRendered frame as expected.")
    return fails


if __name__ == "__main__":
    sys.exit(main())
