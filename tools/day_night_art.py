from pathlib import Path
from PIL import Image, ImageColor, ImageDraw
from math import sin,sqrt,exp
import random,re
# Reproducible original harbor sky and celestial sprites, independent of deep-water assets.
SKY_STOPS = [(0,'#7e8ba8'),(.27,'#b09cae'),(.57,'#d4a9aa'),(.81,'#ecc0a5'),(1,'#e3c6ad')]
SKY_WIDTH, SKY_HEIGHT = 960,93
def rgb(c): return ImageColor.getrgb(c) if isinstance(c,str) else c
def mix(a,b,t): return tuple(round(x*(1-t)+y*t) for x,y in zip(rgb(a),rgb(b)))
def slope(t):
 for (a,c),(b,d) in zip(SKY_STOPS,SKY_STOPS[1:]):
  if t<=b: return mix(c,d,max(0,min(1,(t-a)/(b-a))))
 return rgb(SKY_STOPS[-1][1])
def clear_sky_base(scale=3,width=SKY_WIDTH):
 """A neutral atmospheric gradient. Sun disk and halo are deliberately not baked."""
 sky=Image.new('RGB',(width*scale,SKY_HEIGHT*scale)); px=sky.load()
 for yy in range(sky.height):
  y=yy/scale; base=slope(y/SKY_HEIGHT)
  for xx in range(sky.width):
   x=xx/scale
   v=.022*(.5+.5*sin(x*.027+y*.051))
   px[xx,yy]=mix(base,'#d7bbbd',v)
 return sky
def clear_sky_pixel():
 im=clear_sky_base().convert('RGBA').resize((SKY_WIDTH,SKY_HEIGHT),Image.Resampling.BOX)
 px=im.load()
 for y in range(im.height):
  for x in range(im.width):
   n=((x//2*13+y*11+(x//7)*17)%19)/19.0
   px[x,y]=(*tuple(min(255,int((v+n*2.1)/3)*3) for v in px[x,y][:3]),255)
 return im
def sun_art():
 # Single softly dithered warm disk, distinct center and understated outer aureole.
 size=49; c=(size-1)/2; radius=14.6
 im=Image.new('RGBA',(size,size)); p=im.load()
 for y in range(size):
  for x in range(size):
   r=sqrt((x-c)**2+(y-c)**2)
   if r<=radius:
    tint=mix('#ffe6b6','#e6a16e',max(0,min(1,(y-(c-11))/29))*.43)
    if radius-r<1: tint=mix(tint,'#e5a87d',.15)
    p[x,y]=(*tint,255)
   elif r<23:
    a=round(58*exp(-((r-radius)/4.3)**2))
    p[x,y]=(245,183,120,a)
 return im
def moon_art():
 # Full moon remains readable at native pixel size. Irregular maria, no halo blocks.
 size=33;c=(size-1)/2;radius=9.7
 im=Image.new('RGBA',(size,size));p=im.load()
 craters=[(-3,-3,2.8,0.34),(3,2,2.2,0.30),(-4,4,1.7,.25),(2,-4,1.25,.22)]
 for y in range(size):
  for x in range(size):
   dx=x-c;dy=y-c;r=sqrt(dx*dx+dy*dy)
   if r<=radius:
    tint=mix('#f0e9cd','#b7c5ca',max(0,min(1,(dy+9)/19))*.5)
    for cx,cy,cr,a in craters:
     if (dx-cx)**2+(dy-cy)**2<=cr*cr:
      tint=mix(tint,'#819ea9',a)
    p[x,y]=(*tint,255)
   elif r<15:
    p[x,y]=(187,211,220,round(37*exp(-((r-radius)/3.3)**2)))
 return im
def stars_art():
 rng=random.Random(17122026)
 im=Image.new('RGBA',(SKY_WIDTH,SKY_HEIGHT));d=ImageDraw.Draw(im)
 for i in range(82):
  x=rng.randrange(3,SKY_WIDTH-3);y=rng.randrange(3,59)
  a=rng.randrange(80,177);color=(222,229,220,a)
  d.point((x,y),fill=color)
  if i%19==0:
   d.point((x-1,y),fill=(194,212,215,a//3))
   d.point((x+1,y),fill=(194,212,215,a//3))
   d.point((x,y-1),fill=(194,212,215,a//3))
   d.point((x,y+1),fill=(194,212,215,a//3))
 return im
def main():
 root=Path(__file__).resolve().parents[1]
 surface=(root/'scripts/surface_view.gd').read_text(encoding='utf8')
 bay=(root/'scenes/bay.tscn').read_text(encoding='utf8')
 sky_node=re.search(r'var sky_sprite: Sprite2D = \$([^\n]+)',surface)[1]
 section=re.search(r'\[node name="'+re.escape(sky_node)+r'" type="Sprite2D" parent="([^"]+)"\]([\s\S]*?)(?=\n\[node)',bay)
 resource=re.search(r'texture = ExtResource\("([^"]+)"\)',section[2])[1]
 path=re.search(r'\[ext_resource type="Texture2D" path="res://([^"]+)" id="'+re.escape(resource)+r'"\]',bay)[1]
 img=clear_sky_pixel()
 img.save(root/'art/daybreak-sky.png',optimize=True)
 img.save(root/path,optimize=True)
 dst=root/'art/celestial';dst.mkdir(parents=True,exist_ok=True)
 sun_art().save(dst/'sun.png',optimize=True)
 moon_art().save(dst/'moon.png',optimize=True)
 stars_art().save(dst/'stars.png',optimize=True)
 print("Neutral sky regenerated at both source and actual scene path:",path)
if __name__=="__main__":
 main()
