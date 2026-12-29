"""Art of Ironjaw, the Wreckwater boss.

Usage: python tools/ironjaw_art.py   (needs numpy and Pillow)
Writes art/scene/wreckwater-ironjaw.png: one row of four 96x48 cells (body,
lower jaw, pectoral fin, inside of the mouth) at three pixels per unit.
Every part is a small height map lit from above and reduced to a short ramp.
The geometry (hinge, lips, eye) is repeated in scripts/line_hunter.gd.
"""
import math
from pathlib import Path

import numpy as np
from PIL import Image

import predator_fish_art as F

OUT = Path(__file__).resolve().parent.parent / 'art' / 'scene' / 'wreckwater-ironjaw.png'
K = 3
W, H = 96 * K, 48 * K
Y, X = np.mgrid[0:H, 0:W]
X, Y = (X + .5) / K, (Y + .5) / K
RNG = np.random.default_rng(71)
BAYER = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]])[np.arange(H)[:, None] % 4, np.arange(W) % 4] / 16 - .47

TOP = [(15, 22.0), (24, 20.4), (34, 15.6), (44, 10.8), (54, 7.6), (62, 7.4), (69, 10.4), (75, 12.6), (82, 17.0), (88, 21.6)]
BOTTOM = [(15, 26.0), (24, 28.4), (34, 34.0), (44, 39.0), (54, 41.6), (62, 41.4)]
LIP = [(55, 32.5), (62, 32.2), (69, 29.4), (76, 27.6), (83, 27.0), (88, 23.4)]
CHIN = [(48, 34.0), (52, 40.0), (58, 43.0), (68, 45.6), (78, 45.0), (86, 40.8), (91, 33.0), (93, 25.0)]
GUM = [(48, 32.0), (55, 32.5), (62, 33.0), (69, 31.4), (76, 30.0), (84, 29.0), (90, 25.6), (93, 23.0)]
HINGE = (55.0, 33.0)
EYE = (70.0, 17.6)

RAMPS = {
    'hide': '05080d 0a1118 101b23 182931 223a40 31504f 496a60 6b8572',
    'belly': '0b0f13 1a2225 2e3632 4b4f43 6d6a56 8f876a b0a584 cdc3a0',
    'bone': '15100f 2f2520 524335 786448 9c8761 bba87e d6c69c ebe0bd',
    'iron': '0c0b0e 1d191b 332725 52352a 744630 935f3c b08152 cfa877',
    'flesh': '0a0306 1c070b 340c11 531519 762222 9a3730 bb5644 d8836a',
    'web': '08070c 120d15 20141d 321c25 47262b 5f3532 7b4a3d 9c6b51',
}
RAMPS = {k: np.array([[int(c[i:i + 2], 16) for i in (0, 2, 4)] for c in v.split()], float) for k, v in RAMPS.items()}


def line(points):
    return np.array([F.curve(points, x) for x in X[0]])[None, :].repeat(H, 0)


def noise(cell, seed):
    grid = np.random.default_rng(seed).random((80, 140))
    u, v = X / cell, Y / cell
    i, j = u.astype(int), v.astype(int)
    fu, fv = u - i, v - j
    fu, fv = fu * fu * (3 - 2 * fu), fv * fv * (3 - 2 * fv)
    return ((grid[j, i] * (1 - fu) + grid[j, i + 1] * fu) * (1 - fv) + (grid[j + 1, i] * (1 - fu) + grid[j + 1, i + 1] * fu) * fv)


def fbm(seed):
    return noise(6.0, seed) * .5 + noise(2.6, seed + 1) * .3 + noise(1.1, seed + 2) * .2


def bump(x, y, r, tall):
    return tall * np.clip(1 - ((X - x) ** 2 + (Y - y) ** 2) / r ** 2, 0, 1)


