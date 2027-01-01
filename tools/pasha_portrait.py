"""Pasha's in-between faces, made of his 15 approved ones.

Usage: python tools/pasha_portrait.py
Reads pasha_stable_head_atlas.png (mouth idle/small/mid/wide/round x eyes
open/half/closed), writes pasha_motion_atlas.png and its frames.
"""
from PIL import Image
from portrait_atlas import ROOT, mix, save

ART = ROOT / 'art/ui/portraits'


def main():
    sheet = Image.open(ART / 'pasha_stable_head_atlas.png').convert('RGBA')
    w, h = sheet.width // 15, sheet.height
    old = [[sheet.crop(((m * 3 + e) * w, 0, (m * 3 + e + 1) * w, h)) for e in range(3)] for m in range(5)]
    cells = []
    faces = []
    for e in range(3):
        idle, small, mid, wide, full = (old[m][e] for m in range(5))
        hint = mix(idle, small, .55)
        faces.append([idle, hint, hint, hint, mix(small, full, .5), small, small,
                      mix(mid, full, .65), mix(small, mid, .6), mid, full, mid, wide])
    for m in range(13):
        shown, half, closed = (faces[e][m] for e in range(3))
        cells += [shown, mix(shown, half, .5), half, mix(half, closed, .5), closed]
    save(cells, ART / 'pasha_motion_atlas.png', ROOT / 'scenes/ui/pasha_motion_frames.tres')


if __name__ == '__main__':
    main()
