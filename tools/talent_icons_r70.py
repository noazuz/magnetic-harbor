from PIL import Image, ImageDraw
from pathlib import Path
from collections import deque
import argparse
ROOT=Path(__file__).resolve().parents[1]
parser=argparse.ArgumentParser()
parser.add_argument('source',nargs='?',type=Path,default=ROOT.parent/'Magnetic Harbor Art R69'/'R70-Talent-Icons.png')
args=parser.parse_args()
im=Image.open(args.source).convert('RGBA')
# Precisely matched gutters across each independently rendered row.
xb=[
 [0,300,598,886,1205,1492,1774],
 [0,295,588,882,1183,1485,1774],
 [0,307,583,881,1179,1480,1774]
]
yb=[(0,303),(310,587),(598,887)]
TILE=24
atlas=Image.new('RGBA',(TILE*6,TILE*3))
def trim(im):
 a=im.getchannel('A').point(lambda v:0 if v<15 else v)
 im.putalpha(a)
 # Tiny foreign edge components from neighboring rows are not part of an icon.
 # Native illustrations are one clear object with any purposeful glow retained.
 px=a.load();w,h=im.size
 seen=bytearray(w*h);mask=Image.new('L',im.size);rm=mask.load()
 for y in range(h):
  for x in range(w):
   if seen[y*w+x] or px[x,y]<28:continue
   seen[y*w+x]=1;q=deque([(x,y)]);points=[];miny=y;maxy=y
   while q:
    u,v=q.popleft();points.append((u,v));miny=min(miny,v);maxy=max(maxy,v)
    for nx,ny in [(u-1,v),(u+1,v),(u,v-1),(u,v+1)]:
     if 0<=nx<w and 0<=ny<h and px[nx,ny]>=28 and not seen[ny*w+nx]:
      seen[ny*w+nx]=1;q.append((nx,ny))
   if len(points)<400 and (miny<5 or maxy>h-6) and maxy-miny<15:
    for u,v in points:rm[u,v]=255
 a=Image.composite(Image.new('L',im.size,0),a,mask)
 im.putalpha(a)
 b=a.point(lambda v:255 if v>35 else 0).getbbox()
 if b: im=im.crop((max(0,b[0]-2),max(0,b[1]-2),min(im.width,b[2]+2),min(im.height,b[3]+2)))
 return im
for row in range(3):
 for col in range(6):
  part=trim(im.crop((xb[row][col],yb[row][0],xb[row][col+1],yb[row][1])))
  ratio=min((TILE-2)/part.width,(TILE-2)/part.height)
  size=(max(1,round(part.width*ratio)),max(1,round(part.height*ratio)))
  part=part.convert('RGBa').resize(size,Image.Resampling.LANCZOS).convert('RGBA')
  native=Image.new('RGBA',(TILE,TILE))
  native.alpha_composite(part,((TILE-size[0])//2,(TILE-size[1])//2))
  atlas.alpha_composite(native,(TILE*col,TILE*row))
atlas.save(ROOT/'art/ui/talent/glyphs_r70.png',optimize=True)
preview=Image.new('RGBA',(6*96,3*96),'#142632')
preview.alpha_composite(atlas.resize(preview.size,Image.Resampling.NEAREST))
preview.save(args.source.parent/'R70-native-icons-preview.png')
print('Native icon atlas',atlas.size,'18 crisp 24px cells')

