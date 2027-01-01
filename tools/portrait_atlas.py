"""Shared sheet of the painted speakers: 13 mouths across, 5 eyelids down.

Mouth 0 is closed; then come four openings, each narrow, middle and wide.
Eyelids go from open to closed. Cell number = mouth * 5 + eyelid.
"""
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
LEVELS, WIDTHS, LIDS = 4, 3, 5


def mouths():
    """(opening 0..1, width 0..2) for every mouth of the sheet."""
    return [(0, 1)] + [((level + 1) / LEVELS, width) for level in range(LEVELS) for width in range(WIDTHS)]


def mix(a, b, part):
    """An in-between drawing: every pixel changes colour in its own place."""
    out = Image.blend(a.convert('RGB'), b.convert('RGB'), part)
    out.putalpha(a.getchannel('A'))
    return out


def save(cells, picture, frames):
    w, h = cells[0].size
    sheet = Image.new('RGBA', (w * (len(cells) // LIDS), h * LIDS))
    lines = ['[gd_resource type="SpriteFrames" format=3]\n',
             f'[ext_resource type="Texture2D" path="res://art/ui/portraits/{Path(picture).name}" id="Atlas"]\n']
    for i, cell in enumerate(cells):
        x, y = i // LIDS * w, i % LIDS * h
        sheet.paste(cell, (x, y))
        lines.append(f'[sub_resource type="AtlasTexture" id="Cell_{i}"]\natlas = ExtResource("Atlas")\n'
                     f'region = Rect2({x}, {y}, {w}, {h})\nfilter_clip = true\n')
    each = ', '.join('{\n"duration": 1.0,\n"texture": SubResource("Cell_%d")\n}' % i for i in range(len(cells)))
    lines.append('[resource]\nanimations = [{\n"frames": [' + each + '],\n"loop": false,\n"name": &"face",\n"speed": 10.0\n}]\n')
    sheet.save(picture)
    Path(frames).write_text('\n'.join(lines), encoding='utf8', newline='\n')
