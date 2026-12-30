"""3D model of the first location, Brasswater Harbor.

Usage: python build_bay.py   (needs numpy and Pillow) -> brasswater_bay.glb
One unit is ten pixels of the current 2D scene: x = px / 10, y = (92 - py) / 10,
so the water line is y = 0 and the crane pulley hangs at PulleyAnchor exactly
where the game has it now. The front of the bay is z = 0, the sea goes to -z.

python build_bay.py --game   -> art/models/brasswater_bay.glb
The same bay as a backdrop of the location: the crane and the sea bed the magnet
touches lie in the plane z = 0, the bed follows the collision floor to a pixel,
the shores run far beyond the picture, there is no cut block and no hook.
"""
import io
import json
import math
import random
import struct
import sys
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
GAME = '--game' in sys.argv
OUT = HERE.parent.parent / 'art' / 'models' / 'brasswater_bay.glb' if GAME else HERE / 'brasswater_bay.glb'
# In the game the pier stands five units nearer, so its pulley is in plane 0.
NEAR = 5.0 if GAME else 0.0
R = random.Random(7)
V = lambda *a: np.array(a, float)
WIDE, DEEP, FLOOR = 96.0, 84.0, -56.0
LEFT, RIGHT = (-50.0, 146.0) if GAME else (0.0, WIDE)


def ink(code):
    return np.array([int(code[i:i + 2], 16) / 255 for i in (0, 2, 4)])


# --- Textures: small grey pixel tiles, coloured by the vertices ------------
def tile(fn, w=64, h=64):
    a = np.zeros((h, w))
    fn(a, np.random.default_rng(3))
    a = np.round(np.clip(a, 0, 1) * 14) / 14
    return Image.fromarray((a * 255).astype(np.uint8)).convert('RGB')


def smooth(rng, w, h, cells):
    """Tiling value noise."""
    g = rng.random((cells[1], cells[0]))
    ys, xs = np.mgrid[0:h, 0:w]
    fx, fy = xs / w * cells[0], ys / h * cells[1]
    x0, y0 = fx.astype(int), fy.astype(int)
    tx, ty = fx - x0, fy - y0
    tx, ty = tx * tx * (3 - 2 * tx), ty * ty * (3 - 2 * ty)
    p = lambda i, j: g[(y0 + j) % cells[1], (x0 + i) % cells[0]]
    return (p(0, 0) * (1 - tx) + p(1, 0) * tx) * (1 - ty) + (p(0, 1) * (1 - tx) + p(1, 1) * tx) * ty


def t_wood(a, rng):
    h, w = a.shape
    a[:] = .86 + (smooth(rng, w, h, (4, 32)) - .5) * .34 + (smooth(rng, w, h, (12, 64)) - .5) * .16
    for _ in range(7):
        x, y = rng.integers(0, w), rng.integers(0, h)
        for i, j, d in ((0, 0, .5), (1, 0, .55), (0, 1, .62), (-1, 0, .7), (2, 0, .72)):
            a[(y + j) % h, (x + i) % w] = d
    for _ in range(10):
        x, y, n = rng.integers(0, w), rng.integers(0, h), rng.integers(6, 20)
        a[y, np.arange(x, x + n) % w] -= .2


def t_rock(a, rng):
    h, w = a.shape
    n = smooth(rng, w, h, (6, 9)) * .55 + smooth(rng, w, h, (14, 22)) * .3 + smooth(rng, w, h, (32, 32)) * .15
    a[:] = .62 + n * .5
    edge = n - np.roll(n, 1, 0)
    a[edge < -.055] -= .16
    a[edge > .06] += .10


def t_ground(a, rng):
    h, w = a.shape
    a[:] = .80 + (smooth(rng, w, h, (8, 8)) - .5) * .2 + (rng.random((h, w)) - .5) * .13
    for _ in range(60):
        x, y = rng.integers(0, w), rng.integers(0, h)
        a[y, x] = 1.0
        a[(y + 1) % h, x] = .62


def t_shingle(a, rng):
    h, w = a.shape
    for y in range(h):
        row = y // 8
        for x in range(w):
            c = (x + (row % 2) * 4) // 8
            tone = .80 + ((c * 37 + row * 91) % 17) / 17 * .2
            if y % 8 == 7: tone -= .34
            if y % 8 == 0: tone += .1
            if (x + (row % 2) * 4) % 8 == 0: tone -= .24
            a[y, x] = tone
    a += (smooth(rng, w, h, (16, 16)) - .5) * .12


def t_brick(a, rng):
    h, w = a.shape
    for y in range(h):
        row = y // 8
        for x in range(w):
            sx = (x + (row % 2) * 8) % 16
            c = (x + (row % 2) * 8) // 16
            a[y, x] = .84 + ((c * 53 + row * 29) % 13) / 13 * .16
            if y % 8 == 7 or sx == 15: a[y, x] = .62
            elif y % 8 == 0 or sx == 0: a[y, x] += .08
    a += (smooth(rng, w, h, (16, 16)) - .5) * .12


def t_metal(a, rng):
    h, w = a.shape
    a[:] = .82 + (smooth(rng, w, h, (6, 6)) - .5) * .34 + (smooth(rng, w, h, (24, 24)) - .5) * .18


TILES = dict(wood=t_wood, rock=t_rock, ground=t_ground, shingle=t_shingle, brick=t_brick, metal=t_metal)
MATS = {k: dict(tex=k) for k in TILES}
MATS['metal'].update(metal=.35, rough=.55)
MATS['leaf'] = dict(tex='ground', two=True)
MATS['glow'] = dict(glow=(1.0, .72, .36))
MATS['water'] = dict(blend=True, two=True, rough=.18)
MATS['waterside'] = dict(blend=True, two=True, rough=.9)
MATS['foam'] = dict(blend=True, two=True, rough=.9)

# --- Mesh builder ----------------------------------------------------------
PARTS = {}


class Part:
    def __init__(self, name):
        self.f = {}
        self.shift = V(0, 0, NEAR if name in ('Pier', 'House', 'Crane', 'PierCargo', 'PierBoat', 'PierFoam') else 0)
        self.base, self.scale = V(0, 0, 0), 1.0
        PARTS[name] = self

    def tri(self, mat, p, c, uv, n=None):
        s = self.f.setdefault(mat, ([], [], [], []))
        p = [self.base + (np.asarray(q, float) - self.base) * self.scale + self.shift for q in p]
        if n is None:
            k = np.cross(p[1] - p[0], p[2] - p[0])
            size = np.linalg.norm(k)
            if size < 1e-9: return
            n = [k / size] * 3
        s[0].extend(p); s[1].extend(n); s[2].extend(uv); s[3].extend(c)

    def quad(self, mat, p, c, uv, n=None):
        c = c if isinstance(c, list) else [c] * 4
        for i in ((0, 1, 2), (0, 2, 3)):
            self.tri(mat, [p[k] for k in i], [c[k] for k in i], [uv[k] for k in i], None if n is None else [n[k] for k in i])

    def box(self, at, size, color, mat='wood', axes=None, vary=.07, taper=1.0):
        """axes: 3x3 rows, local x, y, z. taper narrows the top."""
        ax = np.eye(3) if axes is None else axes
        at, h = np.asarray(at, float), np.asarray(size, float) / 2
        c = color * (1 + R.uniform(-vary, vary))
        o = (R.random() * 4, R.random() * 4)

        def pt(i, j, k):
            t = taper if j > 0 else 1.0
            return at + ax[0] * i * h[0] * t + ax[1] * j * h[1] + ax[2] * k * h[2] * t
        for a, b, d in ((0, 1, 2), (1, 2, 0), (2, 0, 1)):
            for s in (1, -1):
                q = []
                for i, j in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                    v = [0, 0, 0]
                    v[a], v[b], v[d] = i * s, j, s
                    q.append(v)
                u, w = (a, b) if h[a] >= h[b] else (b, a)
                uv = [((v[u] * h[u]) / 4 + o[0], (v[w] * h[w]) / 4 + o[1]) for v in q]
                shade = .80 if (b == 2 and False) else 1.0
                self.quad(mat, [pt(*v) for v in q], c * shade, uv)

    def beam(self, a, b, w, h, color, mat='wood', up=(0, 1, 0), vary=.07):
        a, b = np.asarray(a, float), np.asarray(b, float)
        x = b - a; n = np.linalg.norm(x); x = x / n
        up = np.asarray(up, float)
        if abs(np.dot(x, up)) > .98: up = V(0, 0, 1)
        z = np.cross(x, up); z /= np.linalg.norm(z)
        self.box((a + b) / 2, (n, h, w), color, mat, np.array([x, np.cross(z, x), z]), vary)

    def tube(self, pts, radii, sides, color, mat='wood', caps=True, soft=True, tint=None, vary=.05):
        """Rounded sweep through points; radii per point."""
        pts = [np.asarray(p, float) for p in pts]
        color = color * (1 + R.uniform(-vary, vary))
        rings, norms, length, run = [], [], 0.0, []
        side = None
        for i, p in enumerate(pts):
            d = pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]
            d /= np.linalg.norm(d)
            if side is None:
                side = np.cross(d, V(0, 0, 1) if abs(d[2]) < .9 else V(1, 0, 0))
            side = side - d * np.dot(side, d); side /= np.linalg.norm(side)
            other = np.cross(d, side)
            ns = [side * math.cos(2 * math.pi * k / sides) + other * math.sin(2 * math.pi * k / sides) for k in range(sides)]
            rings.append([p + n * radii[i] for n in ns]); norms.append(ns)
            if i: length += np.linalg.norm(p - pts[i - 1])
            run.append(length)
        col = [tint(p, color) if tint else color for p in pts]
        around = max(1, round(2 * math.pi * max(radii) / 4 * 2)) / 2
        for i in range(len(pts) - 1):
            for k in range(sides):
                m = (k + 1) % sides
                u0, u1 = k / sides * around, (k + 1) / sides * around
                self.quad(mat, [rings[i][k], rings[i][m], rings[i + 1][m], rings[i + 1][k]],
                          [col[i], col[i], col[i + 1], col[i + 1]],
                          [(run[i] / 4, u0), (run[i] / 4, u1), (run[i + 1] / 4, u1), (run[i + 1] / 4, u0)],
                          [norms[i][k], norms[i][m], norms[i + 1][m], norms[i + 1][k]] if soft else None)
        if caps:
            for e, order in ((0, -1), (-1, 1)):
                if radii[e] < .01: continue
                for k in range(sides):
                    m = (k + 1) % sides
                    a, b = (rings[e][k], rings[e][m]) if order > 0 else (rings[e][m], rings[e][k])
                    self.tri(mat, [pts[e], a, b], [col[e] * .92] * 3, [(0, 0), (.1, 0), (.1, .1)])

    def lathe(self, at, profile, sides, color, mat, soft=True, stripes=None):
        at = np.asarray(at, float)
        for i in range(len(profile) - 1):
            (r0, y0), (r1, y1) = profile[i], profile[i + 1]
            c = stripes[i] if stripes else color
            slope = V(y1 - y0, r0 - r1); slope = slope / (np.linalg.norm(slope) + 1e-9)
            for k in range(sides):
                a, b = 2 * math.pi * k / sides, 2 * math.pi * (k + 1) / sides
                # Counter-clockwise from outside.
                P = lambda r, y, t: at + V(r * math.cos(t), y, -r * math.sin(t))
                N = lambda t: V(slope[0] * math.cos(t), slope[1], -slope[0] * math.sin(t))
                u = max(r0, r1) * 2 * math.pi / 4
                self.quad(mat, [P(r0, y0, a), P(r0, y0, b), P(r1, y1, b), P(r1, y1, a)], c,
                          [(k / sides * u, -y0 / 4), ((k + 1) / sides * u, -y0 / 4), ((k + 1) / sides * u, -y1 / 4), (k / sides * u, -y1 / 4)],
                          [N(a), N(b), N(b), N(a)] if soft else None)

    def rock(self, at, size, color, tint=None, rough=.22):
        """Chipped boulder from a jittered icosahedron split once."""
        g = (1 + 5 ** .5) / 2
        vs = [V(*p) for p in ((-1, g, 0), (1, g, 0), (-1, -g, 0), (1, -g, 0), (0, -1, g), (0, 1, g), (0, -1, -g), (0, 1, -g), (g, 0, -1), (g, 0, 1), (-g, 0, -1), (-g, 0, 1))]
        fs = ((0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1))
        bank = {}

        def jig(p):
            key = tuple(np.round(p, 4))
            if key not in bank:
                q = p / np.linalg.norm(p)
                bank[key] = np.asarray(at, float) + q * np.asarray(size, float) * (1 + R.uniform(-rough, rough))
            return bank[key]
        for f in fs:
            a, b, c = (vs[i] for i in f)
            ab, bc, ca = (a + b) / 2, (b + c) / 2, (c + a) / 2
            for t in ((a, ab, ca), (b, bc, ab), (c, ca, bc), (ab, bc, ca)):
                p = [jig(v) for v in t]
                shade = color * R.uniform(.9, 1.08)
                self.tri('rock', p, [tint(q, shade) if tint else shade for q in p], [((q[0] + q[2]) / 4, (q[1] + q[2] * .3) / 4) for q in p])


