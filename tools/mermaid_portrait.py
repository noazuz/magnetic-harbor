"""The mermaid's animated layers from Pavlo's picture, tools/mermaid_source.webp.

Usage: python tools/mermaid_portrait.py
Writes a body, two shoulder cutouts and the head sheet of portrait_atlas.py
on one 168x171 canvas.
"""
import math
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw, ImageFilter
from portrait_atlas import LIDS, ROOT, mouths, save

W, H, PITCH = 168, 171, 7.2
SEAM = 84
# Through the hair at one height, then along the jaw.
HEAD = [(0, 0), (167, 0), (167, SEAM), (101, SEAM), (99, 80), (94, 85), (88, 91), (77, 91), (72, 87), (66, SEAM), (0, SEAM)]
LEFT = [(0, 108), (30, 108), (48, 113), (56, 128), (50, 145), (48, 170), (0, 170)]
RIGHT = [(167, 106), (134, 118), (122, 124), (124, 138), (134, 150), (136, 170), (167, 170)]
LINE = [(70, 79.6), (74, 79.2), (79, 78.9), (81, 78), (84, 77), (86, 76), (89, 75)]
# Full depth and half width in native pixels: narrow, middle and wide.
MOUTHS = [(3.9, 5.4), (3.2, 7), (3.3, 8)]
LASH, CREASE, LID, LID_LIGHT = (62, 30, 27), (150, 92, 76), (205, 142, 117), (222, 160, 134)


def native():
    source = Image.open(Path(__file__).with_name('mermaid_source.webp')).convert('RGBA').convert('RGBa')
    fine = source.transform((W * 8, H * 8), Image.AFFINE, (PITCH / 8, 0, 0, 0, PITCH / 8, 0), Image.BILINEAR)
    small = fine.resize((W, H), Image.BOX).convert('RGBA')
    alpha = small.getchannel('A').point(lambda v: 255 if v >= 100 else 0)
    out = small.convert('RGB').filter(ImageFilter.UnsharpMask(1.0, 70, 0))
    out.putalpha(alpha)
    return out


def region(points):
    mask = Image.new('L', (W, H))
    ImageDraw.Draw(mask).polygon(points, fill=255)
    return mask


def cut(image, mask):
    out = image.copy()
    out.putalpha(ImageChops.multiply(image.getchannel('A'), mask))
    return out


def body_layer(image, mask):
    """Hair and neck continue a few pixels under the head, which moves above them."""
    body = cut(image, ImageChops.invert(mask))
    for x in range(W):
        edge = next(y for y in range(60, H) if not mask.getpixel((x, y)))
        under_face = 70 <= x <= 98
        shade = image.getpixel((x, edge + 2))
        for y in range(edge - 7, edge):
            pixel = image.getpixel((x, y))
            if pixel[3]:
                body.putpixel((x, y), tuple(round(c * .55) for c in shade[:3]) + (255,) if under_face else pixel)
    return body


def lip(x):
    for (x0, y0), (x1, y1) in zip(LINE, LINE[1:]):
        if x <= x1:
            return y0 + (y1 - y0) * (x - x0) / (x1 - x0)
    return LINE[-1][1]


def open_mouth(head, opening, shape):
    if not opening:
        return head
    depth, width = MOUTHS[shape]
    depth *= opening
    out = head.copy()
    middle = 79.5
    for x in range(71, 89):
        reach = 1 - ((x - middle) / width) ** 2
        drop = depth * math.sqrt(reach) if reach > 0 else 0
        top = round(lip(x)) + 1
        for y in range(top, 92):
            # The lower lip goes down whole, the chin under it only gives way.
            fall = 1 - max(0, (y - top - 4) / (92 - top - 4))
            out.putpixel((x, y), head.getpixel((x, max(top, round(y - drop * max(0, fall))))))
        gap = round(drop)
        for k in range(gap):
            color = (52, 16, 20)
            if k == 0 and gap > 2 and shape == 2 and abs(x - middle) < width * .6:
                color = (190, 154, 138)
            elif k == gap - 1 and gap > 2 and abs(x - middle) < width * .6:
                color = (142, 58, 56)
            out.putpixel((x, top + k), (*color, 255))
    return out


def close_eyes(head, state):
    if not state:
        return head
    out = head.copy()
    # left, right, top of the opening, lower lash at both ends
    for x0, x1, top, low0, low1 in ((78, 89, 51, 56.2, 53.6), (57, 66, 57, 61.0, 59.6)):
        for x in range(x0, x1 + 1):
            t = (x - x0) / (x1 - x0)
            low = low0 + (low1 - low0) * t + .8 * math.sin(math.pi * t) - .3
            start = top + (1 if t < .18 else 0)
            line = round(start + (low - start) * state / (LIDS - 1))
            for y in range(start, line):
                color = CREASE if y == start else LID_LIGHT if .3 < t < .7 and y == start + 2 else LID
                out.putpixel((x, y), (*color, 255))
            out.putpixel((x, line), (*LASH, 255))
            if state == LIDS - 1:
                out.putpixel((x, line + 1), (*CREASE, 255))
    return out


def main():
    out = ROOT / 'art/ui/portraits'
    image, mask = native(), region(HEAD)
    head, body = cut(image, mask), body_layer(image, mask)
    body.save(out / 'mermaid_body.png')
    cut(body, region(LEFT)).save(out / 'mermaid_shoulder_left.png')
    cut(body, region(RIGHT)).save(out / 'mermaid_shoulder_right.png')
    cells = []
    for opening, width in mouths():
        face = open_mouth(head, opening, width)
        cells += [close_eyes(face, lid) for lid in range(LIDS)]
    save(cells, out / 'mermaid_head_atlas.png', ROOT / 'scenes/ui/mermaid_frames.tres')


if __name__ == '__main__':
    main()
