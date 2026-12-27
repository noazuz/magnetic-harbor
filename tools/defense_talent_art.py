"""Defense discipline art: 24px glyphs, medallion row and journal illustration.

Glyphs are painted at 16x and reduced once, like the R70 icon atlas, so their
outline weight and shading match the other talent icons. Nothing else is edited.
"""
from math import cos, hypot, pi, sin
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / 'art/ui/talent'
CELL, S = 24, 16
INK = '#1c1318'
GOLD = ('#6d3a10', '#b8740f', '#efab22', '#ffe08a')
STEEL = ('#34323f', '#5b5b69', '#8b8c99', '#c9ccd2')


def canvas():
    im = Image.new('RGBA', (CELL * S, CELL * S))
    return im, ImageDraw.Draw(im)


def pts(points):
    return [(x * S, y * S) for x, y in points]


def shield(cx, top, w, h):
    right = [(0, 0), (.30, .055), (.62, .10), (1, .10), (1, .45), (.88, .68), (.55, .88), (0, 1)]
    side = [(cx + x * w / 2, top + y * h) for x, y in right]
    return side + [(2 * cx - x, y) for x, y in reversed(side)]


def rope(d, path, width, tones, step=1.5):
    """Round, outlined strand with a slanted lay."""
    d.line(pts(path), fill=INK, width=round((width + 1.7) * S), joint='curve')
    d.line(pts(path), fill=tones[1], width=round(width * S), joint='curve')
    left = 0.0
    for (ax, ay), (bx, by) in zip(path, path[1:]):
        size = hypot(bx - ax, by - ay)
        ux, uy = (bx - ax) / size, (by - ay) / size
        while left < size:
            x, y = ax + ux * left, ay + uy * left
            r = width * .44
            d.line(pts([(x - uy * r - ux * .5, y + ux * r - uy * .5), (x + uy * r + ux * .5, y - ux * r + uy * .5)]),
                   fill=tones[3] if width > 3 else tones[2], width=round(.62 * S))
            left += step
        left -= size


def emblem():
    im, d = canvas()
    d.polygon(pts(shield(12, .8, 21.4, 22.6)), fill=INK)
    d.polygon(pts(shield(12, 1.7, 19.6, 20.7)), fill=GOLD[2])
    d.polygon(pts([p for p in shield(12, 1.7, 19.6, 20.7) if p[0] >= 12]), fill=GOLD[1])
    d.polygon(pts(shield(12, 3.9, 15.2, 16.3)), fill=INK)
    d.polygon(pts(shield(12, 4.7, 13.6, 14.7)), fill='#2f7f96')
    d.polygon(pts([p for p in shield(12, 4.7, 13.6, 14.7) if p[0] >= 12]), fill='#1f5a75')
    d.line(pts([(3.3, 4.6), (3.3, 10.5)]), fill=GOLD[3], width=round(.8 * S))
    # A toothed fish stopped by the shield.
    d.polygon(pts([(5.8, 11.3), (9.6, 8.0), (13.2, 8.3), (15.5, 10.6), (18.4, 8.2), (17.8, 11.5), (18.4, 14.6),
                   (15.5, 12.6), (12.6, 14.9), (9.2, 14.8), (7.0, 13.3), (9.3, 12.2)]), fill='#f4e3bd')
    d.polygon(pts([(9.3, 12.9), (15.5, 11.9), (12.6, 14.9), (9.2, 14.8), (7.0, 13.3)]), fill='#c9a878')
    d.ellipse([9.0 * S, 9.3 * S, 10.7 * S, 11.0 * S], fill=INK)
    return im


def reinforced_line():
    im, d = canvas()
    path = [(2.6, 20.6), (21.4, 3.4)]
    rope(d, path, 6.2, STEEL, 2.6)
    ux, uy = .738, -.675
    for at in (.24, .76):
        x, y = 2.6 + 18.8 * at, 20.6 - 17.2 * at

        def quad(along, across, shift=0.0):
            cx, cy = x + ux * shift, y + uy * shift
            return [(cx + ux * a - uy * b, cy + uy * a + ux * b) for a, b in
                    ((-along, -across), (along, -across), (along, across), (-along, across))]
        d.polygon(pts(quad(3.0, 5.3)), fill=INK)
        d.polygon(pts(quad(2.2, 4.5)), fill=GOLD[2])
        d.polygon(pts([(x + ux * a - uy * b, y + uy * a + ux * b) for a, b in ((-2.2, 1.2), (2.2, 1.2), (2.2, 4.5), (-2.2, 4.5))]), fill=GOLD[1])
        d.polygon(pts([(x + ux * a - uy * b, y + uy * a + ux * b) for a, b in ((-2.2, -4.5), (2.2, -4.5), (2.2, -3.1), (-2.2, -3.1))]), fill=GOLD[3])
        d.ellipse([(x - .9) * S, (y - .9) * S, (x + .9) * S, (y + .9) * S], fill=GOLD[0])
    return im


