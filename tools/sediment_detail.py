"""Bake quiet, deterministic sediment detail only into the solid seabed.
The collision/height chart, existing seabed lip, water, scene decorations and
packed foreground rows are immutable. No runtime nodes or per-frame work.
"""
from pathlib import Path
from math import sin, pi, cos
import random
from PIL import Image, ImageDraw

WORLD_HEIGHT = 620
HEIGHT_ROW = 786
GROUND = (38, 68, 84, 255)
KEEP_SURFACE = 16


def smooth(a, b, n):
    t = max(0.0, min(1.0, (n-a)/(b-a)))
    return t*t*(3.0-2.0*t)


def tone(offset):
    return (GROUND[0]+offset, GROUND[1]+offset, GROUND[2]+round(offset*.85), 255)


def bake(art):
    art = Path(art)
    packed = Image.open(art/'brasswater.png').convert('RGBA')
    world = packed.crop((0,0,packed.width,WORLD_HEIGHT))
    original=world.copy()
    w,h=world.size
    floor=[packed.getpixel((x,HEIGHT_ROW))[0]+256*packed.getpixel((x,HEIGHT_ROW))[1] for x in range(w)]
    # Only the unpainted, flat base colour well inside the solid ground is eligible.
    # Existing stones, ripples, coral, front silhouettes, sky and all wet pixels
    # retain their exact bytes and the ground edge remains crisp.
    mask=Image.new('L',(w,h))
    pixels=original.load(); m=mask.load(); out=world.load()
    for x in range(w):
        for y in range(max(0,floor[x]+KEEP_SURFACE),h):
            if pixels[x,y]!=GROUND: continue
            m[x,y]=255
            fade=smooth(KEEP_SURFACE,48,y-floor[x])
            broad=sin(x*.024+y*.018)*sin(y*.027-x*.013)
            fold=y-x*.19+12*sin(x*.021)+5*sin(x*.064+y*.013)
            strata=sin(fold*.185)+.36*sin(fold*.43+sin(x*.055))
            broken=smooth(-.52,.68,sin(x*.044)+.46*sin(y*.049+x*.019))
            offset=round(fade*(broad*4.8+strata*2.7*broken)/2)*2
            out[x,y]=tone(max(-6,min(6,offset)))
    # A sparse selection of irregular, partially buried stones. Large rocks use
    # broad dark facets; smaller chips echo the existing pixel sediment palette
    # without resembling visible collectible items in the water.
    rng=random.Random(8824)
    stones=Image.new('RGBA',(w,h)); draw=ImageDraw.Draw(stones)
    for _ in range(280):
        x=rng.randrange(w)
        y=rng.randrange(max(0,floor[x]+36),h) if floor[x]+36<h else h-1
        if not m[x,y]: continue
        rx=rng.choice((4,5,6,7,9,11,15,19,24)); ry=max(2,round(rx*rng.uniform(.28,.54)))
        # Vary bevel angles, inclination and silhouette individually.
        lean=rng.uniform(-.18,.18)
        points=[]
        for k in range(7):
            a=2*pi*k/7 + rng.uniform(-.14,.14)
            radius=rng.uniform(.79,1.1)
            dx=round(cos(a)*rx*radius); dy=round(sin(a)*ry*radius+dx*lean)
            points.append((x+dx,y+dy))
        dark=rng.choice((-8,-7,-6,-5)); body=rng.choice((-3,-2,0,2))
        draw.polygon([(xx,yy+1) for xx,yy in points],fill=tone(dark))
        draw.polygon(points,fill=tone(body))
        # A broken upper facet with no luminous outline or sharp isolated object.
        upper=sorted(points,key=lambda q:q[1])[:3]
        upper.sort()
        if len(upper)==3:
            a,b,c=upper
            draw.polygon([a,b,c,(round(x-rx*.15),y)],fill=tone(rng.choice((3,4,5,6))))
        if rx>=11 and rng.random()<.7:
            draw.line([(round(x-rx*.54),y+1),(x,y-1),(round(x+rx*.33),y-2)],fill=tone(-4),width=1)
        # Embedded gravel around the larger rock, small dark/bright grain clusters.
        if rng.random()<.64:
            for n in range(rng.randint(1,4)):
                xx=x+rng.randint(-rx-7,rx+7); yy=y+rng.randint(-ry-5,ry+5)
                draw.line((xx,yy,xx+rng.randint(1,3),yy),fill=tone(rng.choice((-5,-4,3,4))),width=1)
    allowed=mask.copy()
    stone_alpha=stones.getchannel('A')
    from PIL import ImageChops
    allowed=ImageChops.multiply(allowed,stone_alpha)
    world.paste(stones,(0,0),allowed)
    # Guard every single changed pixel against the physical ground mask.
    for y in range(h):
        for x in range(w):
            if world.getpixel((x,y))!=original.getpixel((x,y)):
                assert y>=floor[x]+KEEP_SURFACE and original.getpixel((x,y))==GROUND
    packed.paste(world,(0,0))
    packed.save(art/'brasswater.png',optimize=True)
    world.save(art/'scene'/'морське_дно.png',optimize=True)
    return world


if __name__ == '__main__':
    bake(Path(__file__).resolve().parents[1]/'art')