def stroke(points, width):
    """Distance based ridge along a polyline: 1 on the line, 0 at its width."""
    best = np.zeros((H, W))
    for (x0, y0, w0), (x1, y1, w1) in zip([(*p, w) for p, w in zip(points, width)], [(*p, w) for p, w in zip(points[1:], width[1:])]):
        dx, dy = x1 - x0, y1 - y0
        t = np.clip(((X - x0) * dx + (Y - y0) * dy) / max(1e-6, dx * dx + dy * dy), 0, 1)
        d = np.hypot(X - x0 - dx * t, Y - y0 - dy * t) / np.maximum(.05, w0 + (w1 - w0) * t)
        best = np.maximum(best, np.clip(1 - d, 0, 1))
    return best


def light(height, lift=0.0):
    gy, gx = np.gradient(height, 1 / K)
    gx, gy = np.clip(gx, -4, 4), np.clip(gy, -4, 4)
    n = np.sqrt(gx * gx + gy * gy + 1)
    lit = (-gx * .30 + gy * .74 + .60) / n
    shine = np.clip(lit, 0, 1) ** 9
    return .13 + .62 * np.clip(lit, 0, 1) + .22 * shine + lift


def tint(a, mask, ramp, tone):
    ramp = RAMPS[ramp]
    index = np.clip(np.rint(tone * (len(ramp) - 1) + BAYER * .75), 0, len(ramp) - 1).astype(int)
    a[mask, :3] = ramp[index[mask]]
    a[mask, 3] = 255


def outline(a, ink=(4, 6, 10)):
    solid = a[..., 3] > 0
    ring = np.zeros_like(solid)
    ring[1:] |= solid[:-1]; ring[:-1] |= solid[1:]; ring[:, 1:] |= solid[:, :-1]; ring[:, :-1] |= solid[:, 1:]
    a[ring & ~solid] = (*ink, 255)


def cell():
    return np.zeros((H, W, 4))


def fang(a, x, y, tall, lean, wide=1.05, broken=False):
    """A curved needle: positive height points down, negative up."""
    points, widths = [], []
    for i in range(9):
        t = i / 8 * (.55 if broken else 1)
        points.append((x + lean * t * t, y + tall * t))
        widths.append(wide * (1 - t) ** .75 + .16)
    ridge = stroke(points, widths)
    mask = ridge > .02
    along = np.clip((Y - y) / tall, 0, 1)
    tone = .30 + .52 * np.sqrt(ridge) + .22 * along - .30 * np.clip(.22 - along, 0, 1) / .22
    dark = stroke(points, [w + .42 for w in widths]) > .02
    a[dark & ~mask] = (12, 8, 11, 255)
    tint(a, mask, 'bone', tone)


def ragged(a, root, rays, seed, spread=.62, spine=.42):
    """Bone spines with a torn, holed web between them."""
    holes = noise(1.7, seed)
    for (ra, a1, l1), (rb, a2, l2) in zip(rays, rays[1:]):
        p, q = np.array(ra), np.array(rb)
        e, f = p + l1 * np.array([math.cos(a1), math.sin(a1)]), q + l2 * np.array([math.cos(a2), math.sin(a2)])
        poly = [tuple(p), tuple(e), tuple(f), tuple(q)]
        mask = np.zeros((H, W), bool)
        lo, hi = np.min(poly, 0) - 1, np.max(poly, 0) + 1
        for r, c in zip(*np.nonzero((X > lo[0]) & (X < hi[0]) & (Y > lo[1]) & (Y < hi[1]))):
            mask[r, c] = F.inside(poly, X[r, c], Y[r, c])
        far = np.hypot(X - (p[0] + q[0]) / 2, Y - (p[1] + q[1]) / 2) / max(l1, l2)
        keep = mask & (far < spread + .42 * noise(2.2, seed + 3)) & ~((holes > .74) & (far > .34))
        tint(a, keep, 'web', .62 - .42 * far + .22 * (noise(.9, seed + 5) - .5))
    for r, ang, l in rays:
        bend = .13 * math.sin(l * 3 + ang)
        points = [(r[0] + l * t * math.cos(ang + bend * t), r[1] + l * t * math.sin(ang + bend * t)) for t in np.linspace(0, 1, 7)]
        ridge = stroke(points, [spine * (1.35 - t) + .16 for t in np.linspace(0, 1, 7)])
        tint(a, ridge > .05, 'bone', .16 + .42 * ridge)


