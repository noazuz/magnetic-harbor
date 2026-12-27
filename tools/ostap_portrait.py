"""Ostap's animated layers from the approved portrait, tools/ostap_source.webp.

Usage: python tools/ostap_portrait.py [output folder]
Writes a body, two shoulder cutouts and a 15-cell head atlas on one 175x160
canvas: mouth idle/small/mid/wide/round x eyes open/half/closed.
"""
import math
import sys
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw, ImageFilter

W, H, PITCH, ORIGIN = 175, 160, 6.7, (78, 52)
# Along the lower beard contour, then behind the ear. Outline stays with the head.
HEAD = [(0, 0), (174, 0), (174, 71), (120, 71), (117, 75), (113, 78), (111, 79), (109, 83), (105, 87), (100, 91),
        (95, 95), (90, 99), (84, 101), (79, 103), (75, 102), (70, 100), (64, 98), (59, 94), (55, 90), (52, 85), (0, 85)]
LEFT = [(0, 90), (29, 113), (31, 117), (38, 122), (27, 131), (29, 140), (36, 152), (40, 159), (0, 159)]
RIGHT = [(174, 90), (138, 108), (137, 120), (121, 121), (110, 124), (125, 134), (122, 145), (105, 158), (174, 159)]
INK, LID_SHADE, LID = (22, 16, 17), (156, 88, 60), (202, 126, 85)
LINE = [(60, 79.5), (65, 78), (69, 77), (73, 76.5), (78, 75.6), (83, 75), (88, 74.6), (93, 75.4)]
# Opening depth and half width in native pixels, centred under the moustache.
MOUTHS = [(0, 0), (3.2, 10), (2.0, 9), (4.4, 13), (5.4, 7.5)]


def native():
    source = Image.open(Path(__file__).with_name('ostap_source.webp')).convert('RGBA')
    soft = source.convert('RGBa').filter(ImageFilter.BoxBlur(1.6))
    out = Image.new('RGBa', (W, H))
    for y in range(H):
        for x in range(W):
            out.putpixel((x, y), soft.getpixel((ORIGIN[0] + int((x + .5) * PITCH), ORIGIN[1] + int((y + .5) * PITCH))))
    out = out.convert('RGBA')
    out.putalpha(out.getchannel('A').point(lambda v: 255 if v >= 128 else 0))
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
    """Continue neck and coat a few pixels under the beard for head movement."""
    body = cut(image, ImageChops.invert(mask))
    for x in range(56, 113):
        edge = next(y for y in range(60, H) if body.getpixel((x, y))[3])
        shade = body.getpixel((x, edge + 2))
        for y in range(edge - 7, edge):
            if image.getpixel((x, y))[3]:
                body.putpixel((x, y), tuple(round(c * .5) for c in shade[:3]) + (255,))
    return body


def lip(x):
    for (x0, y0), (x1, y1) in zip(LINE, LINE[1:]):
        if x <= x1:
            return y0 + (y1 - y0) * (x - x0) / (x1 - x0)
    return LINE[-1][1]


def open_mouth(head, index):
    depth, width = MOUTHS[index]
    if not depth:
        return head
    out = head.copy()
    for x in range(61, 93):
        reach = 1 - ((x - 78) / width) ** 2
        # The whole jaw follows a little, even beside the opening.
        drop = depth * math.sqrt(reach) if reach > 0 else 0
        top = round(lip(x)) + 1
        for y in range(top, 101):
            fall = 1 - max(0, (y - top - 8) / (101 - top - 8))
            out.putpixel((x, y), head.getpixel((x, max(top, round(y - drop * max(0, fall))))))
        gap = round(drop)
        for k in range(gap):
            color = (30, 13, 16)
            if k >= gap - max(1, gap // 2) and gap > 1 and abs(x - 78) < width * .72:
                color = (124, 54, 48)
            out.putpixel((x, top + k), (*color, 255))
    return out


def close_eyes(head, state):
    if not state:
        return head
    out = head.copy()

    def row(y, x0, x1, color):
        for x in range(x0, x1 + 1):
            out.putpixel((x, y), (*color, 255))
    if state == 1:
        row(50, 81, 91, LID_SHADE)
        row(51, 80, 93, INK)
        row(53, 59, 65, LID_SHADE)
        row(54, 59, 65, INK)
        row(55, 57, 59, INK)
    else:
        row(50, 81, 91, LID_SHADE)
        row(51, 81, 92, LID)
        row(52, 80, 92, INK)
        row(51, 93, 94, INK)
        row(53, 82, 90, LID_SHADE)
        row(53, 60, 65, LID_SHADE)
        row(54, 58, 65, LID)
        row(55, 57, 62, LID)
        row(56, 56, 62, INK)
        row(55, 63, 66, INK)
        row(57, 58, 63, LID_SHADE)
    return out


def main():
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[1] / 'art/ui/portraits'
    out.mkdir(parents=True, exist_ok=True)
    image, mask = native(), region(HEAD)
    head, body = cut(image, mask), body_layer(image, mask)
    body.save(out / 'ostap_body.png')
    cut(body, region(LEFT)).save(out / 'ostap_shoulder_left.png')
    cut(body, region(RIGHT)).save(out / 'ostap_shoulder_right.png')
    atlas = Image.new('RGBA', (W * 15, H))
    for mouth in range(5):
        for eyes in range(3):
            atlas.paste(close_eyes(open_mouth(head, mouth), eyes), ((mouth * 3 + eyes) * W, 0))
    atlas.save(out / 'ostap_head_atlas.png')


if __name__ == '__main__':
    main()