def unknown():
    im, d = canvas()
    arc = [(12 + 4.7 * cos(a), 8.0 + 4.5 * sin(a)) for a in [pi + i * pi * 1.42 / 24 for i in range(25)]]
    path = arc + [(12.0, 13.2), (12.0, 15.6)]
    for width, tone in ((5.0, INK), (3.3, '#8f8a86')):
        d.line(pts(path), fill=tone, width=round(width * S), joint='curve')
        r = width / 2
        for x, y in (path[0], path[-1]):
            d.ellipse([(x - r) * S, (y - r) * S, (x + r) * S, (y + r) * S], fill=tone)
    d.line(pts([(x - .5, y - .6) for x, y in arc[:17]]), fill='#cfc7b6', width=round(1.1 * S), joint='curve')
    for r, tone in ((2.6, INK), (1.75, '#8f8a86')):
        d.ellipse([(12 - r) * S, (20.1 - r) * S, (12 + r) * S, (20.1 + r) * S], fill=tone)
    return im


def glyphs():
    atlas = Image.new('RGBA', (CELL * 3, CELL))
    for i, im in enumerate((reinforced_line(), emblem(), unknown())):
        atlas.alpha_composite(im.convert('RGBa').resize((CELL, CELL), Image.Resampling.LANCZOS).convert('RGBA'), (i * CELL, 0))
    atlas.save(ART / 'defense_glyphs.png', optimize=True)


def medallions():
    """The explorer frame, pixel for pixel, in the discipline's steel blue."""
    source = Image.open(ART / 'medallions.png').convert('RGBA')
    teal = source.crop((0, 38, 190, 76))
    gold = source.crop((0, 76, 190, 114))
    out = teal.copy()
    accents = sorted({a for a, b in zip(teal.get_flattened_data(), gold.get_flattened_data()) if a != b}, key=lambda c: sum(c[:3]))
    tones = {}
    for r, g, b, a in accents:
        light = (r + g + b) / 3
        tones[(r, g, b, a)] = tuple(min(255, round(light * k)) for k in (.86, 1.02, 1.30)) + (a,)
    out.putdata([tones.get(p, p) for p in teal.get_flattened_data()])
    out.save(ART / 'defense_medallions.png', optimize=True)


def illustration():
    atlas = Image.open(ART / 'journal_illustrations_r69.png').convert('RGBA')
    out = atlas.crop((432, 168, 864, 336))
    # Keep only the authored winch; the new armoured cable replaces its thin line.
    d = ImageDraw.Draw(out)
    d.rectangle((285, 0, 432, 168), fill=(0, 0, 0, 0))
    d.polygon([(247, 0), (285, 0), (285, 78), (262, 78), (247, 45)], fill=(0, 0, 0, 0))
    art = Image.new('RGBA', (432 * 2, 168 * 2))
    a = ImageDraw.Draw(art)
    steps = [i / 60 for i in range(61)]
    # Off the drum, over a short sag and straight down to the magnet.
    curve = [((1 - t) ** 2 * 238 + 2 * t * (1 - t) * 336 + t * t * 326, (1 - t) ** 2 * 34 + 2 * t * (1 - t) * 26 + t * t * 176) for t in steps]
    big = [(x * 2, y * 2) for x, y in curve]
    a.line(big, fill=INK, width=38, joint='curve')
    for width, tone, up in ((32, '#4a4b52', 0), (22, '#777a80', 3), (9, '#a9acaf', 8)):
        a.line([(x + up * .6, y - up) for x, y in big], fill=tone, width=width, joint='curve')
    for i in range(1, 60, 2):
        (x, y), (u, v) = big[i], big[i + 1]
        size = hypot(u - x, v - y)
        ux, uy = (u - x) / size, (v - y) / size
        a.line([(x - ux * 5 - uy * 14, y - uy * 5 + ux * 14), (x + ux * 5 + uy * 14, y + uy * 5 - ux * 14)], fill='#2f3037', width=3)
    for i in (12, 27, 53):
        (x, y), (u, v) = big[i], big[i + 1]
        size = hypot(u - x, v - y)
        ux, uy = (u - x) / size, (v - y) / size
        for along, across, tone, drop in ((17, 26, INK, 0), (13, 22, '#8a5a22', 0), (13, 13, '#c58a35', -5), (13, 4, '#f0cd82', -13)):
            a.polygon([(x + ux * p - uy * (q + drop), y + uy * p + ux * (q + drop)) for p, q in
                       ((-along, -across), (along, -across), (along, across), (-along, across))], fill=tone)
    out.alpha_composite(art.resize((432, 168), Image.Resampling.LANCZOS))
    fish = Image.open(ROOT / 'art/scene/wreckwater-line-hunters.png').convert('RGBA')
    body = fish.crop((0, 48, 96, 96))
    jaw = fish.crop((96, 48, 192, 96)).rotate(-24, center=(63, 28), resample=Image.Resampling.NEAREST)
    biter = Image.new('RGBA', (96, 48))
    biter.alpha_composite(jaw)
    biter.alpha_composite(body)
    biter = biter.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    biter = biter.crop(biter.getbbox())
    biter = biter.resize((biter.width * 6, biter.height * 6), Image.Resampling.NEAREST).resize(
        (round(biter.width * 1.6), round(biter.height * 1.6)), Image.Resampling.LANCZOS)
    out.alpha_composite(biter, (432 - biter.width, 66))
    out.save(ART / 'defense_illustration.png', optimize=True)


if __name__ == '__main__':
    glyphs()
    medallions()
    illustration()
