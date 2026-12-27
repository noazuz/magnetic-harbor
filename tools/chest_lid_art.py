"""Rigid treasure-chest lid, rendered as pixel frames of one real hinge turn.

The lid is a hollow barrel over the painted chest's own footprint. Every frame
rotates the same solid around the back rim, so the crown, the rim edge and the
hollow inside follow one another without a texture swap or a squashed frame.
"""
from math import acos, cos, pi, radians, sin, sqrt
from pathlib import Path
from PIL import Image

OUT = Path(__file__).resolve().parents[1] / 'assets/ui/treasure_reveal/chest_lid_turn.png'
W, H, COLUMNS, FRAMES = 96, 72, 6, 36
LAST_ANGLE = 112.0
DOWN, UP = .5, .866          # The chest is seen from about thirty degrees above.
FRONT_Y = 45.0
CENTER, HINGE_Y, SLANT = 47.0, 29.0, -.036
DEPTH, CROWN, FOCUS = 23.0, 13.5, 150.0
FOOTPRINT = [(18, 30), (8, 39), (8, 45), (77, 45), (84, 43), (90, 38.5), (77, 27.5)]
INK = (40, 34, 30, 255)
WOOD = ['#292521', '#40332a', '#49372c', '#614633', '#75543b', '#92684a', '#ae805b']
IRON = ['#292521', '#3b3530', '#40332a', '#544740', '#665348', '#7a6557']
BRASS = ['#292521', '#614633', '#92684a', '#946647', '#b48358']


def rgba(value):
    return tuple(int(value[i:i + 2], 16) for i in (1, 3, 5)) + (255,)


def inside(x, y):
    hit = False
    for (ax, ay), (bx, by) in zip(FOOTPRINT, FOOTPRINT[1:] + FOOTPRINT[:1]):
        if (ay > y) != (by > y) and x < (bx - ax) * (y - ay) / (by - ay) + ax:
            hit = not hit
    return hit


def base_y(x):
    return HINGE_Y + SLANT * (x - CENTER)


def foreshorten(x):
    """Screen rows per unit of depth: the rear rim is slanted, the front is level."""
    return (FRONT_Y - base_y(x)) / DEPTH


def crown(x, d, inset=0.0):
    t = min(1.0, max(-1.0, (d - DEPTH / 2) / (DEPTH / 2 - inset)))
    ends = min(1.0, max(0.0, (x - 6 - inset) / 9) ** .6, max(0.0, (92 - inset - x) / 14) ** .6)
    return max(0.0, (CROWN - inset) * sqrt(1 - t * t) ** .8 * ends)


def strap(x):
    """0 = wood, 1 = strap border, 2 = strap face."""
    for middle in (24.7, 66.3):
        gap = abs(x - middle)
        if gap < 2.9:
            return 2
        if gap < 4.4:
            return 1
    return 0


def solid():
    """(x, d, h, normal d, normal h, palette, tone shift) samples of the closed lid."""
    samples = []
    step = .3
    for ix in range(int(6 / step), int(92 / step)):
        x = ix * step
        for iy in range(int(26 / step), int(46 / step) + 1):
            y = iy * step
            if not inside(x, y):
                continue
            for part in (0, .5):
                d = (y + part * step - base_y(x)) / foreshorten(x)
                edge = min(1 if inside(x + a, y + b) else 0 for a, b in ((3, 0), (-3, 0), (0, 1.6), (0, -1.6)))
                rim = min(1 if inside(x + a, y + b) else 0 for a, b in ((.6, 0), (-.6, 0), (0, .5), (0, -.5)))
                h = crown(x, d)
                t = min(.999, max(-.999, (d - DEPTH / 2) / (DEPTH / 2)))
                turn = acos(-t)
                kind = strap(x)
                seam = min(abs(turn - s) for s in (.62, 1.12, 1.62, 2.12, 2.62)) < .035
                palette, shift = (IRON, -9 if kind == 1 else 0) if kind else (WOOD, (-2 if seam else 0) - (1 if x > 82 else 0))
                if abs(x - 46.5) < 4.8 and turn > 2.2:
                    palette, shift = BRASS, 2 if abs(x - 46.5) < 3.8 and turn > 2.32 else -9
                samples.append((x, d, h, -cos(turn), sin(turn), palette, shift))
                if not rim:
                    # Upright walls close the crown down to the rim.
                    normal = 1 if d > DEPTH * .5 else -1
                    for k in range(int(h / step) + 1):
                        samples.append((x, d, k * step, normal * .9, .2, WOOD if not kind else IRON, -9 if kind == 1 else 0))
                if edge == 0:
                    samples.append((x, d, 0.0, 0.0, -1.0, 'rim', 0 if rim else -1))
                else:
                    depth = crown(x, d, 3.0)
                    palette = IRON if kind else WOOD
                    shade = -1 if kind == 1 or (seam and not kind) else 0
                    samples.append((x, d, depth, cos(turn) * .8, -sin(turn), palette, shade - 30))
    return samples


def frame(samples, angle):
    c, s = cos(radians(angle)), sin(radians(angle))
    color, near = {}, {}
    for x, d, h, nd, nh, palette, shift in samples:
        dd, hh = d * c - h * s, d * s + h * c
        depth = dd * UP + hh * DOWN + (.6 if palette == 'rim' else 0)
        px = CENTER + (x - CENTER) * (1 + (depth - d * UP - h * DOWN) / FOCUS)
        py = base_y(x) + dd * foreshorten(x) - hh * UP
        key = (int(px), int(py))
        if key in near and near[key] >= depth:
            continue
        near[key] = depth
        rd, rh = nd * c - nh * s, nd * s + nh * c
        light = max(0.0, .12 * rd + .95 * rh)
        if palette == 'rim':
            # The sawn edge catches light as it turns towards the viewer.
            tone, tones = 4 + round(s) + shift, WOOD
        elif shift <= -20:
            tone, tones = round(1 + 1.5 * light + 1.2 * s * max(0, rd)) + shift + 30, palette
        else:
            tone, tones = round(1.6 + (len(palette) - 3.2) * light) + shift, palette
        color[key] = rgba(tones[max(0, min(len(tones) - 1, tone))])
    im = Image.new('RGBA', (W, H))
    for (x, y), value in color.items():
        if 0 <= x < W and 0 <= y < H:
            im.putpixel((x, y), value)
    for x, y in color:
        for spot in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if spot not in color and 0 <= spot[0] < W and 0 <= spot[1] < H:
                im.putpixel(spot, INK)
    return im


def main():
    samples = solid()
    atlas = Image.new('RGBA', (W * COLUMNS, H * (FRAMES // COLUMNS)))
    for i in range(FRAMES):
        atlas.alpha_composite(frame(samples, LAST_ANGLE * i / (FRAMES - 1)), (i % COLUMNS * W, i // COLUMNS * H))
    atlas.save(OUT, optimize=True)


if __name__ == '__main__':
    main()
