"""Original transparent distant underwater shelf, rendered once offline.

Physical chart metadata is authoritative: every shelf contact is
bed(x)-77 + round(15*sin(x*.014+9)+5*sin(x*.054+9)).
No foreground chart, boat, collider, or game script is modified.
"""
from pathlib import Path
from math import sin, cos, pi, hypot
import json, random, re
from PIL import Image, ImageDraw

ROOT=Path(__file__).resolve().parents[1]
CHART=ROOT/'art/brasswater.png'
OUT=ROOT/'art/scene/далека_мілина.png'
OFFSET=77
def load_bed(chart):
    """Exact per-column depth from encoded R+256*G at row 620+166."""
    encoded_y=620+166
    if chart.width!=960 or chart.height<=encoded_y:
        raise RuntimeError("Depth map row missing")
    px=chart.convert("RGBA").load()
    return [px[x,encoded_y][0]+256*px[x,encoded_y][1] for x in range(chart.width)]
def shelf_y(bed,x):
    x=max(0,min(len(bed)-1,round(x)))
    return bed[x]-OFFSET+round(15*sin(x*.014+9)+5*sin(x*.054+9))
def color(hexcode,a=255):
    s=hexcode.lstrip('#');return tuple(int(s[i:i+2],16) for i in (0,2,4))+(a,)
def blend(a,b,t,alpha):
    return tuple(round(a[i]*(1-t)+b[i]*t) for i in range(3))+(alpha,)