def rivet(a, x, y):
    mask = np.hypot(X - x, Y - y) < .78
    tint(a, np.hypot(X - x, Y - y) < 1.1, 'iron', np.full((H, W), .06))
    tint(a, mask, 'iron', .62 - .42 * (Y - y))


def iron_plate(a, mask, height, seed):
    """Rusted armour that follows the bulge beneath it."""
    inner = mask.copy()
    for _ in range(2):
        inner[1:-1, 1:-1] = inner[1:-1, 1:-1] & inner[:-2, 1:-1] & inner[2:, 1:-1] & inner[1:-1, :-2] & inner[1:-1, 2:]
    pits = fbm(seed)
    raised = height + inner * .55 + pits * .7 - (noise(1.4, seed + 7) > .80) * .5
    tint(a, mask, 'iron', light(raised, -.02) + .20 * (pits - .5))
    edge = mask & ~inner
    tint(a, edge, 'iron', np.where(np.roll(mask, 1, 0) & np.roll(mask, 2, 0), .12, .80))
    # Rust weeps down from the upper edge.
    weep = inner & (noise(.8, seed + 9) > .62) & (noise(5, seed + 11) > .45)
    tint(a, weep, 'iron', .34 + .18 * pits)


def body():
    a = cell()
    ragged(a, None, [((17, 23), 3.62, 17), ((17, 23), 3.88, 19), ((17, 23.4), 3.45, 13.5), ((17, 24), 3.14, 9), ((17, 24.6), 2.84, 13), ((17, 25), 2.44, 20), ((17, 25), 2.70, 15)][1::-1] + [((17, 23.4), 3.45, 13.5), ((17, 24), 3.14, 9.5), ((17, 24.6), 2.84, 13), ((17, 25), 2.60, 17), ((17, 25), 2.36, 20)], 5, .70)
    ragged(a, None, [((27, 20), 3.95, 9), ((31, 18), 4.10, 12), ((35, 16), 4.22, 14), ((39, 14), 4.32, 13.5), ((43, 12), 4.40, 12), ((47, 11), 4.48, 10.5), ((51, 9.5), 4.55, 8.5), ((55, 9), 4.62, 7)], 9, .60, .55)
    ragged(a, None, [((29, 30), 2.35, 12), ((32, 31), 2.10, 14), ((35, 33), 1.90, 12.5), ((38, 35), 1.72, 10), ((41, 36.5), 1.60, 7)], 15, .62, .45)
    top, bottom, lip = line(TOP), line(BOTTOM), line(LIP)
    low = np.where(X < HINGE[0], bottom, lip)
    # A round jaw muscle around the hinge closes the seam at every angle.
    joint = np.hypot((X - 54.0) / 7.0, (Y - 35.2) / 6.6) < 1
    solid = (X >= 15) & (X <= 88) & (Y >= top) & ((Y <= low) | (joint & (Y <= bottom)))
    # The lip is torn rather than drawn with a ruler.
    solid &= ~((X > 58) & (Y > low - .9 * noise(1.3, 60)))
    middle, half = (top + bottom) / 2, (bottom - top) / 2
    v = np.clip((Y - middle) / half, -1, 1)
    h = half * .62 * np.sqrt(np.clip(1 - v * v, 0, 1))
    rough = fbm(21)
    h += rough * 1.5 + noise(.8, 31) * .30
    # Heavy skull: brow, cheek bone, snout ridge and a sunken eye socket.
    h += 2.3 * stroke([(58, 12.5), (64, 11.6), (70, 12.8), (76, 16.6)], [2.4, 2.4, 2.2, 1.4])
    h += 1.5 * stroke([(60, 25), (67, 24.4), (75, 23.8), (84, 23)], [2.4, 2.0, 1.8, 1.4])
    h -= bump(*EYE, 5.0, 3.6)
    h -= bump(83.5, 19.8, 1.1, 1.5)
    # Folds of skin strained around the hinge.
    radius = np.hypot(X - HINGE[0], Y - HINGE[1])
    h += .42 * np.sin(radius * 2.5 + rough * 5) * np.clip(1 - radius / 13, 0, 1)
    for _ in range(95):
        x, y = RNG.uniform(20, 84), RNG.uniform(8, 38)
        if math.hypot(x - EYE[0], y - EYE[1]) > 4.5:
            h += bump(x, y, RNG.uniform(.5, 1.35), RNG.uniform(.25, .75))
    gills = np.zeros((H, W))
    for i in range(5):
        x = 57.5 - i * 2.5
        gills = np.maximum(gills, stroke([(x + 1.2, 15.5 + i * .5), (x - .5, 20), (x - .7, 25), (x + .6, 29.6 - i * .4)], [.35, .85, .9, .3]))
    h -= gills * 1.8
    tone = light(h, -.05) - .14 * np.clip(-v, 0, 1) + .10 * (rough - .5)
    blotch = noise(5.0, 44) > .66
    tint(a, solid, 'hide', tone - .13 * blotch)
    pale = solid & (v + .34 * (rough - .5) + .10 * BAYER > .40)
    tint(a, pale, 'belly', tone * .88 - .05)
    tint(a, solid & (gills > .22), 'flesh', .12 + .55 * gills)
    # Skull bone breaks through the hide over the brow and snout.
    bare = solid & (stroke([(57, 9.6), (63, 10.0), (69, 11.6), (76, 15.6), (82, 19.6), (87, 22.4)], [2.6, 3.6, 3.4, 3.9, 3.3, 1.8]) + 1.1 * (rough - .5) > .34) & (np.hypot(X - EYE[0], Y - EYE[1]) > 3.3)
    rim = bare & ~(np.roll(bare, 1, 0) & np.roll(bare, -1, 0) & np.roll(bare, 1, 1) & np.roll(bare, -1, 1))
    tint(a, bare, 'bone', light(h + bare * .6, -.02) - .10)
    tint(a, rim, 'flesh', np.full((H, W), .22))
    for points in ([(63, 9.4), (64.6, 11.2), (64, 13)], [(74, 13.4), (75.2, 15.4), (77.4, 16)], [(80, 17.8), (80.6, 19.6)]):
        tint(a, bare & (stroke(points, [.34] * len(points)) > .1), 'bone', np.full((H, W), .04))
    # An old wound: the flank is open down to the ribs.
    wound = solid & (np.hypot((X - 37.5) / 7.4, (Y - 25.4) / 4.9) + 1.15 * (rough - .5) + .5 * (noise(1.6, 53) - .5) < .92)
    tint(a, wound, 'flesh', .10 + .34 * noise(1.5, 52) - .10 * np.clip((27 - Y) / 6, 0, 1))
    for i in range(5):
        x = 32.4 + i * 2.7
        rib = stroke([(x + .9, 20.2), (x - .2, 23), (x - .5, 26.5), (x + .5, 30)], [.55, .85, .85, .45])
        if i == 2:
            rib[(Y > 25.2) & (Y < 27.4)] = 0
        tint(a, wound & (rib > .04), 'bone', .20 + .60 * np.sqrt(rib))
    torn = wound & ~(np.roll(wound, 2, 0) & np.roll(wound, -2, 0) & np.roll(wound, 2, 1) & np.roll(wound, -2, 1))
    tint(a, torn, 'flesh', .48 + .4 * (noise(1, 57) - .5))
    # Long claw scars.
    for x, y, n in ((64.5, 22.6, 6.0), (66.6, 22.2, 7.0), (68.6, 22.6, 5.4)):
        tint(a, solid & (stroke([(x, y), (x - .9, y + n * .5), (x - 2.6, y + n)], [.2, .5, .15]) > .1), 'flesh', np.full((H, W), .46))
    # Eye: a small ember with a slit, sunk into a black socket.
    d = np.hypot(X - EYE[0], (Y - EYE[1]) * 1.12)
    a[d < 3.0] = (5, 4, 7, 255)
    tint(a, (d < 3.0) & (d > 2.2) & (Y > EYE[1]), 'flesh', np.full((H, W), .34))
    ember = np.array([[96, 20, 12], [170, 46, 16], [232, 104, 28], [255, 190, 84], [255, 236, 170]], float)
    glow = d < 2.05
    a[glow, :3] = ember[np.clip(((2.05 - d) / 2.05 * 5.2).astype(int), 0, 4)[glow]]
    a[(np.abs(X - EYE[0] - .1) < .30) & (np.abs(Y - EYE[1]) < 1.75)] = (8, 2, 5, 255)
    a[glow & (Y < EYE[1] - 1.05)] = (9, 7, 10, 255)
    # Two snapped harpoons with frayed cord.
    for x, y, dx, dy in ((47, 15, -7.5, -11), (28.5, 22, -6.0, -8.5)):
        shaft = stroke([(x, y), (x + dx, y + dy)], [.62, .55])
        a[stroke([(x, y), (x + dx, y + dy)], [1.0, .95]) > .03] = (8, 8, 11, 255)
        tint(a, shaft > .05, 'iron', .26 + .55 * shaft)
        cord = stroke([(x + dx * .55, y + dy * .55), (x + dx * .55 - 2, y + dy * .55 + 3), (x + dx * .55 - 1.4, y + dy * .55 + 6.5)], [.42, .42, .3])
        tint(a, cord > .1, 'bone', .25 + .3 * cord)
        tint(a, np.hypot((X - x) / 1.5, (Y - y) / .8) + .5 * (rough - .5) < .9, 'flesh', .34 - .16 * np.hypot(X - x, Y - y))
    # Gums and the upper fangs, uneven and too long for the mouth.
    gum = solid & (X > 58) & (Y > lip - 1.7)
    tint(a, gum, 'flesh', light(h, -.10))
    outline(a)
    for x, n, lean, broken in ((60.5, 3.6, -.4, 0), (63.4, 5.6, -.9, 0), (66.2, 4.0, .3, 0), (68.8, 8.6, -1.6, 0), (71.4, 4.8, -.4, 1), (74.0, 10.8, -2.0, 0), (76.6, 5.2, .5, 0), (79.0, 8.4, -1.5, 1), (81.6, 12.0, -2.2, 0), (84.2, 5.6, -.6, 0), (86.2, 7.6, -1.4, 0)):
        fang(a, x, F.curve(LIP, x) - .9, n, lean, .72 + n * .055, bool(broken))
    return a


