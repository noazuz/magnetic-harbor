"""Extend the harbor's authored timber piles to the terrain actually in the chart.

No world height or seabed pixels are edited; this is an independently composited
foreground. The coordinates describe artwork on the existing one-pixel grid.
"""
from pathlib import Path
from math import sin
import random
from PIL import Image, ImageDraw

WATERLINE = 92
FOREGROUND_ROWS = 166
HEIGHT_ROW = 620 + FOREGROUND_ROWS
PIER_WIDTH = 154
# x at the waterline, width, slight lean over the pile's full length
REAR_PILES = [(30, 2, 1), (55, 2, 1), (78, 2, 1), (102, 2, 1), (122, 2, 1)]
FRONT_PILES = [(22, 4, 1), (49, 4, -1), (80, 4, 1), (109, 4, -1), (129, 4, 1)]


def bed_at(chart, x):
    x = max(0, min(chart.width - 1, int(x)))
    r, g, *_ = chart.getpixel((x, HEIGHT_ROW))
    return r + g * 256


def grade(tone, y):
    # Fine texture stays legible against deep water and disappears into the near silt.
    q = max(0, min(1, (y - WATERLINE) / 210))
    water = (51, 99, 108)
    return (*[round(a*(1-q*.54)+b*q*.54) for a,b in zip(tone,water)],
            round(222-q*31))


def extend_pier(output):
    output = Path(output)
    chart_path = output / 'brasswater.png'
    pier_path = output / 'daybreak-pier.png'
    chart = Image.open(chart_path).convert('RGBA')
    source = Image.open(pier_path).convert('RGBA')
    # Keep the deck, crane, existing shallow braces and the top of the pilings
    # pixel-perfect. Deeper timber, braces, and mud contacts get rebuilt.
    preserve_to = 101
    floor = [bed_at(chart,x) for x in range(PIER_WIDTH)]
    height = max(floor) + 4
    image = Image.new('RGBA', (PIER_WIDTH, height))
    dr = ImageDraw.Draw(image)
    rng = random.Random(391)
    def center_at(x,lean,y):
        t = max(0,min(1,(y-WATERLINE)/max(1,floor[x]-WATERLINE)))
        return round(x + lean*t)
    def timber(x,w,lean,near):
        end = max(floor[max(0,x-4):x+5])
        for y in range(WATERLINE,end+1):
            xx = center_at(x,lean,y)
            # Each post column is clipped individually against the sloping terrain.
            for i in range(w):
                sx = xx+i-w//2+(0 if near else 1)
                if sx<0 or sx>=PIER_WIDTH or y>=floor[sx]:
                    continue
                if near:
                    color = [(68,90,92),(110,132,124),(88,111,111),(53,82,91)][i]
                else:
                    color = [(62,89,96),(78,110,113)][i]
                # Growth bands and worn grain are sparse, not repeated horizontal bar patterns.
                if y%19 in (7,8) and i==1 and near:
                    color = (80,114,100)
                dr.point((sx,y),fill=grade(color,y))

    # Distant row first, then cross-braces and near posts. Multiple bracing levels
    # visually explain how the unusually long piles remain rigid in moving water.
    for x,w,lean in REAR_PILES:
        timber(x,w,lean,False)
    braces = [
        ((22,111),(49,161)), ((49,161),(80,119)),
        ((80,126),(109,176)), ((109,176),(129,141)),
        ((22,191),(49,158)), ((49,205),(80,167)),
        ((80,215),(109,174)), ((109,224),(129,190)),
    ]
    for (x1,y1),(x2,y2) in braces:
        # Brace joins may land just inside their supporting timber at each side.
        count=max(abs(x2-x1),abs(y2-y1))
        for step in range(count+1):
            t=step/count
            x=round(x1+(x2-x1)*t)
            y=round(y1+(y2-y1)*t)
            for dx in (0,1):
                if 0<=x+dx<PIER_WIDTH and y<floor[x+dx]:
                    dr.point((x+dx,y),fill=grade((68,98,102) if dx else (95,117,116),y))
    for x,w,lean in FRONT_PILES:
        timber(x,w,lean,True)
    # Ground contacts follow local bed height pixel for pixel, no floating square end.
    # Narrow silt stains beneath the foot visually tie each timber into the sediment.
    for x,w,lean in REAR_PILES+FRONT_PILES:
        cx=center_at(x,lean,floor[x])
        for dx in range(-w//2-1,w//2+2):
            xx=cx+dx
            if not 0<=xx<PIER_WIDTH:continue
            fy=floor[xx]
            for depth in range(2 if abs(dx)<w//2+1 else 1):
                dr.point((xx,fy+depth),fill=(31,57,68,120-depth*35-abs(dx)*10))
            if abs(dx)==w//2+1:
                dr.point((xx,fy-1), fill=(82,107,107,155))
    image.alpha_composite(source.crop((0,0,PIER_WIDTH,preserve_to)))
    # Above water remains identical; every main pile touches at least one actual
    # ground pixel with meaningful opacity just above its local height.
    assert image.crop((0,0,PIER_WIDTH,WATERLINE)).tobytes()==source.crop((0,0,PIER_WIDTH,WATERLINE)).tobytes()
    for x,w,lean in FRONT_PILES:
        foot=center_at(x,lean,floor[x])
        assert any(image.getpixel((xx,floor[xx]-1))[3]>=160 for xx in range(foot-1,foot+2)),x
    image.save(pier_path,optimize=True)

    # The original legacy packed occluder is still a prefix of the real pier layer.
    # Keep its reserved size and all original water/terrain/physics rows unchanged.
    before=chart.copy()
    foreground=Image.new('RGBA',(chart.width,FOREGROUND_ROWS))
    foreground.alpha_composite(Image.open(output/'daybreak-estuary.png').convert('RGBA'))
    foreground.alpha_composite(image.crop((0,0,PIER_WIDTH,FOREGROUND_ROWS)))
    chart.paste(foreground,(0,HEIGHT_ROW-FOREGROUND_ROWS))
    assert chart.crop((0,0,chart.width,HEIGHT_ROW-FOREGROUND_ROWS)).tobytes()==before.crop((0,0,chart.width,HEIGHT_ROW-FOREGROUND_ROWS)).tobytes()
    assert chart.crop((0,HEIGHT_ROW,chart.width,chart.height)).tobytes()==before.crop((0,HEIGHT_ROW,chart.width,chart.height)).tobytes()
    chart.save(chart_path,optimize=True)

    return image.height


if __name__ == "__main__":
    print("Pier reaches live terrain; height:", extend_pier(Path(__file__).resolve().parents[1]/'art'))