def habitat(im,bed,cx,spread,count,rng):
    """Anchor each rock footprint to its own per-column shelf, never a flat y."""
    d=ImageDraw.Draw(im)
    roots=[cx+rng.randint(-spread,spread) for _ in range(count)]
    for x in roots:
        # Preserve open terrain under both crab habitats and the distant wreck berth.
        if any(abs(x-clear)<8 for clear in (312,494)) or 522<=x<=555:
            continue
        w=rng.randint(5,14);h=rng.randint(3,8)
        rock=color(rng.choice(['#3a5d69','#41656e','#355865','#486975']),217)
        # Each contact follows the same local physical ridge as corals/crabs.
        # Two embedded pixels and a subtle graded contact shadow remove the
        # detached, flat lower edge on steep grades.
        left=max(1,x-w//2);right=min(im.width-2,x+w//2+2)
        if right<=left:
            continue
        half=max(1.0,(right-left)*.5);middle=(left+right)*.5
        for xx in range(max(0,left-2),min(im.width,right+3)):
            local=shelf_y(bed,xx)
            spread_fade=max(0.0,1.0-abs(xx-middle)/(half+2.6))
            for depth in range(5):
                yy=local+depth
                if not 0<=yy<im.height:
                    continue
                before=im.getpixel((xx,yy))
                if before[3]==0:
                    continue
                amount=.20*spread_fade*(1.0-depth/5.0)
                im.putpixel((xx,yy),blend(before,(40,68,80),amount,before[3]))
        crest=[]
        foundation=[]
        for xx in range(left,right+1):
            local=shelf_y(bed,xx)
            u=abs((xx-middle)/half)
            # Irregular, asymmetric wet stone silhouette, without consuming the
            # shared RNG or changing the previously authored coral distribution.
            lobe=max(0.0,1.0-u*u)**.65
            texture=(.88+.10*sin(xx*1.77+x*.33))
            height=max(0,round(h*lobe*texture))
            crest.append((xx,local-height))
            foundation.append((xx,local+2))
        dark=color('#355563',212)
        d.polygon(crest+list(reversed(foundation)),fill=dark)
        if len(crest)>3:
            face=[(xx,yy+1) for xx,yy in crest[1:-1]]
            base=[(xx,shelf_y(bed,xx)+1) for xx,yy in face]
            d.polygon(face+list(reversed(base)),fill=rock)
            # Interrupted wet upper facets; leave the embedded base muted.
            highlight=color('#67858a',173)
            upper=[(xx,yy+1) for xx,yy in crest[1:-1] if yy<=shelf_y(bed,xx)-2]
            for index in range(1,len(upper)):
                a,b=upper[index-1],upper[index]
                if b[0]==a[0]+1 and (b[0]+x)%4!=0:
                    d.line((a,b),fill=highlight,width=1)
            if w>=9:
                xx=x-1
                yy=shelf_y(bed,xx)-max(1,h//3)
                if 0<=yy<im.height:
                    d.point((xx,yy),fill=color('#587780',179))
def fan(im,bed,x,height,width,rng,palette):
    """Fine sea-fan motifs: branching ribs, irregular tips, clear planted stems."""
    y=shelf_y(bed,x)+1
    d=ImageDraw.Draw(im)
    stem,edge,tip=[color(v,a) for v,a in zip(palette,(215,187,174))]
    # one rooted stem and asymmetric fan of slender ribs
    base=(x,y); fork=(x+rng.choice([-1,0,1]),y-height//3)
    d.line((base,fork,(x+1,y-height)),fill=stem,width=2)
    for j in range(5):
        theta=-1.0+0.50*j+rng.uniform(-.14,.14)
        tx=round(x+sin(theta)*width);ty=round(y-height*(.78+.22*cos(theta))+rng.randint(-2,2))
        mid=(round(fork[0]+(tx-fork[0])*.48),round(fork[1]+(ty-fork[1])*.52))
        d.line((fork,mid,(tx,ty)),fill=stem,width=1)
        # two tertiary twigs on each rib, not a continuous silhouette slab
        for sign,fraction in [(-1,.45),(1,.70)]:
            bx=round(mid[0]+(tx-mid[0])*fraction);by=round(mid[1]+(ty-mid[1])*fraction)
            length=rng.randint(3,6)
            end=(bx+sign*length,by-rng.randint(2,5))
            d.line(((bx,by),(bx+sign*2,by-1),end),fill=edge,width=1)
            d.point(end,fill=tip)
        d.point((tx,ty),fill=tip)
    d.line((x-2,y,x+3,y),fill=color('#456775',200))
def polyp(im,bed,x,height,rng,palette):
    d=ImageDraw.Draw(im);y=shelf_y(bed,x)
    low,mid,high=[color(v,a) for v,a in zip(palette,(208,198,186))]
    for j in range(3):
        ox=x+rng.randint(-4,4);hy=height+rng.randint(-4,3)
        p=(ox,y-1);q=(ox+rng.choice([-2,1,2]),y-hy//2);r=(q[0]+rng.randint(-2,2),y-hy)
        d.line((p,q,r),fill=low,width=2)
        d.line((q,r),fill=mid,width=1)
        d.rectangle((r[0]-1,r[1]-1,r[0]+1,r[1]),fill=high)
        if hy>15:
            sp=(q[0]+rng.choice([-4,4]),q[1]-4)
            d.line((q,sp),fill=mid,width=1);d.point(sp,fill=high)
def main():
    chart=Image.open(CHART)
    bed=load_bed(chart)
    w,h=960,620
    shelf=[shelf_y(bed,x) for x in range(w)]
    rng=random.Random(60322)
    im=Image.new("RGBA",(w,h))
    p=im.load()
    # Continuous graded sediment bank: not an isolated slab. It merges down
    # into original water and behind the closer bed, ending at zero alpha.
    for x in range(w):
        start=shelf[x]
        for y in range(max(0,start),min(h,start+100)):
            depth=y-start
            t=min(1,depth/95.0)
            eased=t*t*(3-2*t)
            grain=(rng.randrange(-3,4) if depth<29 else rng.randrange(-1,2))
            ridge=sin(x*.072+depth*.11)*2+sin(x*.026-depth*.13)*1.5
            top=(57,88,99);bottom=(35,66,84)
            rgbv=[max(0,min(255,round(top[i]*(1-t)+bottom[i]*t+grain+ridge))) for i in range(3)]
            alpha=round(182*(1-eased))
            if depth==0:
                rgbv=[77,111,118];alpha=192
            elif depth==1:
                rgbv=[61,92,102];alpha=188
            p[x,y]=(*rgbv,alpha)
    d=ImageDraw.Draw(im)
    # Offsets follow the same physical shelf line, like short sediment laminations.
    for x in range(5,w-9,11):
        if rng.random()>.63:continue
        width=rng.randint(3,10);drop=rng.randint(3,19)
        d.line([(xx,shelf[xx]+drop) for xx in range(x,min(w,x+width))],fill=color('#72908f',rng.randrange(45,83)),width=1)
    for x in range(8,w-8,7):
        if rng.random()>.24:continue
        y=shelf[x]+rng.randint(6,25)
        if 0<=y<h:
            d.point((x,y),fill=color('#88a19c',rng.randint(65,102)))
    # Named ecological patches (corals lean into rear shelf). Sparse, not carpeted.
    clusters=[(119,23,4),(219,26,6),(300,31,8),(388,18,5),(490,31,8),(561,35,9),(660,24,6),(768,23,6),(870,26,6)]
    for cx,spread,count in clusters:habitat(im,bed,cx,spread,count,rng)
    fan_palettes=[('#405e71','#64758d','#89939e'),('#496d70','#628888','#a0aaa3'),('#4c627c','#748198','#a09aac')]
    fans=[(104,23,10),(128,17,7),(207,22,10),(228,29,12),(281,29,12),(300,22,11),(330,23,9),
          (382,17,9),(473,26,12),(482,16,7),(510,26,10),(560,29,12),(579,20,8),
          (644,19,9),(671,26,12),(754,29,13),(778,17,7),(857,22,10),(891,27,11)]
    for i,(x,height,width) in enumerate(fans):fan(im,bed,x,height,width,rng,fan_palettes[i%len(fan_palettes)])
    for i,(x,height) in enumerate([(145,10),(220,12),(289,13),(337,12),(397,10),(463,12),(515,12),(569,13),(596,10),(688,12),(765,10),(883,12)]):
        polyp(im,bed,x,height,rng,fan_palettes[(i+1)%len(fan_palettes)])
    OUT.parent.mkdir(parents=True,exist_ok=True)
    im.save(OUT,optimize=True)
    print("Generated",OUT.name,"world size",im.size,"contact positions",
          {x:shelf[x] for x in (300,312,490,494,540,560)})
if __name__=="__main__":main()