def jaw():
    a = cell()
    top, bottom = line(GUM), line(CHIN)
    ragged_edge = .8 * noise(1.2, 81)
    joint = np.hypot((X - 54.0) / 6.4, (Y - 35.4) / 6.0) < 1
    solid = ((X >= 54) & (X <= 93) & (Y >= top + ragged_edge) & (Y <= bottom)) | joint
    middle, half = (top + bottom) / 2, np.maximum(1.5, (bottom - top) / 2)
    v = np.clip((Y - middle) / half, -1, 1)
    rough = fbm(83)
    h = half * .8 * np.sqrt(np.clip(1 - v * v, 0, 1)) + rough * 1.4 + noise(.8, 85) * .3
    h = np.where(X < 60, h + 1.6 * np.sqrt(np.clip(1 - ((X - 54) / 7) ** 2 - ((Y - 35.4) / 6.6) ** 2, 0, 1)), h)
    radius = np.hypot(X - HINGE[0], Y - HINGE[1])
    h += .40 * np.sin(radius * 2.5 + rough * 5) * np.clip(1 - radius / 11, 0, 1)
    for _ in range(45):
        h += bump(RNG.uniform(50, 90), RNG.uniform(33, 45), RNG.uniform(.4, 1.1), RNG.uniform(.2, .6))
    tone = light(h, -.05) + .10 * (rough - .5)
    tint(a, solid, 'hide', tone - .02)
    tint(a, solid & (v + .4 * (rough - .5) + .1 * BAYER > .15) & (X > 57), 'belly', tone * .84 - .05)
    tint(a, solid & (X > 57) & (Y < top + 2.0), 'flesh', light(h, -.06))
    # Three overlapping iron bands bolted through the bone, open to the gums.
    for i, (x0, x1) in enumerate(((63.5, 72.5), (71.0, 82.0), (80.5, 93.5))):
        wave = .5 * np.sin(Y * 1.1 + i)
        band = solid & (X > x0 + wave - (Y - 38) * .10) & (X < x1 + wave) & (Y > top + 2.7 + .5 * noise(1.6, 90 + i))
        a[band & ~np.roll(band, -1, 1)] = (8, 8, 11, 255)
        iron_plate(a, band, h, 93 + i * 13)
        for x in (x0 + 2.0, x1 - 1.9):
            t, b = F.curve(GUM, x), F.curve(CHIN, x)
            for f in (.42, .82):
                if b - t > 5:
                    rivet(a, x, t + (b - t) * f)
    crack = stroke([(75.6, 33), (77, 36), (75.8, 38.6), (77.4, 42)], [.28, .4, .35, .2])
    a[solid & (crack > .1)] = (10, 8, 11, 255)
    # A torn chain still hangs from the chin.
    outline(a)
    for x, n, lean, broken in ((58.6, 3.4, .3, 0), (61.6, 5.0, .8, 0), (64.8, 7.8, 1.1, 0), (67.8, 4.6, -.3, 1), (71.0, 9.6, 1.4, 0), (73.8, 5.0, .2, 0), (77.0, 12.4, 1.7, 0), (80.0, 5.8, .4, 0), (83.2, 8.6, 1.0, 1), (86.4, 6.4, .5, 0), (88.6, 13.6, -.8, 0), (91.2, 8.0, -1.0, 0)):
        fang(a, x, F.curve(GUM, x) + 1.3, -n, lean, .74 + n * .055, bool(broken))
    return a


