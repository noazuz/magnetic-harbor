from pathlib import Path
from PIL import Image, ImageOps, ImageDraw, ImageEnhance
import argparse
from collections import deque
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'art/ui/talent'
parser=argparse.ArgumentParser(description="Pack 3 original illustrated skill sheets into stable 6x3 game atlases.")
parser.add_argument("source", nargs="?", type=Path, default=ROOT.parent/'Magnetic Harbor Art R69')
a=parser.parse_args()
names=['Magnet','Explorer','Merchant']
# Bounds are intentionally authored around each actual illustration; the generator
# didn't produce mathematically equal rows, and the atlas must never include a neighbor.
bounds=[
 [(0,0,812,318),(820,0,1635,321),(0,330,812,636),(820,332,1635,636),(0,649,812,962),(820,649,1635,962)],
 [(0,0,879,288),(896,0,1774,292),(0,300,879,583),(896,302,1774,583),(0,595,879,887),(896,595,1774,887)],
 [(0,0,890,286),(900,0,1797,287),(0,295,890,573),(900,297,1797,568),(0,578,890,875),(900,579,1797,875)]
]
# Icon crop focal points intentionally retain one recognizable form, not a
# shrunken wide illustration. All bounds refer to the same authorized source sheets.
focus=[
 [(276,8,572,214),(947,60,1320,309),(272,365,620,635),(953,336,1430,635),(213,660,638,907),(1008,652,1454,935)],
 [(268,0,606,278),(1010,0,1485,284),(378,319,552,578),(1107,312,1463,568),(58,601,496,887),(1115,602,1347,872)],
 [(224,22,713,280),(1175,4,1505,281),(58,319,415,567),(1060,301,1607,565),(127,592,784,861),(1005,602,1659,871)]
]
def clean(im):
 im=im.convert('RGBA')
 alpha=im.getchannel('A').point(lambda v:0 if v<10 else v)
 im.putalpha(alpha)
 bbox=alpha.point(lambda v:255 if v>40 else 0).getbbox()
 if bbox:
  x0,y0,x1,y1=bbox
  im=im.crop((max(0,x0-3),max(0,y0-3),min(im.width,x1+3),min(im.height,y1+3)))
 return im
def fit(im,size,pad):
 im=clean(im)
 inner=(size[0]-pad*2,size[1]-pad*2)
 ratio=min(inner[0]/im.width,inner[1]/im.height)
 dims=(max(1,round(im.width*ratio)),max(1,round(im.height*ratio)))
 # Premultiplied filtering prevents saturated transparent edge color from bleeding.
 im=im.convert('RGBa').resize(dims,Image.Resampling.LANCZOS).convert('RGBA')
 dst=Image.new('RGBA',size)
 dst.alpha_composite(im,((size[0]-dims[0])//2,(size[1]-dims[1])//2))
 return dst
def clean_edge_specks(im):
 alpha=im.getchannel('A')
 w,h=im.size; data=alpha.load()
 seen=bytearray(w*h)
 edge=alpha.point(lambda v:255 if v>=22 else 0).getbbox() or (0,0,w,h)
 remove=Image.new('L',(w,h))
 rm=remove.load()
 for y in range(h):
  for x in range(w):
   at=y*w+x
   if seen[at] or data[x,y]<22:continue
   seen[at]=1;q=deque([(x,y)]);points=[];ylo=y;yhi=y; xlo=x;xhi=x
   while q:
    u,v=q.popleft();points.append((u,v));ylo=min(ylo,v);yhi=max(yhi,v);xlo=min(xlo,u);xhi=max(xhi,u)
    for nx,ny in [(u-1,v),(u+1,v),(u,v-1),(u,v+1)]:
     if 0<=nx<w and 0<=ny<h and data[nx,ny]>=22 and not seen[ny*w+nx]:
      seen[ny*w+nx]=1;q.append((nx,ny))
   if len(points)<450 and (ylo<edge[1]+4 or yhi>edge[3]-6) and (yhi-ylo<10):
    for u,v in points:
     for yy in range(max(0,v-1),min(h,v+2)):
      for xx in range(max(0,u-1),min(w,u+2)):rm[xx,yy]=255
 dst=im.copy()
 dst.putalpha(Image.composite(Image.new('L',(w,h),0),alpha,remove))
 return dst

atlas=Image.new('RGBA',(432*6,168*3))
icons=Image.new('RGBA',(32*6,32*3))
for row,name in enumerate(names):
 im=Image.open(a.source/f'R69-{name}-Art.png').convert('RGBA')
 for col in range(6):
  illustration=clean_edge_specks(fit(im.crop(bounds[row][col]), (432,168),4))
  atlas.alpha_composite(illustration,(col*432,row*168))
  sm=fit(im.crop(focus[row][col]),(32,32),1)
  aa=sm.getchannel("A");sm=ImageEnhance.Brightness(sm.convert("RGB")).enhance(1.18).convert("RGBA");sm.putalpha(aa)
  icons.alpha_composite(sm,(col*32,row*32))
atlas.save(OUT/'journal_illustrations_r69.png',optimize=True)
icons.save(OUT/'glyphs_r69.png',optimize=True)
# Diagnostic contact sheets are intentionally outside shipped project.
back=Image.new('RGBA',atlas.size,(238,215,173,255));back.alpha_composite(atlas)
back.convert("RGB").save(a.source/'R69-atlas-proof.png')
preview=Image.new('RGBA',(6*64,3*64),'#12252e')
preview.alpha_composite(icons.resize(preview.size,Image.Resampling.NEAREST))
preview.save(a.source/'R69-small-icons-proof.png')
print('Packed',atlas.size,icons.size)

