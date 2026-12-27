"""Native-pixel atlas of the Wreckwater line hunters.

Usage: python tools/predator_fish_art.py [output.png]
Every species owns one 288x48 row: body, lower jaw and pectoral fin, 96 px each.
Fish face right, the spine lies on y=24. Runtime geometry (hinge, eye, tail)
is repeated in scripts/line_hunter.gd; change both together.
"""
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image

W, H, MID = 96, 48, 24


def rgb(code):
    return tuple(int(code[i:i + 2], 16) for i in (0, 2, 4)) + (255,)


def curve(points, x):
    """Monotone-ish Hermite profile through authored silhouette knots."""
    xs = [p[0] for p in points]
    ys = [p[1] for p in points]
    if x <= xs[0]:
        return ys[0]
    if x >= xs[-1]:
        return ys[-1]
    i = next(k for k in range(1, len(xs)) if x <= xs[k]) - 1

    def slope(k):
        if k in (0, len(xs) - 1):
            return 0.0 if k else (ys[1] - ys[0]) / (xs[1] - xs[0])
        a = (ys[k] - ys[k - 1]) / (xs[k] - xs[k - 1])
        b = (ys[k + 1] - ys[k]) / (xs[k + 1] - xs[k])
        return 0.0 if a * b <= 0 else 2 * a * b / (a + b)

    h = xs[i + 1] - xs[i]
    t = (x - xs[i]) / h
    return ((2 * t ** 3 - 3 * t ** 2 + 1) * ys[i] + (t ** 3 - 2 * t ** 2 + t) * h * slope(i)
            + (3 * t ** 2 - 2 * t ** 3) * ys[i + 1] + (t ** 3 - t ** 2) * h * slope(i + 1))


def inside(poly, x, y):
    hit = False
    j = len(poly) - 1
    for i in range(len(poly)):
        (xi, yi), (xj, yj) = poly[i], poly[j]
        if (yi > y) != (yj > y) and x < (xj - xi) * (y - yi) / (yj - yi) + xi:
            hit = not hit
        j = i
    return hit


def put(a, x, y, c):
    if 0 <= x < W and 0 <= y < H:
        a[y, x] = rgb(c)


