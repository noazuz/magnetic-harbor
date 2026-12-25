"""Extend the harbor's authored timber piles to the terrain actually in the chart.

No world height or seabed pixels are edited; this is an independently composited
foreground. The coordinates describe artwork on the existing one-pixel grid.
"""
from pathlib import Path
from math import sin
import random
from PIL import Image, ImageDraw

WATERLINE = 92
DECK_BOTTOM = 86
FOREGROUND_ROWS = 166
HEIGHT_ROW = 620 + FOREGROUND_ROWS
PIER_WIDTH = 154
# x at the waterline, width, slight lean over the pile's full length
REAR_PILES = [(14, 2, 0), (70, 3, 0), (112, 2, 0)]
FRONT_PILES = [(5, 5, 0), (24, 6, 0), (57, 7, 0), (92, 6, 0), (129, 6, 0)]


def bed_at(chart, x):
    x = max(0, min(chart.width - 1, int(x)))
    r, g, *_ = chart.getpixel((x, HEIGHT_ROW))
    return r + g * 256


def grade(tone, y):
    # Fine texture stays legible against deep water and disappears into the near silt.
    q = max(0, min(1, (y - WATERLINE) / 210))
    water = (43, 80, 91)
    return (*[round(a*(1-q*.54)+b*q*.54) for a,b in zip(tone,water)],
            round(228-q*22))


def extend_pier(output):
    output = Path(output)
    chart_path = output / 'brasswater.png'
    pier_path = output / 'daybreak-pier.png'
    chart = Image.open(chart_path).convert('RGBA')
    source = Image.open(pier_path).convert('RGBA')
    # Keep the deck, crane and all above-water pixels unchanged. Beneath the
    # surface replace the floating bank, timbers, braces and silt contacts.
    preserve_to = DECK_BOTTOM
    floor = [bed_at(chart,x) for x in range(PIER_WIDTH)]
    height = max(floor) + 4
    image = Image.new('RGBA', (PIER_WIDTH, height))
    dr = ImageDraw.Draw(image)
    rng = random.Random(391)
    def center_at(x,lean,y):
        t = max(0,min(1,(y-WATERLINE)/max(1,floor[x]-WATERLINE)))
        return round(x + lean*t)
    def paint(x,y,tone,opacity=None):
        if 0 <= x < PIER_WIDTH and DECK_BOTTOM <= y < floor[x]:
            color=grade(tone,y)
            if y < WATERLINE:
                # Dry upper wood uses the warm deck palette; wet tint is added
                # dynamically only at the moving waterline.
                color=(round(tone[0]*1.12),round(tone[1]*.95),round(tone[2]*.75),255)
            if opacity is not None:
                color=(*color[:3],opacity)
            dr.point((x,y),fill=color)

    def timber(x,w,lean,near):
        end=max(floor[max(0,x-4):x+5])
        grain_phase=rng.randrange(37)
        for y in range(DECK_BOTTOM,end+1):
            xx=center_at(x,lean,y)
            # Small tapered silhouettes and grain give actual old timber rather
            # than the previous mass of uniformly straight striped columns.
            width=max(2,w-int(near and w>=5 and y-WATERLINE>0.68*(floor[x]-WATERLINE)))
            for i in range(width):
                sx=xx+i-width//2+(0 if near else 1)
                if not 0<=sx<PIER_WIDTH or y>=floor[sx]: continue
                if near:
                    edge=i==0 or i==width-1
                    t=(i/max(1,width-1))
                    tone=(53,71,76) if edge else (122,122,94) if t<.48 else (85,96,82)
                    if not edge and (y+grain_phase)%23 in (5,6,7):
                        tone=(95,105,91) if i%2 else (64,82,78)
                    if (y+grain_phase)%43==0 and i==1:
                        tone=(124,131,110)
                else:
                    tone=(38,65,77) if i==0 else (62,90,94)
                paint(sx,y,tone, None if near else 160)

    def beam(x1,y1,x2,y2,near=True,thickness=2):
        count=max(abs(x2-x1),abs(y2-y1))
        for step in range(count+1):
            t=step/max(1,count)
            x=round(x1+(x2-x1)*t); y=round(y1+(y2-y1)*t)
            for k in range(thickness):
                tone=(105,115,97) if k==0 else (59,79,81)
                if not near: tone=(66,91,93)
                paint(x,y+k,tone,None if near else 145)

    # There is no continuous masonry wall. The house's load is carried on a
    # closely grouped pair of timbers and the water behind them shows through.
    # Slightly recessed piles and short braces remain less prominent.
    for x,w,lean in REAR_PILES: timber(x,w,lean,False)
    for x1,y1,x2,y2 in [(14,106,70,142),(70,129,112,101)]:
        beam(x1,y1,x2,y2,False,2)
    # Under-deck girder and rustic knee-braces. Different brace orientations
    # and spacing are intentional; they support the deck without a full-height
    # visual lattice in the playable foreground.
    beam(0,DECK_BOTTOM,134,DECK_BOTTOM,True,2)
    for x1,y1,x2,y2 in [
        (5,100,24,124),(24,125,57,100),(57,106,92,140),
        (92,140,129,101),
        (24,166,57,146),(57,167,92,190),(92,190,129,158),
    ]:
        beam(x1,y1,x2,y2,True,2)
    for x,w,lean in FRONT_PILES:
        timber(x,w,lean,True)
        # Rusted collars and old nails at the major join, not repeated stripes.
        for y in (WATERLINE+6+(x%3), WATERLINE+32+(x%4)):
            xx=center_at(x,lean,y)
            for i in range(-w//2,w//2+1):
                paint(xx+i,y,(73,83,78))
                paint(xx+i,y+1,(91,100,88))
            paint(xx-1,y,(128,130,106))

    # Small irregular rocks and silt contact keep the poles planted. The pier
    # has no deep masonry wall, and the stones taper into the actual seabed.
    for x,w,lean in REAR_PILES+FRONT_PILES:
        cx=center_at(x,lean,floor[x]); near=w>=4
        radius=5 if near else 2
        for dx in range(-radius,radius+1):
            xx=cx+dx
            if not 0<=xx<PIER_WIDTH: continue
            fy=floor[xx]
            thickness=max(1,(5 if near else 2)-abs(dx)+rng.choice((0,0,1)))
            for depth in range(1,thickness+1):
                yy=fy-depth
                tone=(70,96,99) if depth>1 else (45,71,81)
                if depth==thickness: tone=(97,115,108)
                paint(xx,yy,tone)
            dr.point((xx,fy),fill=(32,54,62,max(0,105-abs(dx)*13)))
    image.alpha_composite(source.crop((0,0,PIER_WIDTH,preserve_to)))
    # Deck and all art above its underside remain identical; every main pile touches at least one actual
    # ground pixel with meaningful opacity just above its local height.
    assert image.crop((0,0,PIER_WIDTH,DECK_BOTTOM)).tobytes()==source.crop((0,0,PIER_WIDTH,DECK_BOTTOM)).tobytes()
    for x,w,lean in FRONT_PILES:
        foot=center_at(x,lean,floor[x])
        assert any(image.getpixel((xx,floor[xx]-1))[3]>=160 for xx in range(foot-1,foot+2)),x
    image.save(pier_path,optimize=True)
    scene_path = output/'scene'/'пірс.png'
    if scene_path.exists():
        image.save(scene_path,optimize=True)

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