def pectoral():
    a = cell()
    root = (50, 31)
    ragged(a, None, [((50, 30), 3.55, 17), ((50, 30.4), 3.30, 21), ((50, 31), 3.06, 22), ((50, 31.6), 2.82, 20), ((50, 32), 2.56, 16), ((50, 32.4), 2.30, 11)], 101, .66, .62)
    knob = np.hypot((X - 49.6) / 3.2, (Y - 31.2) / 2.7)
    tint(a, knob < 1, 'hide', light(2.4 * np.sqrt(np.clip(1 - knob ** 2, 0, 1)) + fbm(105)))
    outline(a)
    return a


def maw():
    """Stretched at runtime between both lips: left is the throat, right the
    open front; top the palate, bottom the tongue."""
    a = cell()
    u, v = X / 96, Y / 48
    deep = np.clip(1 - u * 1.25, 0, 1)
    mid = 1 - np.abs(v - .5) * 2
    fold = np.sin(u * 46 + np.sin(v * 9) * 1.4 + fbm(111) * 4)
    tone = .40 - .34 * mid ** .8 - .16 * deep + .09 * fold * (1 - mid) + .10 * (fbm(114) - .5)
    tint(a, np.ones((H, W), bool), 'flesh', tone)
    # The tongue: wet, scarred and lying along the lower jaw.
    crest = .70 + .05 * np.sin(u * 7)
    tip = np.clip((u - .60) / .20, 0, 1)
    crest = crest + .30 * tip ** 2
    tongue = (v > crest) & (u > .10) & (u < .80)
    bulge = np.clip((v - crest) / .3, 0, 1)
    tint(a, tongue, 'flesh', .74 - .55 * bulge + .10 * (fbm(117) - .5) - .25 * deep)
    a[(np.abs(v - crest) < .012) & (u > .10) & (u < .80)] = (30, 8, 12, 255)
    # Strands of skin and slime near the corner of the mouth.
    for i, x in enumerate((9, 14, 21, 31, 45)):
        thread = np.abs(X - x - 1.6 * np.sin(v * 3.1 + i)) < (.95 - i * .13) * (.35 + np.abs(v - .5) * 1.6)
        tint(a, thread, 'flesh', .60 - .22 * mid - .05 * i)
    return a


if __name__ == '__main__':
    F.W, F.H = W, H
    sheet = np.concatenate([body(), jaw(), pectoral(), maw()], 1)
    Image.fromarray(sheet.clip(0, 255).astype(np.uint8)).save(OUT)