def fin(a, poly, root, ramp, edge, rays=2.2, under=None):
    """Webbed fin: rays fan from its root, translucent web is dithered."""
    for y in range(H):
        for x in range(W):
            if not inside(poly, x + .5, y + .5) or (under is not None and under[y, x]):
                continue
            dx, dy = x + .5 - root[0], y + .5 - root[1]
            dist = math.hypot(dx, dy)
            ray = math.sin(math.atan2(dy, dx) * rays * 7.0)
            far = min(1.0, dist / 18.0)
            tone = ramp[0] if ray > .45 else (ramp[1] if ray > -.35 else ramp[2])
            rim = not all(inside(poly, x + .5 + ox, y + .5 + oy) for ox, oy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
            if rim and dist > 5:
                tone = edge
            elif far > .72 and (x + y) % 2 == 0:
                tone = ramp[2]
            put(a, x, y, tone)


def outline(a, dark, joined=None):
    solid = a[..., 3] > 0
    out = a.copy()
    for y in range(H):
        for x in range(W):
            if solid[y, x] or (joined is not None and joined[y, x]):
                continue
            if any(0 <= x + i < W and 0 <= y + j < H and solid[y + j, x + i] for i, j in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                out[y, x] = rgb(dark)
    a[:] = out


def fish(s):
    body = np.zeros((H, W, 4), np.uint8)
    jaw = np.zeros_like(body)
    pec = np.zeros_like(body)
    hx, hy = s['hinge']
    x0, x1 = s['top'][0][0], s['top'][-1][0]
    solid = np.zeros((H, W), bool)
    lower = np.zeros((H, W), bool)
    for x in range(x0, x1 + 1):
        top, bottom = curve(s['top'], x), curve(s['bottom'], x)
        for y in range(H):
            if top <= y + .5 <= bottom:
                lip = curve(s['lip'], x) if x >= hx else 99
                if y + .5 > lip:
                    lower[y, x] = True
                else:
                    solid[y, x] = True
    for poly, root in s['fins']:
        fin(body, poly, root, s['web'], s['webedge'])
    ramp = s['ramp']
    n = len(ramp)
    for y in range(H):
        for x in range(W):
            if not (solid[y, x] or lower[y, x]):
                continue
            top, bottom = curve(s['top'], x), curve(s['bottom'], x)
            v = (y + .5 - top) / max(1.0, bottom - top)
            # Dorsal plate dark, lit upper shoulder, saturated flank, pale belly.
            tone = s['light'](v)
            row = y // 2
            scale = (x + (row % 2) * 2) % 4
            if x < hx - 6 and .16 < v < .82:
                if scale == 0 and y % 2 == 0:
                    tone -= .85
                elif scale == 1 and y % 2 == 1:
                    tone += .55
            tone += .32 if (x + y) % 2 else -.12
            tone += s['mark'](x, y, v)
            c = ramp[int(max(0, min(n - 1, round(tone))))]
            put(jaw if lower[y, x] else body, x, y, c)
    # Gill plate, seams and rivet-like speculars tie them to the copper world.
    gx = s['gill']
    for y in range(H):
        bend = round(abs(y - MID) ** 2 * s['gillbend'])
        x = gx - bend
        if solid[y, x] and .14 < (y + .5 - curve(s['top'], x)) / (curve(s['bottom'], x) - curve(s['top'], x)) < .92:
            put(body, x, y, s['seam'])
            if solid[y, x + 1]:
                put(body, x + 1, y, s['shine'] if y < MID + 1 else ramp[-3])
    for x, y in s['rivets']:
        put(body, x, y, s['shine'])
        put(body, x, y + 1, s['seam'])
    for extra in s.get('extra', []):
        extra(body)
    # The closed jaw meets the cheek without a vertical seam.
    outline(body, s['dark'], lower)
    outline(jaw, s['dark'], solid)
    # Lip line and teeth come after the outline: they must stay crisp.
    for x in range(hx, x1 + 1):
        lip = int(math.floor(curve(s['lip'], x)))
        if solid[lip - 1, x]:
            put(body, x, lip, s['dark'])
    for x, length in s['fangs']:
        lip = int(math.floor(curve(s['lip'], x)))
        for k in range(length):
            put(body, x, lip + k, 'e8dcc0' if k < length - 1 else 'b9b39a')
    for x, length in s['underfangs']:
        lip = int(math.floor(curve(s['lip'], x)))
        for k in range(length):
            put(jaw, x, lip - k, 'e8dcc0' if k < length - 1 else 'c9c1a5')
    ex, ey = s['eye']
    for y, line in enumerate(s['eyeart']):
        for x, ch in enumerate(line):
            if ch != '.':
                put(body, ex + x - len(line) // 2, ey + y - len(s['eyeart']) // 2, s['eyeink'][ch])
    fin(pec, s['pec'], s['pecroot'], s['web'], s['webedge'])
    outline(pec, s['dark'])
    return np.concatenate([body, jaw, pec], axis=1)


def ramp_light(dark, mid, pale):
    def light(v):
        if v < .13:
            return dark
        if v < .30:
            return dark + (mid - dark) * (v - .13) / .17
        if v < .62:
            return mid
        return mid + (pale - mid) * min(1.0, (v - .62) / .28)
    return light


EYE = ['.ddd.', 'dyyod', 'dypod', 'doood', '.ddd.']
EYEINK = {'d': '0c1820', 'y': 'ffe39a', 'o': 'd98a3c', 'p': '11131a'}

pike = dict(
    top=[(17, 22.2), (25, 21.2), (38, 18.6), (52, 17.2), (64, 17.8), (72, 19.6), (80, 21.6), (88, 23.2)],
    bottom=[(17, 25.6), (25, 26.8), (38, 29.6), (52, 31.2), (64, 30.6), (72, 29.0), (80, 27.6), (87, 26.4), (88, 25.4)],
    lip=[(70, 25.6), (78, 25.2), (88, 24.8)], hinge=(71, 26),
    light=ramp_light(1.2, 3.6, 6.4),
    ramp=['122430', '1b3644', '275060', '37707a', '539092', '83b1a5', 'b9cfb5', 'dfe0c3'],
    mark=lambda x, y, v: (-1.5 if v < .56 and x < 66 and (x * 1.0 + abs(y - 23) * .9) % 9 < 3.2 else 0),
    web=['c77d45', '9a5836', '6b4034'], webedge='e2a466', seam='14303a', shine='c9dcc0', dark='0a1720',
    gill=64, gillbend=.10, rivets=[(68, 20), (75, 22), (80, 23)],
    fins=[([(20, 23), (13, 14), (3, 6), (5, 15), (10, 24), (5, 33), (3, 42), (13, 34), (20, 25)], (20, 24)),
          ([(28, 21.5), (24, 11), (31, 13), (38, 19.5)], (36, 20)),
          ([(50, 18), (46, 9), (54, 12), (60, 18)], (58, 18)),
          ([(28, 26.5), (23, 37), (31, 35), (38, 28.5)], (36, 28)),
          ([(46, 30), (41, 38), (49, 36), (54, 30.5)], (53, 30))],
    fangs=[(74, 2), (77, 3), (80, 2), (83, 3), (86, 2)], underfangs=[(76, 2), (79, 2), (82, 2), (85, 3)],
    eye=(70, 22), eyeart=EYE, eyeink=EYEINK,
    pec=[(48, 24), (40, 21), (31, 26), (35, 30), (43, 29), (48, 27)], pecroot=(48, 25))

snapper = dict(
    top=[(26, 21.4), (32, 19.8), (42, 13.8), (52, 10.6), (60, 11.6), (67, 15.0), (72, 19.2), (75, 22.6)],
    bottom=[(26, 26.4), (32, 28.2), (42, 34.0), (52, 36.6), (60, 35.8), (67, 33.4), (72, 30.6), (75, 27.8)],
    lip=[(62, 28.0), (68, 26.4), (75, 24.4)], hinge=(63, 28),
    light=ramp_light(1.0, 3.7, 6.2),
    ramp=['2a1a22', '472530', '693532', '914c37', 'b36c42', 'cd9159', 'dfb880', 'ecdcb2'],
    mark=lambda x, y, v: (-1.8 if v < .70 and (x + abs(y - 24) * .35) % 10 < 3.4 and x < 55 else 0),
    web=['4f8c8a', '33656c', '234852'], webedge='8fc0ae', seam='3a1d25', shine='ffdca0', dark='140f18',
    gill=57, gillbend=.05, rivets=[(61, 16), (65, 18), (60, 33)],
    fins=[([(28, 22), (22, 14), (13, 9), (15, 18), (18, 24), (15, 30), (13, 39), (22, 34), (28, 26)], (28, 24)),
          ([(33, 20), (31, 10), (36, 12), (38, 5), (42, 8), (45, 2), (49, 6), (53, 2), (56, 7), (59, 12), (48, 14)], (48, 20)),
          ([(34, 28), (30, 38), (37, 40), (43, 35)], (42, 32)),
          ([(47, 36), (43, 44), (50, 44), (55, 36)], (53, 35))],
    fangs=[(66, 2), (69, 3), (72, 2), (74, 2)], underfangs=[(65, 2), (68, 2), (71, 3), (73, 2)],
    eye=(63, 21), eyeart=EYE, eyeink={'d': '1a0f16', 'y': 'd9fff0', 'o': '63b7a6', 'p': '10131a'},
    pec=[(52, 26), (45, 22), (36, 25), (38, 32), (46, 32), (52, 29)], pecroot=(52, 27))


def lure(a):
    path = [(55, 9), (56, 7), (57, 5), (59, 4), (61, 3), (63, 3), (65, 3), (67, 4), (69, 5), (71, 7)]
    for (ax, ay), (bx, by) in zip(path, path[1:]):
        n = max(abs(bx - ax), abs(by - ay))
        for k in range(n + 1):
            put(a, round(ax + (bx - ax) * k / n), round(ay + (by - ay) * k / n), '6f86a0')
    for x, y, c in ((71, 8, 'bff7e4'), (72, 8, 'f3ffe9'), (71, 9, 'f3ffe9'), (72, 9, 'ffffff'), (73, 9, 'bff7e4'),
                    (71, 10, '7fd8c8'), (72, 10, 'bff7e4'), (70, 9, '7fd8c8'), (73, 8, '7fd8c8'), (72, 11, '4fa5a5')):
        put(a, x, y, c)


angler = dict(
    top=[(22, 21.6), (29, 20.0), (38, 14.0), (48, 9.8), (57, 9.4), (65, 12.6), (71, 16.8), (75, 20.6)],
    bottom=[(22, 27.0), (29, 29.0), (38, 34.6), (48, 38.6), (57, 40.0), (66, 39.4), (73, 36.4), (77, 31.0)],
    lip=[(55, 32.0), (63, 29.6), (70, 25.6), (77, 21.6)], hinge=(56, 32),
    light=ramp_light(1.0, 3.0, 4.7),
    ramp=['141626', '1f2540', '2d3859', '3f5276', '5a7393', '7f9ab0', 'abc2c6', 'd3dcd2'],
    mark=lambda x, y, v: (-1.1 if math.sin(x * .62) + math.sin(y * .81 + x * .23) > .95 else (1.0 if math.sin(x * 1.7 + y * 2.3) > .965 else 0)),
    web=['a8623f', '753f3a', '4a2c39'], webedge='d5955c', seam='10142a', shine='9fc3c8', dark='090b16',
    gill=50, gillbend=.045, rivets=[(56, 14), (60, 15), (47, 34), (44, 17)],
    fins=[([(25, 22), (18, 14), (9, 11), (11, 19), (13, 24), (10, 30), (9, 38), (18, 35), (25, 27)], (25, 24)),
          ([(31, 20), (28, 9), (34, 10), (37, 4), (42, 8), (47, 11), (40, 15)], (41, 19)),
          ([(32, 29), (28, 39), (35, 41), (42, 36)], (41, 33))],
    fangs=[(60, 4), (64, 3), (67, 5), (71, 3), (74, 4)], underfangs=[(62, 4), (66, 3), (69, 5), (73, 4), (76, 3)],
    eye=(62, 18), eyeart=EYE, eyeink={'d': '090b16', 'y': 'e6fff2', 'o': '7fd8c8', 'p': '0c1020'},
    pec=[(47, 28), (40, 24), (32, 28), (33, 35), (41, 35), (47, 31)], pecroot=(47, 29),
    extra=[lure])

if __name__ == '__main__':
    target = Path(sys.argv[1] if len(sys.argv) > 1 else 'art/scene/wreckwater-line-hunters.png')
    atlas = np.concatenate([fish(s) for s in (pike, snapper, angler)])
    atlas[:4, -4:] = 255  # Opaque white swatch for untextured triangles.
    Image.fromarray(atlas).save(target)
    print(target)