def blend(a, b, t):
    return a + (b - a) * min(1.0, max(0.0, t))


def step(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def drown(p, c):
    """Colour of anything under water: teal near the surface, blue in the
    depth and paler the farther it lies, like the layers of the painting."""
    y = p[1]
    if y >= .15: return c
    deep = min(1.0, max(0.0, -y) / 44)
    sea = blend(ink('63aca4'), ink('2f6884'), deep ** .8)
    sea = blend(sea, ink('4f97a0'), step(3, 30, -p[2]) * .45)
    wet = blend(c * V(.80, .97, .98), sea, .30 + .30 * deep + .16 * step(3, 30, -p[2]))
    return blend(c, wet, (.15 - y) / .7)


# --- Terrain ---------------------------------------------------------------
def line(text):
    return [tuple(float(v) for v in p.split(',')) for p in text.split()]


# The four ridges of the painted sea bed, in its own pixels, front to back.
RIDGES = [
    (0.0, line('0,222 40,238 100,257 130,285 160,295 178,325 200,342 260,362 300,378 325,398 370,405 405,428 450,432 475,450 495,475 530,487 600,482 640,470 670,478 690,495 710,520 745,540 800,522 850,500 900,475 940,487 960,490')),
    (-9.0, line('0,178 60,200 130,240 170,280 200,312 260,335 310,370 360,372 430,392 470,390 530,440 600,442 650,435 700,475 740,513 780,512 850,465 900,435 960,440')),
    (-17.0, line('0,150 80,162 160,195 200,262 260,285 310,340 380,345 410,367 470,367 520,400 570,400 640,380 680,405 720,450 790,472 850,430 900,405 960,400')),
    (-26.0, line('0,84 75,100 130,150 160,168 200,212 300,240 340,280 420,308 465,325 495,358 570,370 610,360 650,338 690,360 720,398 760,402 830,395 905,340 960,330')),
    (-40.0, line('0,58 90,68 170,88 230,130 330,190 420,230 500,240 600,250 700,262 780,240 850,170 900,110 960,78')),
    (-56.0, line('0,46 100,52 200,70 270,92 340,120 420,140 500,150 600,190 680,220 740,190 800,120 850,84 960,56')),
    (-70.0, line('0,30 100,20 200,42 300,66 380,80 440,92 520,104 600,150 660,200 720,170 770,100 830,60 960,36')),
    (-84.0, line('0,10 90,-6 180,18 280,40 360,34 440,58 520,76 580,120 650,205 710,180 760,84 840,30 960,4')),
]
ISLE = V(52.7, 0, -52.0)
FLOOR_LINE = None
if GAME:
    # The bed the magnet collides with, stored under the old chart.
    chart = np.asarray(Image.open(HERE.parent.parent / 'art' / 'brasswater.png').convert('RGBA')).astype(int)
    FLOOR_LINE = chart[620 + 166, :960, 0] + chart[620 + 166, :960, 1] * 256


def at_line(pts, x):
    x *= 10
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        if x <= x1:
            t = max(0.0, (x - x0) / (x1 - x0))
            t = t * t * (3 - 2 * t) * .5 + t * .5
            return y0 + (y1 - y0) * t
    return pts[-1][1]


NOISE = np.random.default_rng(11).random((256, 256))


def noise(x, y):
    i, j = math.floor(x), math.floor(y)
    u, v = x - i, y - j
    u, v = u * u * (3 - 2 * u), v * v * (3 - 2 * v)
    g = lambda a, b: NOISE[b % 256, a % 256]
    return ((g(i, j) * (1 - u) + g(i + 1, j) * u) * (1 - v) + (g(i, j + 1) * (1 - u) + g(i + 1, j + 1) * u) * v) * 2 - 1


def height(x, z):
    if not GAME: return relief(x, z)
    crest = (92 - np.interp(x * 10, np.arange(960), FLOOR_LINE)) / 10
    if z >= 0: return crest - z * .06
    y = relief(min(WIDE, max(0.0, x)) if z > -24 else x, z)
    # A gully behind the first ridge keeps its outline crisp for the player.
    y = blend(crest, y, step(0, 9, -z)) - 3.4 * step(0, 3.4, -z) * (1 - step(4.5, 9, -z))
    # Far shores are lower: they are a horizon here, not the subject.
    return 1.2 + (y - 1.2) * .55 if y > 1.2 else y


def relief(x, z):
    z = max(z, -DEEP)
    for (z0, a), (z1, b) in zip(RIDGES, RIDGES[1:]):
        if z >= z1:
            t = (z0 - z) / (z0 - z1)
            # A ledge at every ridge, a steeper face behind it.
            s = step(.30, .92, t) if z1 >= -26 else step(0, 1, t)
            y = (92 - (at_line(a, x) * (1 - s) + at_line(b, x) * s)) / 10
            break
    edge = min(1.0, -z / 2.5)
    rough = .85 * noise(x * .22 + 3, z * .22) + .45 * noise(x * .55, z * .55 + 9) + .18 * noise(x * 1.3, z * 1.3)
    calm = .35 if -3 < y < 1.2 else 1.0
    y += rough * edge * calm
    if y > 1.5: y += (y - 1.5) * .22 * noise(x * .33 + 40, z * .33)
    # Lighthouse islet: a rocky dome with a flat top.
    d = math.hypot((x - ISLE[0]) / 1.35, z - ISLE[2])
    dome = 2.9 - max(0, d - 2.6) * .95 + .5 * noise(x * .7, z * .7 + 50) * (d > 2.4)
    return max(y, dome)


STEP = .8
NX0, NZ0 = round(WIDE / STEP), round(DEEP / STEP)


def build_terrain():
    t = Part('Terrain')
    if GAME:
        xs = np.concatenate([np.arange(LEFT, -2, 1.7), np.arange(-2, 98, .8), np.arange(98, RIGHT + 1, 1.7)])
        zs = [3.4, 1.7, 0.0]
        while zs[-1] > -DEEP: zs.append(zs[-1] - .8 - .013 * -zs[-1])
    else: xs, zs = [i * STEP for i in range(NX0 + 1)], [-j * STEP for j in range(NZ0 + 1)]
    NX, NZ = len(xs) - 1, len(zs) - 1
    P = np.zeros((NZ + 1, NX + 1, 3))
    for j in range(NZ + 1):
        for i in range(NX + 1):
            x, z = xs[i], zs[j]
            if 0 < i < NX and z < 0: x += .26 * noise(i * 7.3, j * 3.1) * STEP * 1.6
            if 0 < j < NZ and z < 0: z += .26 * noise(i * 2.7 + 90, j * 6.1) * STEP * 1.6
            P[j, i] = x, height(x, z), z
    H = P[..., 1]
    # Hollows are darker, crests lighter.
    pad = np.pad(H, 3, mode='edge')
    mean = sum(np.roll(np.roll(pad, a, 0), b, 1) for a in (-3, -1, 1, 3) for b in (-3, -1, 1, 3))[3:-3, 3:-3] / 16
    open_ = np.clip((H - mean) * .20, -.30, .24)
    grass, grass2, sand, stone, silt, moss = map(ink, ('74794a', '8c8a52', 'cfae7e', '8b7a70', '6f8f86', '4f7f74'))

    def color(p, up, o):
        x, y, z = p
        n = noise(x * .4 + 7, z * .4)
        if y > .1:
            c = blend(sand, blend(grass, grass2, .5 + n * .8), step(.7, 1.5, y + n * .35))
            c = blend(stone, c, step(.62, .82, up))
        else:
            c = blend(sand * .92, silt, step(0, 5, -y + n))
            c = blend(c, moss, step(.1, .6, n) * .55)
            c = blend(stone * V(.62, .72, .80), c, step(.55, .85, up))
        return drown(p, c * (1 + o))
    for j in range(NZ):
        for i in range(NX):
            a, b, c, d = P[j, i], P[j, i + 1], P[j + 1, i + 1], P[j + 1, i]
            tris = ((a, b, c), (a, c, d)) if (i + j) % 2 else ((a, b, d), (b, c, d))
            o = open_[j, i]
            for f in tris:
                n = np.cross(f[1] - f[0], f[2] - f[0]); n /= np.linalg.norm(n)
                m = sum(f) / 3
                k = color(m, n[1], o) * R.uniform(.965, 1.035)
                steep = n[1] < .74
                uv = [((q[0] + q[2] * .6) / 4, (-q[1] + q[2] * .2) / 4) if steep else (q[0] / 4, q[2] / 4) for q in f]
                t.tri('rock' if steep else 'ground', f, [k] * 3, uv)
    # The cut sides show layers of earth, like a slice of the bay.
    bands = [(0, '6b8f92'), (.7, '56788a'), (2.6, '46647a'), (7, '3c576d'), (14, '344c62'), (25, '2d4257'), (90, '26394d')]
    # The game needs the solid ground clearly darker than the open water.
    if GAME: bands = [(0, '6f9a98'), (.55, '3d6272'), (2.2, '30505f'), (6, '294556'), (13, '243d4e'), (24, '203646'), (90, '1c3040')]

    def wall(edge, out):
        for a, b in zip(edge, edge[1:]):
            for (d0, c0), (d1, _) in zip(bands, bands[1:]):
                q = []
                for p, d in ((a, d1), (b, d1), (b, d0), (a, d0)):
                    wob = .7 * noise((p[0] + p[2]) * .25 + d * 3, d) * min(1.0, d / 2)
                    q.append(V(p[0], max(FLOOR, p[1] - d - wob * d * .22), p[2]))
                if q[0][1] >= q[3][1] - .01 and q[1][1] >= q[2][1] - .01: continue
                land = ink(c0) if a[1] < 0 else blend(ink('7d6553'), ink(c0), min(1, d0 / 6))
                k = land * R.uniform(.97, 1.03)
                t.quad('rock', q, k, [((p[0] + p[2]) / 6, -p[1] / 6) for p in q])
    wall([P[0, i] for i in range(NX + 1)], 0)
    if GAME: return P
    wall([P[j, NX] for j in range(NZ + 1)], 0)
    wall([P[NZ, i] for i in range(NX, -1, -1)], 0)
    wall([P[j, 0] for j in range(NZ, -1, -1)], 0)
    c = [V(0, FLOOR, -DEEP), V(WIDE, FLOOR, -DEEP), V(WIDE, FLOOR, 0), V(0, FLOOR, 0)]
    t.quad('rock', c, ink('1c2b3b'), [(0, 0), (16, 0), (16, 14), (0, 14)])
    return P


# --- Water -----------------------------------------------------------------
def build_water(P):
    NX, NZ = P.shape[1] - 1, P.shape[0] - 1
    w, side, foam = Part('WaterSurface'), Part('WaterSides'), Part('Foam')
    n, m = 64, 56
    if GAME: Part('PierFoam')
    G = [[None] * (n + 1) for _ in range(m + 1)]
    for j in range(m + 1):
        for i in range(n + 1):
            x, z = LEFT + (RIGHT - LEFT) * i / n, -DEEP * j / m
            y = 0 if i in (0, n) or j in (0, m) else .10 * noise(x * .30, z * .55) + .05 * noise(x * .8, z * .9)
            deep = step(.2, 11, -height(x, z))
            c = blend(ink('8fd0bc'), ink('3f8f9c'), deep) * (1 + .05 * noise(x * .15, z * .5))
            G[j][i] = (V(x, y, z), np.append(c, .36 + .30 * deep))
    for j in range(m):
        for i in range(n):
            q = [G[j][i], G[j][i + 1], G[j + 1][i + 1], G[j + 1][i]]
            if min(height(p[0][0], p[0][2]) for p in q) > .6: continue
            w.quad('water', [p[0] for p in q], [p[1] for p in q], [(0, 0)] * 4)

    if GAME:
        lip = np.append(ink('5aa79f'), 1)
        w.quad('water', [V(LEFT, -.3, 0), V(RIGHT, -.3, 0), V(RIGHT, 0, 0), V(LEFT, 0, 0)], [lip] * 4, [(0, 0)] * 4)
        for k in range(8):
            z0, z1 = -DEEP * 1.42 ** k, -DEEP * 1.42 ** (k + 1)
            c = np.append(ink('3f8f9c') * (1 + .05 * k / 8), 1)
            w.quad('water', [V(-900, 0, z0), V(996, 0, z0), V(996, 0, z1), V(-900, 0, z1)], [c] * 4, [(0, 0)] * 4)

    def face(edge):
        if GAME: return
        for a, b in zip(edge, edge[1:]):
            if a[1] >= 0 and b[1] >= 0: continue
            rows = 8
            for r in range(rows):
                q = []
                for p, k in ((a, r + 1), (b, r + 1), (b, r), (a, r)):
                    q.append(V(p[0], min(0, p[1]) * k / rows, p[2]))
                col = [np.append(blend(ink('6fc4b4'), ink('17506e'), min(1, -p[1] / 42) ** .6), .10 + .16 * min(1, -p[1] / 40)) for p in q]
                side.quad('waterside', q, col, [(0, 0)] * 4)
    face([P[0, i] for i in range(NX + 1)])
    face([P[j, NX] for j in range(NZ + 1)])
    face([P[NZ, i] for i in range(NX, -1, -1)])
    face([P[j, 0] for j in range(NZ, -1, -1)])
    # Surf along the shore: a ribbon following the water line.
    white = ink('f2f0dc')
    H = P[..., 1]
    for j in range(NZ):
        for i in range(NX):
            c = [P[j, i], P[j, i + 1], P[j + 1, i + 1], P[j + 1, i]]
            cut = []
            for a, b in zip(c, c[1:] + c[:1]):
                if (a[1] > 0) != (b[1] > 0):
                    cut.append(a + (b - a) * (a[1] / (a[1] - b[1])))
            if len(cut) != 2: continue
            low = min(c, key=lambda p: p[1])
            a, b = cut
            out = low - (a + b) / 2; out[1] = 0
            out /= np.linalg.norm(out) + 1e-9
            for near, far, al in ((-.12, .22, .85), (.62, .78, .40)):
                q = [a + out * near, b + out * near, b + out * far, a + out * far]
                q = [V(p[0], .13, p[2]) for p in q]
                if np.cross(q[1] - q[0], q[2] - q[0])[1] < 0: q = [q[1], q[0], q[3], q[2]]
                foam.quad('foam', q, np.append(white, al), [(0, 0)] * 4)
    # Long glints, as painted on the present water.
    for _ in range(46):
        x, z, l = R.uniform(4, 92), -R.uniform(2, 70), R.uniform(1.6, 5)
        if max(height(x + d, z) for d in (-l / 2, 0, l / 2)) > -1.0: continue
        for k in range(6):
            a, b = x - l / 2 + l * k / 6, x - l / 2 + l * (k + 1) / 6
            t = lambda q: .09 * math.sin(math.pi * min(1, max(0, (q - x) / l + .5)))
            foam.quad('foam', [V(a, .14, z + t(a)), V(b, .14, z + t(b)), V(b, .14, z - t(b)), V(a, .14, z - t(a))], np.append(white, .5), [(0, 0)] * 4)


def ring(foam, x, z, r):
    for k in range(14):
        a, b = 2 * math.pi * k / 14, 2 * math.pi * (k + 1) / 14
        p = lambda t, q: V(x + math.cos(t) * q, .15, z - math.sin(t) * q)
        foam.quad('foam', [p(a, r * 1.02), p(a, r * 1.55), p(b, r * 1.55), p(b, r * 1.02)], np.append(ink('f2f0dc'), .55), [(0, 0)] * 4)


# --- Pier ------------------------------------------------------------------
OAK, OLD, DARK, PALE = map(ink, ('b98a5b', '9c7450', '6d5340', 'd4a873'))
IRON, COPPER, RUST, ROPE = map(ink, ('59636b', 'c0764a', '9a5538', 'd0b483'))
DECK = 1.05
Z0, Z1 = -3.0, -10.6


SHORE = 30.5 if GAME else 24.6


def ground(x, z):
    return height(x, z + NEAR)


def build_pier():
    p = Part('Pier')
    pile_x = [.6, 4.2, 8.0, 11.2, 13.1]

    def wet(at, c):
        c = blend(c, ink('5f7d62'), step(1.0, -.6, at[1]) * .75)
        c = blend(c, ink('dcd8c0') * .85, .55 if -.9 < at[1] < -.2 else 0)
        return drown(at, c)
    for z in (Z0 - .35, (Z0 + Z1) / 2, Z1 + .35):
        for x in pile_x:
            low = ground(x, z) - 1.2
            lean = R.uniform(-.10, .10)
            top = 1.0 if x < 13 else 1.75
            ys = [top, .55, -.1, -.35, -.7, -1.3] + [y for y in np.arange(-3, low, -2.6)] + [low]
            p.tube([V(x + lean * max(0, -y) / 6, y, z) for y in ys], [.25 + .012 * max(0, -y) * .4 for y in ys], 9, OLD, 'wood', tint=wet)
            for y in (.35, -5.5, -11):
                if y > low + 1:
                    q = V(x + lean * max(0, -y) / 6, y, z)
                    p.tube([q + V(0, .09, 0), q - V(0, .09, 0)], [.31, .31], 9, IRON, 'metal', tint=drown, soft=False)
            ring(PARTS['PierFoam' if GAME else 'Foam'], x, z, .27)
            if x == 13.1: p.tube([V(x + lean * 0, 1.75, z), V(x, 1.92, z)], [.27, .16], 9, IRON, 'metal')
    # Cross braces, as on the painting.
    for z in (Z0 - .35, Z1 + .35):
        for a, b, y0, y1 in ((0, 1, -1.6, -5), (1, 2, -6.4, -2.4), (2, 3, -2.2, -6), (3, 4, -6.6, -2.2), (2, 3, -7.6, -10.6), (3, 4, -11, -7.4)):
            q0, q1 = V(pile_x[a], y0, z + .28), V(pile_x[b], y1, z + .28)
            if min(y0 - ground(q0[0], z), y1 - ground(q1[0], z)) < .3: continue
            p.tube([q0 + (q1 - q0) * k / 4 for k in range(5)], [.105] * 5, 6, OLD, 'wood', tint=wet)
    # Bearers, joists and single deck boards.
    for x in pile_x:
        p.beam(V(x, .72, Z0 + .3), V(x, .72, Z1 - .3), .34, .32, DARK)
    for z in np.linspace(Z0 - .3, Z1 + .3, 5):
        p.beam(V(-0, .93, z), V(13.6, .93, z), .2, .14, DARK)
    x = .02
    while x < 13.6:
        w = R.uniform(.36, .46)
        out = R.uniform(-.09, .13)
        c = blend(OAK, PALE, R.random() * .7) * R.uniform(.9, 1.05)
        p.box(V(x + w / 2, DECK, (Z0 + Z1) / 2 + out / 2), (w - .045, .11, Z0 - Z1 + .5 + out), c)
        for z in (Z0 - .3, Z1 + .3):
            for d in (-.09, .09):
                p.box(V(x + w / 2 + d, DECK + .06, z), (.045, .02, .045), IRON, 'metal')
        x += w
    for z in (Z0 + .32, Z1 - .32):
        p.beam(V(0, .84, z), V(13.75, .84, z), .12, .34, OLD)
    p.beam(V(13.75, .84, Z0 + .3), V(13.75, .84, Z1 - .3), .12, .34, OLD)
    # Rail at the back and along the house, with sagging rope.
    posts = [V(x, DECK, Z1 + .05) for x in (.4, 2.6, 4.8, 7.0, 9.2, 11.4, 13.3)]
    for q in posts:
        p.beam(q, q + V(0, 1.05, 0), .15, .15, OLD)
        p.box(q + V(0, 1.08, 0), (.22, .07, .22), DARK)
    for a, b in zip(posts, posts[1:]):
        for h, sag in ((.92, .16), (.52, .13)):
            p.tube([a + (b - a) * k / 8 + V(0, h - math.sin(math.pi * k / 8) * sag, 0) for k in range(9)], [.035] * 9, 5, ROPE)
    # Gangway to the shore behind the pier.
    a, b = V(2.2, DECK - .02, Z1 - .2), V(2.2, ground(2.2, -SHORE) + .35, -SHORE)
    n = 34
    for k in range(n):
        q = a + (b - a) * (k + .5) / n
        p.box(q, (1.9 + R.uniform(-.06, .06), .09, np.linalg.norm(b - a) / n - .04), blend(OAK, PALE, R.random() * .5))
    for s in (-.75, .75):
        p.beam(a + V(s, -.13, 0), b + V(s, -.13, 0), .14, .17, DARK)
        for k in range(1, 5):
            q = a + (b - a) * k / 5 + V(s, 0, 0)
            low = min(-.4, ground(q[0], q[2])) - .6 if ground(q[0], q[2]) < q[1] - .2 else q[1] - .5
            p.tube([q + V(0, .75, 0), V(q[0], .0, q[2]), V(q[0], low, q[2])], [.10, .11, .12], 7, OLD, tint=wet)
    # Ladder into the water.
    for s in (-.3, .3): p.tube([V(6.2 + s, 1.75, Z0 + .5), V(6.2 + s, .2, Z0 + .5), V(6.2 + s, -3.4, Z0 + .5)], [.055] * 3, 6, IRON, 'metal', tint=drown)
    for y in np.arange(-3.1, 1.0, .5): p.tube([V(5.9, y, Z0 + .5), V(6.5, y, Z0 + .5)], [.04, .04], 6, IRON, 'metal', tint=drown)
    # Old tyres as fenders.
    for x in (2.4, 9.6):
        ts = [2 * math.pi * k / 12 for k in range(13)]
        p.tube([V(x + math.cos(t) * .42, -.0 + math.sin(t) * .42, Z0 + .58) for t in ts], [.14] * 13, 7, ink('3b3a40'), 'metal', caps=False)
        p.tube([V(x, .4, Z0 + .58), V(x, 1.0, Z0 + .42)], [.03, .03], 5, ROPE)


# --- House -----------------------------------------------------------------
def build_house():
    h = Part('House')
    x0, x1, z0, z1 = .75, 5.0, -4.9, -8.9
    y0, y1 = DECK + .06, DECK + 2.15
    wall, wall2, trim = ink('a0644a'), ink('8a5340'), ink('ddb98a')
    cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
    h.box(V(cx, y0 + .08, cz), (x1 - x0 + .16, .2, z0 - z1 + .16), ink('80776f'), 'brick')
    rows = 9
    dy = (y1 - y0 - .16) / rows
    door, win, win2 = (3.35, 4.15), (1.35, 2.55), (4.45, 4.85)
    for r in range(rows):
        y = y0 + .16 + dy * (r + .5)
        c = blend(wall, wall2, R.random())
        for z, s in ((z0, 1), (z1, -1)):
            cuts = [x0, x1]
            if s > 0:
                if r < 8: cuts += list(door)
                if 2 <= r <= 6: cuts += list(win)
            cuts.sort()
            for a, b in zip(cuts, cuts[1:]):
                m = (a + b) / 2
                if s > 0 and ((r < 8 and door[0] < m < door[1]) or (2 <= r <= 6 and win[0] < m < win[1])): continue
                h.box(V(m, y, z), (b - a, dy * .93, .12), c)
        for x in (x0, x1):
            if x == x1 and 3 <= r <= 6:
                for a, b in ((z0, -6.3), (-7.5, z1)): h.box(V(x, y, (a + b) / 2), (.12, dy * .93, abs(b - a)), c)
            else: h.box(V(x, y, cz), (.12, dy * .93, z0 - z1), c)
    # Dark inside, so gaps between boards stay believable.
    h.box(V(cx, (y0 + y1) / 2, cz), (x1 - x0 - .22, y1 - y0 - .1, z0 - z1 - .22), ink('3a2a2a'))
    for x in (x0, x1):
        for z in (z0, z1): h.box(V(x, (y0 + y1) / 2 + .05, z), (.24, y1 - y0, .24), trim * .82)

    def window(c, u, w, t, out):
        """c centre, u direction of width."""
        h.box(c, tuple(abs(u) * w + V(0, t, 0) + abs(out) * .05), V(1, .78, .45), 'glow', vary=0)
        for s in (-1, 1):
            h.box(c + u * s * w / 2 + out * .06, tuple(abs(u) * .1 + V(0, t + .18, 0) + abs(out) * .14), trim)
            h.box(c + V(0, s * t / 2, 0) + out * .06, tuple(abs(u) * (w + .18) + V(0, .1, 0) + abs(out) * .14), trim)
            h.box(c + u * s * (w / 2 + .24) + out * .03, tuple(abs(u) * .3 + V(0, t + .1, 0) + abs(out) * .07), ink('4d7a78'))
        h.box(c + out * .05, tuple(abs(u) * .06 + V(0, t, 0) + abs(out) * .08), trim)
        h.box(c + out * .05, tuple(abs(u) * w + V(0, .06, 0) + abs(out) * .08), trim)
        h.box(c + V(0, -t / 2 - .1, 0) + out * .14, tuple(abs(u) * (w + .3) + V(0, .07, 0) + abs(out) * .26), trim * .9)
    window(V(1.95, y0 + 1.18, z0 + .01), V(1, 0, 0), 1.02, .86, V(0, 0, 1))
    window(V(x1 + .01, y0 + 1.24, -6.9), V(0, 0, 1), 1.0, .72, V(1, 0, 0))
    # Door with iron straps.
    for k in range(4): h.box(V(3.45 + k * .2, y0 + .98, z0 + .03), (.185, 1.72, .09), ink('5b7f78'))
    for y in (.5, 1.45): h.box(V(3.75, y0 + y, z0 + .09), (.72, .07, .03), IRON, 'metal')
    h.box(V(4.02, y0 + .95, z0 + .12), (.07, .16, .06), COPPER, 'metal')
    for x in (3.3, 4.2): h.box(V(x, y0 + .98, z0 + .06), (.11, 1.9, .16), trim)
    h.box(V(3.75, y0 + 1.93, z0 + .07), (1.06, .13, .2), trim)
    h.box(V(3.75, y0 + .04, z0 + .4), (1.1, .1, .6), OLD)
    # Hipped roof laid in courses of shingles.
    slate = ink('7f9a98')
    e, top = .42, y1 + 1.35
    A = [V(x0 - e, y1 - .02, z0 + e), V(x1 + e, y1 - .02, z0 + e), V(x1 + e, y1 - .02, z1 - e), V(x0 - e, y1 - .02, z1 - e)]
    B = [V(cx - .95, top, cz), V(cx + .95, top, cz)]
    faces = [(A[0], A[1], B[1], B[0]), (A[1], A[2], B[1], B[1]), (A[2], A[3], B[0], B[1]), (A[3], A[0], B[0], B[0])]
    for a, b, c, d in faces:
        n = np.cross(b - a, d - a); n /= np.linalg.norm(n)
        k = 8
        for i in range(k):
            t0, t1 = i / k, (i + 1) / k
            l0, r0, l1, r1 = a + (d - a) * t0, b + (c - b) * t0, a + (d - a) * t1, b + (c - b) * t1
            tone = slate * R.uniform(.86, 1.08)
            if i == k - 1: tone = slate * .9
            q = [l0 + n * .085, r0 + n * .085, r1 + n * .035, l1 + n * .035]
            u = lambda p: np.dot(p - a, (b - a) / np.linalg.norm(b - a)) / 2.2
            h.quad('shingle', q, tone, [(u(q[0]), t0 * 2), (u(q[1]), t0 * 2), (u(q[2]), t1 * 2), (u(q[3]), t1 * 2)])
            h.quad('shingle', [l0 - n * .02, r0 - n * .02, r0 + n * .085, l0 + n * .085], tone * .62, [(0, 0), (4, 0), (4, .06), (0, .06)])
        h.quad('wood', [d - n * .03, c - n * .03, b - n * .03, a - n * .03], DARK, [(0, 0), (1, 0), (1, 1), (0, 1)])
    for a, b in ((A[0], B[0]), (A[1], B[1]), (A[2], B[1]), (A[3], B[0]), (B[0], B[1])):
        h.tube([a + V(0, .12, 0), b + V(0, .08, 0)], [.085, .085], 6, ink('8d6a58'), 'metal')
    # Chimney.
    h.box(V(3.55, top - .1, cz - .2), (.62, 1.5, .62), ink('96705f'), 'brick')
    h.box(V(3.55, top + .68, cz - .2), (.78, .14, .78), ink('7f6659'), 'brick')
    h.tube([V(3.55, top + .7, cz - .2), V(3.55, top + 1.02, cz - .2)], [.17, .14], 8, IRON, 'metal')
    # Lifebuoy, lamp and a sign with an anchor.
    ts = [2 * math.pi * k / 16 for k in range(17)]
    for k in range(4):
        seg = [V(x1 + .16, y0 + 1.15 + math.sin(t) * .3, -5.5 + math.cos(t) * .3) for t in ts[k * 4:k * 4 + 5]]
        h.tube(seg, [.085] * 5, 7, ink('d8674a') if k % 2 else ink('f3e6cd'), 'metal', caps=False)
    h.beam(V(4.6, y0 + 1.75, z0 + .05), V(4.6, y0 + 1.75, z0 + .5), .06, .06, IRON, 'metal')
    lamp(h, V(4.6, y0 + 1.42, z0 + .46), .8)
    s = V(2.9, y1 + .62, z0 + .28)
    h.box(s, (1.9, .55, .09), ink('365a62'))
    for q, d in ((V(0, .3, 0), (2.05, .07, .14)), (V(0, -.3, 0), (2.05, .07, .14)), (V(-1, 0, 0), (.07, .6, .14)), (V(1, 0, 0), (.07, .6, .14))): h.box(s + q, d, COPPER, 'metal')
    gold = ink('e6b765')
    g = s + V(0, 0, .08)
    h.tube([g + V(0, .17, 0), g + V(0, -.19, 0)], [.028, .028], 5, gold, 'metal')
    h.tube([g + V(-.1, .09, 0), g + V(.1, .09, 0)], [.024, .024], 5, gold, 'metal')
    h.tube([g + V(math.cos(t) * .18, -.02 + math.sin(t) * .17, 0) for t in np.linspace(math.pi * 1.05, math.pi * 1.95, 7)], [.028] * 7, 5, gold, 'metal')
    for x in (-.65, .65): h.box(g + V(x, 0, 0), (.42, .05, .03), gold, 'metal')


def lamp(h, at, k=1.0):
    h.lathe(at, [(.0, -.17 * k), (.15 * k, -.17 * k), (.13 * k, -.11 * k)], 8, IRON, 'metal', soft=False)
    h.lathe(at, [(.1 * k, -.11 * k), (.115 * k, 0), (.1 * k, .13 * k)], 8, V(1, .80, .48), 'glow')
    h.lathe(at, [(.17 * k, .12 * k), (.05 * k, .25 * k), (0, .27 * k)], 8, IRON, 'metal', soft=False)
    for t in range(4):
        a = math.pi / 4 + t * math.pi / 2
        o = V(math.cos(a), 0, math.sin(a)) * .125 * k
        h.tube([at + o + V(0, -.12 * k, 0), at + o + V(0, .13 * k, 0)], [.014 * k] * 2, 4, IRON, 'metal')


# --- Crane and cargo -------------------------------------------------------
def build_crane():
    c = Part('Crane')
    z = -5.0
    tip, heel, mast = V(14.03 if GAME else 14.3, 2.8 if GAME else 2.95, z), V(10.2, DECK + .55, z), V(9.55, 5.05, z)
    for d in (-.75, .75):
        c.beam(V(8.6, DECK + .16, z + d), V(11.2, DECK + .16, z + d), .26, .24, DARK)
        c.beam(V(9.0, DECK + .2, z + d), V(9.55, 4.95, z + d * .16), .2, .24, OLD)
        c.beam(V(10.95, DECK + .2, z + d), V(9.65, 4.7, z + d * .16), .18, .2, OLD)
    for x in (8.75, 11.0): c.beam(V(x, DECK + .18, z - .95), V(x, DECK + .18, z + .95), .24, .22, DARK)
    for t in (.33, .62): c.beam(V(9.0 + .55 * t, 1.25 + 3.7 * t, z - .75 * (1 - t * .84)), V(9.0 + .55 * t, 1.25 + 3.7 * t, z + .75 * (1 - t * .84)), .13, .13, DARK)
    # Lattice boom from the mast to the pulley.
    a, b = V(9.55, 4.35, z), tip + V(-.1, .18, 0)
    along = (b - a) / np.linalg.norm(b - a)
    up = V(-along[1], along[0], 0)
    wide = lambda t: .30 - .17 * t
    P = lambda t, s, u: a + (b - a) * t + V(0, 0, s * wide(t) * .75) + up * u * wide(t)
    for s in (-1, 1):
        for u in (-1, 1): c.beam(P(0, s, u), P(1, s, u), .085, .085, OLD * .95)
    n = 8
    for k in range(n):
        t, m = k / n, (k + 1) / n
        for s in (-1, 1): c.beam(P(t, s, -1 if k % 2 else 1), P(m, s, 1 if k % 2 else -1), .05, .05, DARK)
        c.beam(P(t, -1, 1), P(t, 1, 1), .05, .05, DARK)
        c.beam(P(t, -1, -1), P(t, 1, -1), .05, .05, DARK)
    # Iron mast head, stays and the running rope.
    c.box(mast + V(0, -.05, 0), (.42, .3, .5), IRON, 'metal')
    wheel(c, mast + V(.05, .22, 0), .24)
    wheel(c, tip + V(0, .0, 0), .27)
    c.box(tip + V(-.16, .02, .13), (.62, .16, .05), IRON, 'metal'); c.box(tip + V(-.16, .02, -.13), (.62, .16, .05), IRON, 'metal')
    for d in (-.12, .12): c.tube([mast + V(.05, .42, d), tip + V(-.55, .42, d)], [.026, .026], 5, IRON, 'metal')
    c.tube([mast + V(-.1, .42, 0), V(7.95, DECK + .25, z)], [.03, .03], 5, IRON, 'metal')
    c.box(V(7.95, DECK + .14, z), (.36, .16, .36), IRON, 'metal')
    # Winch with a drum of rope and a crank.
    w = V(10.15, DECK + .75, z)
    for d in (-.48, .48): c.box(w + V(0, -.18, d), (.5, .95, .1), IRON, 'metal', taper=.6)
    c.tube([w + V(0, 0, -.44), w + V(0, 0, .44)], [.2, .2], 12, OLD)
    for k in range(9): c.tube([w + V(0, 0, -.36 + k * .09), w + V(0, 0, -.28 + k * .09)], [.265, .265], 12, ROPE * (.92 if k % 2 else 1.03), soft=True)
    for d in (-.42, .42): c.tube([w + V(0, 0, d - .03), w + V(0, 0, d + .03)], [.36, .36], 14, COPPER, 'metal')
    c.tube([w + V(0, 0, .5), w + V(0, 0, .68), w + V(.28, .26, .68), w + V(.28, .26, .95)], [.035] * 4, 6, IRON, 'metal')
    c.tube([w + V(-.1, .26, 0), mast + V(-.18, .22, 0)], [.03, .03], 5, ROPE)
    if not GAME: c.tube([tip + V(.27, 0, 0), tip + V(.27, -.55, 0)], [.03, .03], 5, ROPE)
    if GAME: return
    # A small hook. The magnet is a separate model of the game.
    q = tip + V(.27, -.62, 0)
    c.tube([q + V(0, .1, 0), q + V(0, -.05, 0)], [.07, .07], 7, COPPER, 'metal')
    c.tube([q + V(math.sin(t) * .1, -.15 + math.cos(t) * .1, 0) for t in np.linspace(0, 4.2, 9)], [.03] * 9, 6, IRON, 'metal')


def wheel(c, at, r):
    c.tube([at - V(0, 0, .07), at - V(0, 0, .03), at + V(0, 0, .03), at + V(0, 0, .07)], [r, r * .8, r * .8, r], 14, COPPER, 'metal', soft=False)
    c.tube([at - V(0, 0, .17), at + V(0, 0, .17)], [.055, .055], 7, IRON, 'metal')


def barrel(p, at, r=.34, tall=.85, lying=False, color=OAK, tint=None):
    rows = [(0, .82), (.16, .93), (.5, 1.0), (.84, .93), (1, .82)]
    d = V(1, 0, 0) if lying else V(0, 1, 0)
    p.tube([at + d * tall * t for t, _ in rows], [r * k for _, k in rows], 11, color, 'wood', tint=tint)
    for t, k in ((.12, .925), (.32, .985), (.68, .985), (.88, .925)):
        p.tube([at + d * tall * (t - .025), at + d * tall * (t + .025)], [r * k * 1.035] * 2, 11, IRON if color is OAK else RUST, 'metal', caps=False, tint=tint)


def crate(p, at, s, turn=0.0, color=PALE, tint=None):
    ax = np.array([[math.cos(turn), 0, math.sin(turn)], [0, 1, 0], [-math.sin(turn), 0, math.cos(turn)]])
    at = at + V(0, s / 2, 0)
    if tint: color = tint(at, color)
    p.box(at, (s * .9, s * .9, s * .9), color * .72, axes=ax)
    for a in range(3):
        o = [i for i in range(3) if i != a]
        for i in (-1, 1):
            for j in (-1, 1):
                size = [.1 * s + .03] * 3; size[a] = s
                p.box(at + ax[o[0]] * i * s * .45 + ax[o[1]] * j * s * .45, size, color, axes=ax)
    for s2 in (1, -1): p.beam(at + ax[2] * s * .47 * s2 + ax[0] * -s * .38 + ax[1] * -s * .38, at + ax[2] * s * .47 * s2 + ax[0] * s * .38 + ax[1] * s * .38, .04, .09, color, up=(0, 0, 1))


def coil(p, at, r):
    pts = [at + V(math.cos(t) * (r - .03 * (t // 6.28)), .05 + t * .012, math.sin(t) * (r - .03 * (t // 6.28))) for t in np.linspace(0, 6.283 * 4, 49)]
    p.tube(pts, [.045] * len(pts), 5, ROPE)


def build_cargo():
    p = Part('PierCargo')
    d = DECK + .06
    barrel(p, V(6.0, d, -8.9)); barrel(p, V(6.75, d, -9.3)); barrel(p, V(6.55, d, -8.35), .3, .72)
    crate(p, V(7.7, d, -9.2), .95, .15); crate(p, V(8.75, d, -9.35), .8, -.2); crate(p, V(7.95, d + .97, -9.2), .62, .5, OAK)
    barrel(p, V(11.9, d + .36, -9.0), .36, .95, True, OLD)
    coil(p, V(12.6, d, -4.2), .38); coil(p, V(7.1, d, -4.1), .32)
    for x in (12.9, 7.7, .5):
        q = V(x, d, Z0 + .02)
        p.tube([q, q + V(0, .34, 0)], [.13, .11], 9, IRON, 'metal'); p.tube([q + V(0, .34, 0), q + V(0, .46, 0)], [.2, .17], 9, IRON, 'metal')
    # Lamp post at the end of the pier.
    q = V(12.7, d, -9.8)
    p.tube([q, q + V(0, 2.5, 0)], [.085, .06], 8, IRON, 'metal')
    p.tube([q + V(0, 2.45, 0), q + V(.18, 2.72, 0), q + V(.45, 2.72, 0), q + V(.5, 2.56, 0)], [.035] * 4, 6, IRON, 'metal')
    lamp(p, q + V(.5, 2.28, 0), 1.25)
    # Net hung over a drying rack.
    for x in (8.9, 11.1): p.beam(V(x, d, -9.95), V(x, d + 1.7, -9.95), .1, .1, OLD)
    p.beam(V(8.8, d + 1.7, -9.95), V(11.2, d + 1.7, -9.95), .09, .09, OLD)
    f = lambda i, k: V(9.0 + i * .2, d + 1.68 - k * .2 - .1 * math.sin(i * 1.1) * k / 6, -9.95 + .05 + .05 * k * (.8 + .4 * math.sin(i * .9)))
    for i in range(11):
        for k in range(6):
            if i < 10: p.tube([f(i, k), f(i + 1, k + 1)], [.012] * 2, 3, ink('b9a98a'), caps=False)
            if i > 0: p.tube([f(i, k), f(i - 1, k + 1)], [.012] * 2, 3, ink('b9a98a'), caps=False)
    for i in range(0, 11, 2): p.rock(f(i, 6), (.07, .07, .07), ink('d8674a'), rough=.05)
    # Fish box and bucket.
    p.box(V(5.9, d + .16, -4.0), (.95, .3, .6), ink('5f8f8c')); p.box(V(5.9, d + .3, -4.0), (.83, .05, .48), ink('dfe9e4'), 'ground')
    for k in range(5): p.tube([V(5.6 + k * .14, d + .35, -4.2), V(5.64 + k * .14, d + .38, -4.0), V(5.6 + k * .15, d + .35, -3.82)], [.02, .055, .015], 6, ink('8fb4b8'), 'metal')
    p.tube([V(11.6, d, -3.7), V(11.6, d + .34, -3.7)], [.14, .19], 10, ink('8fa3a5'), 'metal')


def hull(p, at, length, turn, roll, color, inside, tint=None, holes=()):
    """Clinker rowing boat; `holes` are missing planks (row, segment)."""
    ca, sa, cr, sr = math.cos(turn), math.sin(turn), math.cos(roll), math.sin(roll)

    def w(x, y, z):
        y, z = y * cr - z * sr, y * sr + z * cr
        return at + V(x * ca + z * sa, y, -x * sa + z * ca)
    n, rows, beam = 12, 5, length * .19

    def rib(u, v):
        x = (u - .5) * length
        fat = max(0.0, 1 - abs(u * 2 - 1) ** 2.4) ** .75
        a = v * math.pi / 2
        return x + (u - .5) * v * .35, .18 * length * (v ** 1.6) + .05 * length * abs(u * 2 - 1) ** 2.6, beam * fat * math.sin(a) ** .7
    col = lambda q, c: tint(q, c) if tint else c
    for s in (-1, 1):
        for r in range(rows):
            shade = color * R.uniform(.88, 1.08)
            for k in range(n):
                if (r, k, s) in holes: continue
                pts = [rib(k / n, r / rows), rib((k + 1) / n, r / rows), rib((k + 1) / n, (r + 1) / rows), rib(k / n, (r + 1) / rows)]
                out = [w(x, y, z * s + s * (.045 if i > 1 else .015)) for i, (x, y, z) in enumerate(pts)]
                inn = [w(x, y + .02, z * s - s * .03) for x, y, z in pts]
                uv = [(k / 3, r / 6), ((k + 1) / 3, r / 6), ((k + 1) / 3, (r + 1) / 6), (k / 3, (r + 1) / 6)]
                o = (0, 1, 2, 3) if s > 0 else (1, 0, 3, 2)
                p.quad('leafwood', [out[i] for i in o], [col(out[i], shade) for i in o], [uv[i] for i in o])
                o = o[::-1]
                p.quad('leafwood', [inn[i] for i in o], [col(inn[i], inside) for i in o], [uv[i] for i in o])
        rim = [w(*(lambda q: (q[0], q[1], q[2] * s))(rib(k / n, 1))) for k in range(n + 1)]
        p.tube(rim, [.05 * length / 4] * (n + 1), 6, inside * 1.12, tint=tint)
    for u in (.3, .52, .74):
        x, y, z = rib(u, .72)
        a, b = w(x, y, -z), w(x, y, z)
        d = V(ca, 0, -sa) * .13
        p.quad('leafwood', [a - d, a + d, b + d, b - d], [col(q, inside * 1.1) for q in (a, a, b, b)], [(0, 0), (0, .1), (.5, .1), (.5, 0)])
    return w


MATS['leafwood'] = dict(tex='wood', two=True)


def build_boats():
    b = Part('PierBoat')
    w = hull(b, V(16.6, -.32, -9.0), 4.0, .12, 0, ink('4f8583'), ink('c69a68'))
    b.beam(w(-.9, .72, .7), w(1.5, .86, .35), .06, .06, PALE); b.beam(w(1.3, .87, .35), w(1.9, .9, .3), .2, .04, PALE)
    a, e = V(12.9, DECK + .35, Z0 + .02), w(-2, .9, 0)
    q = V(13.4, DECK + .2, -8.0)
    b.tube([q + (e - q) * k / 8 - V(0, math.sin(math.pi * k / 8) * .35, 0) for k in range(9)], [.03] * 9, 5, ROPE)
    b = Part('Boats')
    # A boat pulled up on the beach and a sail far out, near the bay mouth.
    z = next(q for q in np.arange(-44, -80, -.3) if height(21.5, q) > .45)
    hull(b, V(21.5, .5, z), 3.6, .9, .28, ink('b4553f'), ink('c69a68'))
    if GAME: b.base, b.scale = V(66.0, 0, -66.0), .7
    s = V(66.0, -.25, -66.0)
    hull(b, s, 5.0, .35, 0, ink('efe3c8'), ink('a8764f'))
    ca, sa = math.cos(.35), math.sin(.35)
    m = s + V(.3 * ca, 0, -.3 * sa)
    b.tube([m + V(0, .3, 0), m + V(0, 6.4, 0)], [.07, .04], 6, OLD)
    b.beam(m + V(0, 1.4, 0), m + V(-2.3 * ca, 1.35, 2.3 * sa), .07, .07, OLD)
    cl = ink('f6e6c6')
    f = lambda u, v: m + V(-ca * 2.2 * u * (1 - v), 1.5 + 4.6 * v, sa * 2.2 * u * (1 - v)) + V(sa, 0, ca) * .35 * math.sin(math.pi * u) * (1 - v)
    g = lambda u, v: m + V(ca * 1.9 * u * (1 - v), 1.0 + 4.6 * v, -sa * 1.9 * u * (1 - v)) + V(sa, 0, ca) * .3 * math.sin(math.pi * u) * (1 - v)
    for h, c in ((f, cl), (g, ink('dd7f5f'))):
        for i in range(4):
            for j in range(6):
                b.quad('leaf', [h(i / 4, j / 6), h((i + 1) / 4, j / 6), h((i + 1) / 4, (j + 1) / 6), h(i / 4, (j + 1) / 6)], c * (.95 + .05 * (j % 2)), [(i / 4, j / 6), ((i + 1) / 4, j / 6), ((i + 1) / 4, (j + 1) / 6), (i / 4, (j + 1) / 6)])


# --- Shore -----------------------------------------------------------------
def hut(p, x, z, w, d, tall, turn, wall, roof):
    if GAME: p.base, p.scale = V(x, height(x, z), z), .72
    y = min(height(x + a, z + b) for a in (-w / 2, w / 2) for b in (-d / 2, d / 2)) - .1
    base = height(x, z) + .15
    ax = np.array([[math.cos(turn), 0, math.sin(turn)], [0, 1, 0], [-math.sin(turn), 0, math.cos(turn)]])
    q = lambda a, b, c: V(x, base, z) + ax[0] * a + ax[1] * b + ax[2] * c
    p.box(q(0, (y - base) / 2, 0), (w + .2, base - y + .2, d + .2), ink('8a7f76'), 'brick', ax)
    p.box(q(0, tall / 2, 0), (w, tall, d), wall, 'wood', ax)
    top = tall + d * .42
    for s in (-1, 1):
        a, b, c, e = q(-w / 2 - .25, tall - .18, s * (d / 2 + .3)), q(w / 2 + .25, tall - .18, s * (d / 2 + .3)), q(w / 2 + .25, top, 0), q(-w / 2 - .25, top, 0)
        o = [a, b, c, e] if s > 0 else [b, a, e, c]
        p.quad('shingle', o, roof, [(0, 0), (w / 2.2, 0), (w / 2.2, 1.2), (0, 1.2)])
        p.quad('wood', [v - V(0, .1, 0) for v in o[::-1]], DARK, [(0, 0), (1, 0), (1, 1), (0, 1)])
        t = [q(s * w / 2, tall, d / 2 * s), q(s * w / 2, tall, -d / 2 * s), q(s * w / 2, top - .05, 0)]
        p.tri('wood', t, [wall * .94] * 3, [(0, 0), (1, 0), (.5, .6)])
        p.box(q(s * w * .27, tall * .55, d / 2 + .02), (.55, .6, .06), V(1, .78, .45), 'glow', ax, vary=0)
        for i in (-1, 1):
            p.box(q(s * w * .27 + i * .3, tall * .55, d / 2 + .05), (.08, .74, .08), PALE, 'wood', ax)
            p.box(q(s * w * .27, tall * .55 + i * .34, d / 2 + .05), (.68, .08, .08), PALE, 'wood', ax)
    p.box(q(0, .8, d / 2 + .02), (.75, 1.6, .08), ink('4d6d70'), 'wood', ax)
    p.box(q(w * .28, top - .1, -d * .12), (.45, 1.1, .45), ink('96705f'), 'brick', ax)


def pine(p, x, z, s):
    y = height(x, z)
    if GAME: s *= .66
    p.tube([V(x, y - .3, z), V(x + .05 * s, y + 1.1 * s, z)], [.16 * s, .11 * s], 6, DARK)
    lean = R.uniform(-.08, .08)
    green = blend(ink('3f6455'), ink('5f7a4e'), R.random())
    for k in range(4):
        r, a, b = (1.15 - k * .24) * s, (.7 + k * .72) * s, (1.85 + k * .72) * s
        n, off = 9, R.random()
        tip = V(x + lean * b, y + b, z)
        ringp = []
        for i in range(n):
            t = 2 * math.pi * (i + off) / n
            q = r * (1.0 if i % 2 else .74) * R.uniform(.92, 1.08)
            ringp.append(V(x + lean * a + math.cos(t) * q, y + a - (.16 * s if i % 2 else 0), z - math.sin(t) * q))
        for i in range(n):
            u, v = ringp[i], ringp[(i + 1) % n]
            c = green * (.82 + .09 * k)
            p.tri('leaf', [u, v, tip], [c * .8, c * .8, c * 1.18], [(i / n, 0), ((i + 1) / n, 0), (.5, .5)])


def build_shore():
    s = Part('ShoreHouses')
    hut(s, 9.0, -38.5, 4.2, 3.0, 2.2, .1, ink('b07a58'), ink('7a5a5e'))
    hut(s, 15.6, -46.0, 3.6, 2.8, 2.0, -.25, ink('7fa09a'), ink('8b5f50'))
    hut(s, 5.0, -48.5, 4.6, 3.2, 2.3, .2, ink('d2b48a'), ink('6f8a8c'))
    hut(s, 88.6, -62.0, 4.0, 3.0, 2.1, -.5, ink('b98a6a'), ink('7a6a78'))
    t = Part('Trees')
    r = random.Random(5)
    homes = [(9, -38.5), (15.6, -46), (5, -48.5), (88.6, -62), (2.2, -25)]
    placed = []
    for _ in range(6000 if GAME else 1500):
        if len(placed) >= (190 if GAME else 92): break
        x, z = r.uniform(LEFT + 1.5, RIGHT - 1.5), -r.uniform(24, DEEP - 1.5)
        y = height(x, z)
        if y < (1.45 if GAME else 1.7) or math.hypot(x - ISLE[0], z - ISLE[2]) < 14: continue
        if abs(height(x + .8, z) - y) > 1.0 or any(math.hypot(x - a, z - b) < 4 for a, b in homes) or any(math.hypot(x - a, z - b) < 1.7 for a, b in placed): continue
        if noise(x * .12 + 60, z * .12) < -.25: continue
        placed.append((x, z)); pine(t, x, z, r.uniform(.8, 1.35))
    k = Part('ShoreRocks')
    n = 0
    while n < 70:
        x, z = R.uniform(LEFT + 1, RIGHT - 1), -R.uniform(20, DEEP - 1)
        y = height(x, z)
        if not -.7 < y < 1.3 or (abs(x - 2.2) < 2 and z > -27): continue
        a = R.uniform(.25, .95); n += 1
        k.rock(V(x, y, z), (a, a * .7, a * .85), ink('8d8078'), drown)


def build_lighthouse():
    h = Part('Lighthouse')
    x, z = ISLE[0], ISLE[2]
    y = height(x, z) - .15
    if GAME: h.base, h.scale = V(x, y, z), .66
    white, red = ink('f3e4c8'), ink('b9604a')
    at = V(x, y, z)
    h.lathe(at, [(2.1, -.8), (2.0, .45), (1.75, .6)], 16, ink('8d8078'), 'brick', soft=False)
    h.lathe(at, [(1.75, .6), (0, .62)], 16, ink('a09488'), 'brick', soft=False)
    prof = [(1.38, .6), (1.27, 1.9), (1.17, 3.2), (1.08, 4.5), (1.0, 5.8), (.94, 7.0)]
    h.lathe(at, prof, 18, None, 'brick', stripes=[white, red, white, red, white])
    h.lathe(at, [(.94, 7.0), (1.3, 7.25), (1.34, 7.4)], 18, ink('8d8078'), 'brick')
    h.lathe(at, [(1.34, 7.4), (0, 7.41)], 18, OLD, 'wood', soft=False)
    for k in range(12):
        t = 2 * math.pi * k / 12
        o = V(math.cos(t), 0, math.sin(t)) * 1.24
        h.tube([at + o + V(0, 7.4, 0), at + o + V(0, 8.0, 0)], [.03, .03], 5, IRON, 'metal')
    for v in (7.72, 8.0): h.tube([at + V(math.cos(t) * 1.24, v, math.sin(t) * 1.24) for t in np.linspace(0, 2 * math.pi, 19)], [.03] * 19, 5, IRON, 'metal', caps=False)
    h.lathe(at, [(.72, 7.4), (.72, 7.75)], 12, red, 'metal', soft=False)
    h.lathe(at, [(.62, 7.75), (.62, 8.75)], 12, V(1, .86, .56), 'glow')
    for k in range(8):
        t = 2 * math.pi * k / 8
        o = V(math.cos(t), 0, math.sin(t)) * .69
        h.tube([at + o + V(0, 7.7, 0), at + o + V(0, 8.8, 0)], [.035, .035], 5, IRON, 'metal')
    h.lathe(at, [(.95, 8.72), (.62, 9.15), (.2, 9.5), (0, 9.55)], 14, ink('4d6d70'), 'metal')
    h.lathe(at + V(0, 9.55, 0), [(.13, -.05), (.13, .12), (0, .22)], 8, COPPER, 'metal')
    h.tube([at + V(0, 9.7, 0), at + V(0, 10.4, 0)], [.025, .015], 5, IRON, 'metal')
    h.box(at + V(0, 1.35, 1.33), (.72, 1.5, .16), ink('4d6d70')); h.box(at + V(0, 2.16, 1.36), (.95, .13, .26), PALE)
    for v, r in ((3.7, 1.14), (5.9, 1.0)): h.box(at + V(0, v, r), (.36, .55, .1), V(1, .78, .45), 'glow', vary=0); h.box(at + V(0, v - .33, r + .04), (.52, .08, .18), PALE)
    # Keeper's house, steps and a landing.
    hut(h, x + 3.3, z - .2, 2.4, 2.0, 1.5, 0, white, ink('8b5f50'))
    h.scale = 1.0
    if GAME: return
    for k in range(9):
        t = k / 8
        q = V(x - .6 - 1.4 * t, 0, z + 2.0 + 3.6 * t)
        q[1] = max(height(q[0], q[2]) + .08, .28)
        h.box(q, (1.1, .22, .5), ink('b3a594'), 'brick')
    e = V(x - 2.2, .32, z + 5.9)
    for k in range(9): h.box(e + V(0, 0, k * .33), (1.3, .09, .29), blend(OAK, PALE, R.random()))
    for a in (-.6, .6):
        for b in (.4, 2.6):
            low = height(e[0] + a, e[2] + b) - .5
            h.tube([e + V(a, .5, b), V(e[0] + a, -.4, e[2] + b), V(e[0] + a, low, e[2] + b)], [.09] * 3, 7, OLD, tint=drown)


# --- Under water -----------------------------------------------------------
def build_reef():
    kelp, coral, rocks, wreck = Part('Seaweed'), Part('Corals'), Part('SeabedRocks'), Part('SunkenThings')

    def weed(x, z, tall, blades):
        y = height(x, z)
        for _ in range(blades):
            a, ph = R.uniform(0, 6.28), R.uniform(0, 6.28)
            q = V(x + R.uniform(-.45, .45), y - .15, z + R.uniform(-.35, .35))
            d = V(math.cos(a), 0, math.sin(a))
            h, w0 = tall * R.uniform(.6, 1.1), R.uniform(.09, .15)
            c = blend(ink('6fae86'), ink('4f8f7c'), R.random()) * 1.12
            n = 7
            mid = [q + V(0, h * k / n, 0) + V(math.sin(ph + k * .85) * .26, 0, math.cos(ph + k * .7) * .16) * (k / n) for k in range(n + 1)]
            for k in range(n):
                f = lambda i: w0 * (1 - (i / n) ** 2.2) + .012
                p = [mid[k] - d * f(k), mid[k] + d * f(k), mid[k + 1] + d * f(k + 1), mid[k + 1] - d * f(k + 1)]
                kelp.quad('leaf', p, [drown(v, c * (.72 + .5 * i / n)) for v, i in zip(p, (k, k, k + 1, k + 1))], [(0, k / n), (.1, k / n), (.1, (k + 1) / n), (0, (k + 1) / n)])

    def fan(x, z, size, color):
        """Branching coral, like the painted ones on the ridges."""
        def grow(at, d, l, r, level):
            e = at + d * l
            m = (at + e) / 2 + V(R.uniform(-.05, .05), 0, R.uniform(-.05, .05)) * l
            coral.tube([at, m, e], [r, r * .85, r * (.66 if level < 3 else .9)], 4, color * (1 + .12 * level), 'ground', caps=level > 2, tint=drown)
            if level == 3: return
            for s in ((-1, 1) if level else (-1, 0, 1)):
                t = s * R.uniform(.38, .62) + R.uniform(-.1, .1)
                u = V(d[0] * math.cos(t) + d[1] * math.sin(t), d[1] * math.cos(t) - d[0] * math.sin(t), d[2] + R.uniform(-.25, .25))
                grow(e, u / np.linalg.norm(u), l * R.uniform(.66, .82), r * .66, level + 1)
        grow(V(x, height(x, z) - .15, z), V(0, 1, 0), size * .42, size * .055, 0)

    def tubes(x, z, size, color):
        y = height(x, z)
        for _ in range(R.randint(4, 6)):
            q = V(x + R.uniform(-.4, .4) * size, y - .15, z + R.uniform(-.4, .4) * size)
            h, r = size * R.uniform(.5, 1.2), size * R.uniform(.09, .14)
            o = V(R.uniform(-.2, .2), 0, R.uniform(-.2, .2)) * h
            coral.tube([q, q + o * .4 + V(0, h * .6, 0), q + o + V(0, h, 0)], [r * .75, r * .9, r * 1.25], 8, color, 'ground', tint=drown)
            coral.tube([q + o + V(0, h * .995, 0), q + o + V(0, h * 1.01, 0)], [r * .9, r * .9], 8, color * .45, 'ground', tint=drown)

    def brain(x, z, size, color):
        coral.rock(V(x, height(x, z) + size * .2, z), (size, size * .75, size), color, drown, .07)
    lilac, rose, sand, orange = map(ink, ('b792c9', 'dd8f94', 'd9c58c', 'ec8a62'))
    def ridge(lo, hi):
        # In the game the front row grows right on the edge of the bed.
        if GAME and lo < 1: return R.uniform(-1, WIDE + 1), R.uniform(-.7, 1.6)
        side = hi * .7 if GAME else -1.5
        return R.uniform(-side, WIDE + side), -R.uniform(lo, hi)
    
    for _ in range(46):
        x, z = ridge(.5, 3.2); 
        if height(x, z) < -4: weed(x, z, R.uniform(1.4, 3.2), R.randint(4, 7))
    for _ in range(46):
        x, z = ridge(8, 28)
        if height(x, z) < -3: weed(x, z, R.uniform(1.2, 2.8), R.randint(3, 6))
    for lo, hi, n in ((.7, 3, 11), (8, 12, 17), (16, 20, 17), (25, 29, 10)):
        for _ in range(n):
            x, z = ridge(lo, hi)
            if height(x, z) > -3.5: continue
            k = R.random()
            if k < .52: fan(x, z, R.uniform(1.5, 2.8), R.choice((lilac, lilac, sand, rose, orange)))
            elif k < .78: tubes(x, z, R.uniform(.9, 1.6), R.choice((lilac, orange, sand)))
            else: brain(x, z, R.uniform(.45, .9), R.choice((rose, orange, sand)))
    n = 0
    while n < 150:
        x, z = ridge(1.5 if GAME and n > 34 else .6, 34)
        y = height(x, z)
        if y > -1.5: continue
        a = R.uniform(.2, .8) * (1.7 if R.random() < .12 else 1); n += 1
        rocks.rock(V(x, y + a * .1, z), (a, a * .62, a * .8), ink('8fa09a'), drown)
    # Lobster cage where the painting has one.
    cz = .2 if GAME else -2.2
    c0 = V(43.4, height(43.4, cz) + .05, cz)
    iron = ink('b4b8a4')
    X, Y, Z = 1.5, 2.1, 1.1
    for i in range(6):
        t = -X + 2 * X * i / 5
        for s in (-Z, Z): wreck.tube([c0 + V(t, 0, s), c0 + V(t, Y, s)], [.05] * 2, 5, iron, 'metal', tint=drown)
        wreck.tube([c0 + V(t, Y, -Z), c0 + V(t, Y, Z)], [.05] * 2, 5, iron, 'metal', tint=drown)
    for y in (.05, Y / 2, Y):
        for s in (-Z, Z): wreck.tube([c0 + V(-X, y, s), c0 + V(X, y, s)], [.055] * 2, 5, iron, 'metal', tint=drown)
        for s in (-X, 0, X): wreck.tube([c0 + V(s, y, -Z), c0 + V(s, y, Z)], [.055] * 2, 5, iron, 'metal', tint=drown)
    # Sunken rowing boat in the hollow, an anchor with its chain, lost cargo.
    y = height(75.5, -9.5)
    hull(wreck, V(75.5, y + .35, -9.5), 6.2, .25, .32, ink('b09a68'), ink('8f7a55'), drown, {(3, 3, 1), (3, 4, 1), (2, 4, 1), (4, 7, 1), (1, 8, 1), (3, 9, -1)})
    q = V(57.5, height(57.5, -5) + .3, -5)
    k = V(.45, .89, 0)
    s = V(.89, -.45, 0)
    wreck.tube([q, q + k * 2.6], [.13, .11], 7, RUST, 'metal', tint=drown)
    wreck.tube([q + k * 2.25 - s * .7, q + k * 2.25 + s * .7], [.09, .09], 6, RUST, 'metal', tint=drown)
    wreck.tube([q + k * (.95 - math.sin(t) * .95) + s * math.cos(t) * 1.15 for t in np.linspace(.12, math.pi - .12, 11)], [.03, .1, .13, .14, .15, .15, .15, .14, .13, .1, .03], 7, RUST, 'metal', tint=drown)
    ts = np.linspace(0, 2 * math.pi, 11)
    wreck.tube([q + k * (2.8 + .22 * math.sin(t)) + s * .22 * math.cos(t) for t in ts], [.05] * 11, 5, RUST, 'metal', caps=False, tint=drown)
    for i in range(15):
        x, z = 59.0 + i * .34, -5.1 - .35 * math.sin(i * .5)
        o = V(x, height(x, z) + .16, z)
        f = V(0, 1, 0) if i % 2 else V(0, 0, 1)
        wreck.tube([o + V(.24, 0, 0) * math.cos(t) + f * .12 * math.sin(t) for t in ts], [.042] * 11, 4, RUST, 'metal', caps=False, tint=drown)
    for x, z, lie in ((27.5, -9.6, True), (29.2, -10.4, False), (62.0, -17.8, True)): barrel(wreck, V(x, height(x, z) + (.4 if lie else -.05), z), .5, 1.25, lie, RUST, drown)
    for x, z in ((31.0, -9.8), (66.5, -12.6 if GAME else -2.6)): crate(wreck, V(x, height(x, z) - .15, z), 1.2, R.random(), PALE, drown)


# --- GLB -------------------------------------------------------------------
def write(scene_name='BrasswaterBay', shared_tiles=None):
    J = dict(asset=dict(version='2.0', generator='build_bay.py'), scene=0, scenes=[dict(name=scene_name, nodes=[0])],
             nodes=[dict(name=scene_name, children=[])], meshes=[], materials=[], textures=[], images=[],
             samplers=[dict(magFilter=9728, minFilter=9986, wrapS=10497, wrapT=10497)], accessors=[], bufferViews=[])
    blob = bytearray()

    def view(data, target=None):
        while len(blob) % 4: blob.append(0)
        J['bufferViews'].append(dict(buffer=0, byteOffset=len(blob), byteLength=len(data), **({'target': target} if target else {})))
        blob.extend(data)
        return len(J['bufferViews']) - 1

    def acc(a, kind, comp, target, norm=False, box=False):
        d = dict(bufferView=view(a.tobytes(), target), componentType=comp, count=len(a), type=kind)
        if norm: d['normalized'] = True
        if box: d['min'], d['max'] = a.min(0).tolist(), a.max(0).tolist()
        J['accessors'].append(d)
        return len(J['accessors']) - 1
    tex, level = {}, {}
    for name, fn in TILES.items():
        im = tile(fn)
        level[name] = float((((np.asarray(im)[..., 0] / 255 + .055) / 1.055) ** 2.4).mean())
        if shared_tiles:
            J['images'].append(dict(name=name, uri=f'{shared_tiles}_{name}.png'))
        else:
            f = io.BytesIO(); im.save(f, 'PNG')
            J['images'].append(dict(name=name, mimeType='image/png', bufferView=view(f.getvalue())))
        J['textures'].append(dict(sampler=0, source=len(J['images']) - 1)); tex[name] = len(J['textures']) - 1
    ids = {}
    for name, m in MATS.items():
        d = dict(name=name, pbrMetallicRoughness=dict(metallicFactor=m.get('metal', 0.0), roughnessFactor=m.get('rough', .92)))
        if 'tex' in m: d['pbrMetallicRoughness']['baseColorTexture'] = dict(index=tex[m['tex']])
        if 'glow' in m: d['emissiveFactor'] = list(m['glow'])
        if m.get('two'): d['doubleSided'] = True
        if m.get('blend'): d['alphaMode'] = 'BLEND'
        ids[name] = len(J['materials']); J['materials'].append(d)
    total = 0
    for name, part in PARTS.items():
        if not part.f: continue
        prims = []
        for mat, (p, n, uv, c) in part.f.items():
            p, n, uv = np.array(p, np.float32), np.array(n, np.float32), np.array(uv, np.float32)
            n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-9
            c = np.clip(np.array([np.append(k, 1.0) if len(k) == 3 else k for k in c]), 0, 1)
            # Dusk colours: a little less saturated than the raw palette.
            c[:, :3] += (c[:, :3].mean(1, keepdims=True) - c[:, :3]) * .20
            c[:, :3] = np.where(c[:, :3] <= .04045, c[:, :3] / 12.92, ((c[:, :3] + .055) / 1.055) ** 2.4)
            if 'tex' in MATS[mat]: c[:, :3] = np.minimum(1, c[:, :3] / level[MATS[mat]['tex']] * .88)
            c = np.round(c * 65535).astype(np.uint16)
            # Shared corners are stored once.
            key = np.concatenate([np.round(p * 2048), np.round(n * 100), np.round(uv * 512), c], 1).astype(np.int64)
            _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
            idx = inv.reshape(-1).astype(np.uint32)
            total += len(idx) // 3
            prims.append(dict(material=ids[mat], indices=acc(idx, 'SCALAR', 5125, 34963), attributes=dict(
                POSITION=acc(p[first], 'VEC3', 5126, 34962, box=True), NORMAL=acc(n[first], 'VEC3', 5126, 34962),
                TEXCOORD_0=acc(uv[first], 'VEC2', 5126, 34962), COLOR_0=acc(c[first], 'VEC4', 5123, 34962, True))))
        J['meshes'].append(dict(name=name, primitives=prims))
        J['nodes'].append(dict(name=name, mesh=len(J['meshes']) - 1))
        J['nodes'][0]['children'].append(len(J['nodes']) - 1)
        print(f'{name:16}', sum(len(v[0]) // 3 for v in part.f.values()))
    if scene_name == 'BrasswaterBay':
        for name, at in (('PulleyAnchor', (14.3, 2.8, NEAR - 5.0)), ('MagnetHome', (14.3, 1.1, NEAR - 5.0)), ('LighthouseLamp', (ISLE[0], height(ISLE[0], ISLE[2]) + 8.1, ISLE[2]))):
            J['nodes'].append(dict(name=name, translation=[float(v) for v in at])); J['nodes'][0]['children'].append(len(J['nodes']) - 1)
    while len(blob) % 4: blob.append(0)
    J['buffers'] = [dict(byteLength=len(blob))]
    text = json.dumps(J, separators=(',', ':')).encode()
    text += b' ' * (-len(text) % 4)
    with open(OUT, 'wb') as f:
        f.write(struct.pack('<4sII', b'glTF', 2, 28 + len(text) + len(blob)))
        f.write(struct.pack('<I4s', len(text), b'JSON') + text + struct.pack('<I4s', len(blob), b'BIN\0') + blob)
    print('triangles', total, 'size %.1f MB' % (OUT.stat().st_size / 1e6))


if __name__ == '__main__':
    build_water(build_terrain())
    build_pier(); build_house(); build_crane(); build_cargo(); build_boats()
    build_shore(); build_lighthouse(); build_reef()
    write()
