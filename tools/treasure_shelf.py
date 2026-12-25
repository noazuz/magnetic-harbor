"""Author a natural, conforming seabed shelf for the existing chest sprite.

Use an original packed chart, never a previously warped result. The first 620
rows are the visible foreground, rows 620..785 are untouched occluder data,
and row 786 stores the exact per-column collision heights.
"""
from pathlib import Path
from PIL import Image
import argparse, math

HEIGHT_ROW=786
WORLD_HEIGHT=620
SEDIMENT=(45,77,94,255)
DEEP=(38,68,84,255)
RIDGE=((60,92,106,255),(63,94,105,255),(80,115,120,255))
WATER=(42,76,97,255)

def smooth(t):
    t=max(0.0,min(1.0,t))
    return t*t*(3.0-2.0*t)

def author(src, sprite, packed_out, foreground_out, x=934, center_y=474):
    source=Image.open(src).convert("RGBA")
    chest=Image.open(sprite).convert("RGBA")
    w,h=source.size
    assert (w,h)==(960,787) and chest.size==(32,24)
    old=[source.getpixel((i,HEIGHT_ROW))[0]+256*source.getpixel((i,HEIGHT_ROW))[1] for i in range(w)]
    profile={}
    for sx in range(chest.width):
        opaque=[sy for sy in range(chest.height) if chest.getpixel((sx,sy))[3]]
        if opaque:
            # First ground pixel is directly below the last opaque pixel.
            profile[x-chest.width//2+sx]=center_y-chest.height//2+max(opaque)+1
    left,right=min(profile),max(profile)
    lo=max(0,left-12)
    hi=min(w-1,right+12)
    target=old.copy()
    for i,y in profile.items():
        target[i]=y
    for i in range(lo,left):
        t=smooth((i-lo)/max(1,left-lo))
        target[i]=round(old[i]+(profile[left]-old[i])*t)
    for i in range(right+1,hi+1):
        t=smooth((hi-i)/max(1,hi-right))
        target[i]=round(old[i]+(profile[right]-old[i])*t)
    out=source.copy()
    for sx in range(lo,hi+1):
        before,after=old[sx],target[sx]
        delta=after-before
        # Local vertical remap moves existing textured sediment and old ridge
        # together at the boundary. Fade displacement into deep original art.
        for y in range(max(0,min(before,after)-9),min(WORLD_HEIGHT,max(before,after)+36)):
            distance=y-after
            weight=1.0 if -3<=distance<=12 else (smooth((distance+9)/6) if distance<-3 else smooth((36-distance)/24))
            sy=max(0,min(WORLD_HEIGHT-1,round(y-delta*weight)))
            out.putpixel((sx,y),source.getpixel((sx,sy)))
        # Cover the exact physical soil line along the continuous shelf.
        # A muted irregular silt rim uses only the original terrain palette.
        # No standalone floating platform: the filled pixels join the existing
        # dense sediment below, with subtle variations in the two upper rows.
        if sx in profile or target[sx]!=old[sx]:
            band=(sx//3+sx//7)%5
            top=RIDGE[2] if band==0 else RIDGE[1] if band in (1,3) else RIDGE[0]
            out.putpixel((sx,after),top)
            out.putpixel((sx,after+1),SEDIMENT if band!=0 else RIDGE[0])
            for dy in (2,3,4):
                color=source.getpixel((sx,min(WORLD_HEIGHT-1,before+max(4,dy))))
                if color[:3]==WATER[:3] or color[3]==0:color=SEDIMENT
                out.putpixel((sx,after+dy),color)
        # Encode the same physical contour used in the visible image.
        if before!=after:
            _,_,b,a=source.getpixel((sx,HEIGHT_ROW))
            out.putpixel((sx,HEIGHT_ROW),(after%256,after//256,b,a))
    assert out.crop((0,WORLD_HEIGHT,w,HEIGHT_ROW)).tobytes()==source.crop((0,WORLD_HEIGHT,w,HEIGHT_ROW)).tobytes()
    assert all(target[i]==profile[i] for i in profile)
    # Outside the local region the visible texture remains byte identical.
    assert out.crop((0,0,lo,WORLD_HEIGHT)).tobytes()==source.crop((0,0,lo,WORLD_HEIGHT)).tobytes()
    assert out.crop((hi+1,0,w,WORLD_HEIGHT)).tobytes()==source.crop((hi+1,0,w,WORLD_HEIGHT)).tobytes()
    packed_out.parent.mkdir(parents=True,exist_ok=True)
    foreground_out.parent.mkdir(parents=True,exist_ok=True)
    out.save(packed_out)
    out.crop((0,0,w,WORLD_HEIGHT)).save(foreground_out)
    return profile, target

if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source",type=Path);parser.add_argument("chest",type=Path)
    parser.add_argument("packed_output",type=Path);parser.add_argument("foreground_output",type=Path)
    parser.add_argument("--x",type=int,default=934);parser.add_argument("--center-y",type=int,default=474)
    args=parser.parse_args()
    assert args.source.resolve()!=args.packed_output.resolve(), "Keep original chart separate"
    profile,_=author(args.source,args.chest,args.packed_output,args.foreground_output,args.x,args.center_y)
    print(f"Contact: {len(profile)} opaque sprite columns, y={min(profile.values())}..{max(profile.values())}")
