"""Art of the Wreckwater expedition: the passing shoal.

Usage: python tools/expedition_art.py   (needs numpy and Pillow)
Writes art/scene/wreckwater-shoal.png: one 34x22 cell per kind of fish.
The small fish share the pixel size and light of the hunters, but nothing else:
smooth skin instead of dithered scales, a coloured outline instead of a black
one, plain sheer fins and light colours no hunter wears. Bending happens at
runtime in scripts/shoal.gd. The boss: tools/ironjaw_art.py.
"""
from pathlib import Path

import numpy as np
from PIL import Image

from predator_fish_art import curve, inside, rgb

OUT = Path(__file__).resolve().parent.parent / 'art' / 'scene' / 'wreckwater-shoal.png'
W, H = 34, 22


def kind(skin, fins, edge, top, bottom, shapes, pattern, eye):
    """skin: back, flank, light flank, belly. fins: web, rim."""
    a = np.zeros((H, W, 4), np.uint8)
    for poly in shapes[:-1]:
        paint_fin(a, poly, fins)
    for x in range(int(top[0][0]), int(top[-1][0]) + 1):
        hi, lo = curve(top, x), curve(bottom, x)
        for y in range(H):
            if not hi <= y + .5 <= lo:
                continue
            v = (y + .5 - hi) / max(1.0, lo - hi)
            tone = skin[0] if v < .2 else skin[1] if v < .5 else skin[2] if v < .76 else skin[3]
            a[y, x] = rgb(pattern(x, y, v) or tone)
    paint_fin(a, shapes[-1], fins)
    solid = a[..., 3] > 0
    for y in range(H):
        for x in range(W):
            if not solid[y, x] and any(0 <= x + i < W and 0 <= y + j < H and solid[y + j, x + i]
                                       for i, j in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                a[y, x] = rgb(edge)
    # A large round eye with a highlight, and a small smile.
    ex, ey = eye
    for y, line in enumerate(('.pp.', 'pwpp', 'pppp', '.pp.')):
        for x, ch in enumerate(line):
            if ch != '.':
                a[ey + y, ex + x] = rgb('ffffff' if ch == 'w' else '241c33')
    a[ey + 5, ex + 3] = rgb(edge)
    return a


def paint_fin(a, poly, fins):
    for y in range(H):
        for x in range(W):
            if inside(poly, x + .5, y + .5):
                rim = not all(inside(poly, x + .5 + i, y + .5 + j) for i, j in ((1, 0), (-1, 0), (0, 1), (0, -1)))
                a[y, x] = rgb(fins[1] if rim else fins[0])


def neon(x, y, v):
    """One glowing line along a pearly body, rose below it near the tail."""
    if y == 10:
        return '4ff0e0' if x < 27 else None
    if y == 11 and x < 27:
        return '22b8d0'
    return 'ff8fa8' if x < 17 and 12 <= y <= 13 else None


def bands(x, y, v):
    """Wide white bands with a plum rim on lemon skin."""
    for at in (13, 21):
        d = x - at - round(abs(y - 11) * -.2)
        if d in (0, 1):
            return 'fffdf0'
        if d in (-1, 2):
            return '6d3f74'
    return None


def spots(x, y, v):
    """Big pale dots, each two pixels wide."""
    for sx, sy in ((11, 9), (15, 7), (15, 12), (19, 9), (22, 6), (20, 14), (24, 12)):
        if 0 <= x - sx <= 1 and 0 <= y - sy <= 1:
            return 'fff2f6'
    return None


KINDS = [
    # Slender pearl minnow with a forked rose tail.
    kind(['9fb4c4', 'd3e2e6', 'eef6f2', 'ffffff'], ['ffb3bd', 'ffd9d6'], '4a6a86',
         [(7, 9.4), (13, 8.0), (20, 7.0), (26, 7.6), (30, 9.6), (32, 11.0)],
         [(7, 12.6), (13, 14.0), (20, 15.2), (26, 14.8), (30, 13.4), (32, 12.2)],
         [[(8, 10), (1, 4), (4, 11), (1, 18), (8, 12)], [(14, 8.5), (16, 3), (20, 7.5)],
          [(13, 13.5), (14, 18), (18, 14.5)], [(21, 12), (16, 13), (17, 16), (21, 14)]], neon, (25, 8)),
    # Tall lemon butterfly fish with a small fan tail and one long fin.
    kind(['f0b92e', 'ffd93d', 'ffe869', 'fff6b0'], ['ffe98a', 'fffbd8'], '80612e',
         [(7, 9.6), (11, 7.0), (17, 3.8), (23, 4.6), (28, 8.4), (31, 11.0)],
         [(7, 12.4), (11, 15.0), (17, 18.0), (23, 17.2), (28, 14.0), (31, 12.4)],
         [[(8, 10), (2, 6), (1, 11), (2, 16), (8, 12)], [(11, 8), (9, 2), (16, 1), (22, 5)],
          [(11, 14), (9, 20), (16, 20.5), (21, 17)], [(21, 11), (16, 10), (16, 14), (21, 13)]], bands, (24, 8)),
    # Plump pink fish with pale dots and round lilac fins.
    kind(['d2568f', 'f27cae', 'ff9fc4', 'ffd0dd'], ['c9a6f2', 'e8d6ff'], '713a72',
         [(7, 9.6), (12, 6.8), (18, 5.0), (24, 5.4), (29, 8.6), (31, 11.0)],
         [(7, 12.6), (12, 15.4), (18, 17.2), (24, 16.8), (29, 14.2), (31, 12.4)],
         [[(8, 10), (4, 4), (1, 6), (2, 11), (1, 16), (4, 18), (8, 12)], [(13, 7), (13, 2), (18, 1.5), (22, 5.5)],
          [(14, 15), (12, 19.5), (17, 20), (20, 16.5)], [(21, 12), (17, 10.5), (15, 13), (17, 15.5), (21, 14)]], spots, (24, 8)),
]

if __name__ == '__main__':
    Image.fromarray(np.concatenate(KINDS, axis=1)).save(OUT)
