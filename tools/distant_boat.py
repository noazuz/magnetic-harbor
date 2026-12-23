"""Weathered wooden rowboat on a distant marine ridge, never foreground loot.

The sprite has a 40 x 16 world-pixel canvas and a low, irregular keel centred
at its bottom edge. The scene positions the bottom centre against the shelf.
Native pixel art only: no scaling, filters or changes to marine collision.
"""
from pathlib import Path
from PIL import Image, ImageDraw

WIDTH = 40
HEIGHT = 16
NAME = '\u0434\u0430\u043b\u0435\u043a\u0438\u0439_\u0447\u043e\u0432\u0435\u043d.png'


def paint_distant_boat(output):
    art = Image.new('RGBA', (WIDTH, HEIGHT))
    d = ImageDraw.Draw(art)

    # Broken-down stern on the left; raised pointed bow on the right.
    # The deep, irregular keel and open cavity read as a real wooden hull.
    d.polygon([(2,7),(5,5),(10,7),(16,8),(24,7),(31,5),(36,3),
               (38,4),(37,7),(34,10),(29,13),(24,15),(14,15),
               (8,13),(4,10)], fill='#3c5359')
    # Far gunwale, blackened interior and broken transom.
    d.polygon([(4,6),(8,7),(15,8),(23,7),(31,5),(35,4),(33,7),
               (28,9),(21,10),(13,10),(7,9)], fill='#62716c')
    d.polygon([(6,7),(11,8),(16,9),(23,8),(30,6),(32,6),(30,8),
               (24,10),(17,11),(11,10),(7,9)], fill='#394f56')
    d.line([(4,6),(8,7),(15,8),(23,7),(31,5),(35,4)], fill='#8b8878')
    # Two remaining transverse seats in the visible open hull.
    d.polygon([(11,8),(13,8),(16,11),(13,11)], fill='#6c796d')
    d.line([(11,8),(13,8),(15,10)], fill='#92917e')
    d.polygon([(23,7),(25,7),(28,9),(25,10)], fill='#606e65')
    d.line([(23,7),(25,7),(27,9)], fill='#858775')
    # Near side strakes follow the true curved hull; aged plank ends are offset.
    d.polygon([(4,9),(8,10),(14,11),(21,11),(28,9),(34,7),(37,5),
               (35,9),(30,12),(24,14),(14,15),(9,13),(6,11)], fill='#6b7469')
    d.line([(5,9),(9,10),(15,11),(21,11),(28,9),(34,7),(37,5)], fill='#97917a')
    d.line([(8,12),(14,13),(20,13),(26,12),(32,10)], fill='#4b6263')
    d.line([(13,14),(23,14),(29,12)], fill='#516665')
    d.line([(13,11),(15,11),(17,12)], fill='#7c7d6c')
    d.line([(26,10),(28,10),(31,8)], fill='#827e69')
    d.point((10,11),fill='#89907a')
    d.point((19,12),fill='#798675')
    # Splintered stern edge and bow knee, not ornamental rails.
    d.line([(3,6),(3,8),(5,10)], fill='#69766a')
    d.point((3,6),fill='#9b8c76')
    d.line([(35,4),(36,3),(37,4),(36,7)], fill='#716e60')
    # A snapped oar leans inside the hull at a shallow angle.
    d.line([(18,9),(16,7),(14,5),(12,3)], fill='#737d70')
    d.polygon([(11,2),(12,1),(15,4),(14,5),(12,4)], fill='#748278')
    d.line([(12,2),(14,4)],fill='#8c8f7c')
    # Restrained marine growth adheres to wood, not an unrelated floating glow.
    d.line([(7,10),(7,8),(6,7)],fill='#638373')
    d.point((6,8),fill='#7d9482')
    d.line([(29,12),(30,10),(30,8)],fill='#638274')
    d.point((31,9),fill='#809586')
    d.point((16,14),fill='#678177')
    d.point((23,14),fill='#6a8576')
    d.point((9,12),fill='#688578')
    output = Path(output)
    output.mkdir(exist_ok=True)
    art.save(output / NAME, optimize=True)
    return art


if __name__ == '__main__':
    paint_distant_boat(Path(__file__).resolve().parents[1] / 'art/scene')
