from PIL import Image, ImageDraw
from pathlib import Path
import math
ROOT=Path(__file__).resolve().parents[1]
DEST=ROOT/'art/ui/talent'
DEST.mkdir(parents=True,exist_ok=True)
# Native 32x32 glyphs: common ink outline, brush-metal highlights, nautical palette.
INK='#091820';SHADOW='#172e39';STEEL='#527d88';TEAL='#7fb2a9';LIGHT='#e9d9b2';COPPER='#ad7048';GOLD='#e4b772';BRONZE='#73503e';PALE='#a9c9ba';BLUE='#507899'
def canvas():
 im=Image.new('RGBA',(32,32));return im,ImageDraw.Draw(im)
def p(d,pts,c,outline=INK,w=1):
 d.polygon(pts,fill=c,outline=outline,width=w)
def line(d,pts,c,w=1):d.line(pts,fill=c,width=w)
def rect(d,b,c,outline=INK,w=1):d.rectangle(b,fill=c,outline=outline,width=w)
def ell(d,b,c,outline=INK,w=1):d.ellipse(b,fill=c,outline=outline,width=w)
def coin(d,x,y,r=7):
 ell(d,(x-r,y-r,x+r,y+r),BRONZE,INK,1)
 ell(d,(x-r+1,y-r,x+r-1,y+r-2),GOLD,BRONZE,1)
 d.arc((x-r+3,y-r+2,x+r-3,y+r-4),198,310,fill=LIGHT,width=1)
 line(d,[(x,y-r+3),(x,y+r-5)],COPPER,1)
def helm(d,cx=16,cy=16):
 ell(d,(cx-12,cy-12,cx+12,cy+12),SHADOW,INK,2)
 for a in range(0,360,45):
  t=math.radians(a); u=(round(cx+14*math.cos(t)),round(cy+14*math.sin(t)));v=(round(cx+5*math.cos(t)),round(cy+5*math.sin(t)))
  line(d,[v,u],GOLD,3);line(d,[v,u],LIGHT,1)
 ell(d,(cx-8,cy-8,cx+8,cy+8),None,COPPER,2);ell(d,(cx-3,cy-3,cx+3,cy+3),TEAL,INK,1)
def magnet(d,x=16,y=17,scale=1):
 # Original game's round steel/copper weight and eye.
 p(d,[(x-4,y-9),(x-5,y-13),(x-2,y-16),(x+3,y-16),(x+5,y-13),(x+4,y-9)],STEEL)
 rect(d,(x-2,y-13,x+2,y-10),INK,INK)
 p(d,[(x-8,y-8),(x+7,y-8),(x+11,y-4),(x+11,y+5),(x+7,y+9),(x-7,y+9),(x-11,y+5),(x-11,y-4)],TEAL,INK,1)
 p(d,[(x-10,y),(x+10,y),(x+10,y+5),(x+7,y+8),(x-7,y+8),(x-10,y+5)],COPPER,INK,1)
 line(d,[(x-8,y-3),(x-5,y-6),(x+3,y-6)],LIGHT,1)
 line(d,[(x-8,y+2),(x+5,y+2)],GOLD,1)
 line(d,[(x-5,y+8),(x+5,y+8)],PALE,1)
def spool(d,x=16,y=16):
 rect(d,(x-8,y-7,x+8,y+7),COPPER,INK,2)
 ell(d,(x-12,y-10,x-3,y+10),GOLD,INK,2)
 ell(d,(x+3,y-10,x+12,y+10),GOLD,INK,2)
 rect(d,(x-5,y-7,x+5,y+7),SHADOW,INK)
 for yy in range(y-6,y+7,3):line(d,[(x-5,yy),(x+5,yy)],TEAL,2)
 line(d,[(x-11,y-4),(x-11,y+3)],LIGHT,1)
def arrow(d,pts,head,c=LIGHT,w=2):
 line(d,pts,INK,w+2);line(d,pts,c,w);p(d,head,c,INK)
def chest(d,x=16,y=17):
 p(d,[(x-11,y-3),(x-9,y-8),(x+9,y-8),(x+11,y-3),(x+11,y+10),(x-11,y+10)],COPPER,INK,2)
 rect(d,(x-11,y-2,x+11,y+2),GOLD,INK)
 rect(d,(x-2,y-2,x+2,y+5),LIGHT,INK)
 line(d,[(x-8,y+7),(x+8,y+7)],BRONZE,2)
icons=[]
# 1 magnet pull
im,d=canvas();magnet(d,16,17);line(d,[(4,22),(2,24),(4,27)],GOLD,1);line(d,[(28,22),(30,24),(28,27)],GOLD,1);icons.append(im)
# 2 steady hand, engraved wheel
im,d=canvas();helm(d);icons.append(im)
# 3 sure grip, clasp/chain
im,d=canvas();p(d,[(5,10),(9,4),(20,4),(25,9),(25,16),(21,22),(14,22),(11,18),(17,18),(20,15),(20,10),(18,8),(11,8),(8,12),(8,17),(4,17)],GOLD,INK,2);p(d,[(6,16),(11,10),(18,10),(21,14),(15,14),(12,17),(12,22),(14,24),(21,24),(24,20),(24,15),(28,15),(28,23),(23,28),(12,28),(6,23)],TEAL,INK,2);icons.append(im)
# 4 swift reel
im,d=canvas();spool(d,15,18); arrow(d,[(19,4),(26,5),(27,11)],[(24,9),(29,14),(31,7)],LIGHT,2);icons.append(im)
# 5 wide sweep
im,d=canvas();magnet(d,16,12);d.arc((1,10,31,30),10,170,fill=GOLD,width=2);d.arc((5,9,27,26),12,168,fill=TEAL,width=1);line(d,[(8,29),(24,29)],LIGHT,1);icons.append(im)
# 6 Ironheart
im,d=canvas();p(d,[(16,2),(29,7),(28,20),(24,26),(16,31),(8,26),(4,20),(3,7)],COPPER,INK,2);p(d,[(16,5),(26,9),(25,19),(21,25),(16,28),(11,25),(7,19),(6,9)],SHADOW,GOLD,1);p(d,[(10,11),(14,8),(18,8),(22,11),(22,20),(18,20),(18,13),(14,13),(14,20),(10,20)],GOLD,INK);rect(d,(10,19,14,22),TEAL,INK);rect(d,(18,19,22,22),TEAL,INK);icons.append(im)
# 7 deep breath, luminous air bubbles
im,d=canvas();ell(d,(5,13,24,30),STEEL,INK,2);d.arc((7,15,22,27),170,285,fill=PALE,width=2);ell(d,(16,4,27,15),TEAL,INK,1);d.point((20,7),LIGHT);ell(d,(5,3,12,10),STEEL,INK,1);d.point((8,5),LIGHT);icons.append(im)
# 8 long line, spool descending cable
im,d=canvas();spool(d,16,11);line(d,[(17,19),(17,25),(12,25),(12,29),(15,30)],INK,4);line(d,[(17,19),(17,25),(12,25),(12,29),(15,30)],LIGHT,2);icons.append(im)
# 9 calm descent, sea fin/down chevrons
im,d=canvas();p(d,[(5,3),(16,13),(27,3),(27,10),(16,21),(5,10)],TEAL,INK,2);p(d,[(5,15),(16,25),(27,15),(27,22),(16,31),(5,22)],GOLD,INK,2);line(d,[(8,5),(16,13),(24,5)],LIGHT,1);icons.append(im)
# 10 return reserve, lifebuoy
im,d=canvas();ell(d,(3,3,29,29),COPPER,INK,2);ell(d,(10,10,22,22),SHADOW,INK,2);forg=[(13,4,19,10),(22,13,28,19),(13,22,19,28),(4,13,10,19)]
for box in forg:rect(d,box,LIGHT,BRONZE,1)
d.arc((5,5,27,27),190,270,fill=GOLD,width=2);icons.append(im)
# 11 abyss focus, compass/eye instrument
im,d=canvas();ell(d,(3,3,29,29),SHADOW,GOLD,2);p(d,[(16,4),(19,13),(28,16),(19,19),(16,28),(13,19),(4,16),(13,13)],TEAL,INK,1);p(d,[(16,4),(16,16),(4,16),(13,13)],LIGHT,INK);ell(d,(13,13,19,19),GOLD,INK);icons.append(im)
# 12 second wind, hourglass + arrow
im,d=canvas();rect(d,(8,3,24,6),GOLD,INK);rect(d,(8,26,24,29),GOLD,INK);p(d,[(10,7),(22,7),(21,11),(17,16),(21,21),(22,25),(10,25),(11,21),(15,16),(11,11)],TEAL,INK,2);p(d,[(11,22),(21,22),(21,25),(11,25)],GOLD,INK);arrow(d,[(3,13),(3,8),(6,4)],[(1,5),(8,2),(8,9)],LIGHT,1);icons.append(im)
# 13 fair trade
im,d=canvas();coin(d,12,19,8);coin(d,21,12,8);icons.append(im)
# 14 appraisal magnifier + faceted gem
im,d=canvas();p(d,[(4,13),(10,7),(16,13),(10,21)],TEAL,INK,2);line(d,[(5,13),(15,13),(10,21),(10,7)],PALE,1);ell(d,(12,3,28,19),GOLD,INK,2);ell(d,(15,6,25,16),SHADOW,STEEL,1);line(d,[(16,9),(20,7),(23,8)],PALE,1);line(d,[(20,18),(28,28)],INK,6);line(d,[(20,18),(28,28)],COPPER,3);icons.append(im)
# 15 cargo pack satchel
im,d=canvas();p(d,[(6,10),(9,6),(23,6),(26,10),(27,26),(24,29),(8,29),(5,26)],COPPER,INK,2);p(d,[(7,10),(9,7),(23,7),(25,10),(24,17),(8,17)],GOLD,INK,1);rect(d,(14,14,18,21),TEAL,INK);line(d,[(10,4),(22,4)],TEAL,2);line(d,[(8,24),(24,24)],BRONZE,2);icons.append(im)
# 16 bulk dealer, crates + coins
im,d=canvas();rect(d,(3,15,24,29),COPPER,INK,2);line(d,[(5,17),(22,27),(22,17),(5,27)],BRONZE,2);rect(d,(6,4,22,16),GOLD,INK,2);line(d,[(8,6),(20,14)],COPPER,2);coin(d,25,11,5);icons.append(im)
# 17 salvage scholar ledger
im,d=canvas();p(d,[(2,7),(14,4),(16,7),(18,4),(30,7),(29,27),(18,26),(16,29),(14,26),(3,27)],LIGHT,INK,2);p(d,[(4,9),(14,7),(15,25),(4,24)],GOLD,INK);p(d,[(28,9),(18,7),(17,25),(28,24)],PALE,INK);line(d,[(7,12),(12,11)],BRONZE,1);line(d,[(7,15),(12,14)],BRONZE,1);line(d,[(19,12),(25,13)],STEEL,1);line(d,[(19,15),(25,16)],STEEL,1);line(d,[(16,7),(16,27)],COPPER,2);icons.append(im)
# 18 master salvor treasure chest with crown
im,d=canvas();chest(d,16,18);p(d,[(6,4),(12,10),(16,2),(20,10),(26,4),(24,14),(8,14)],GOLD,INK,2);line(d,[(9,11),(23,11)],LIGHT,1);icons.append(im)
atlas=Image.new('RGBA',(32*6,32*3))
for i,im in enumerate(icons):atlas.alpha_composite(im,(i%6*32,i//6*32))
atlas.save(DEST/'glyphs.png',optimize=True)
# Knightly chart medallions, all native-grid and scale-independent; 5 state rows x 3 accents.
badge=Image.new('RGBA',(38*5,38*3))
colors=[('#d9a16d','#87563d'),('#83c4ba','#447b80'),('#dfc177','#927945')]
for bi,(bright,low) in enumerate(colors):
 for state in range(5): # locked, available, learned, selected, mastered
  tile=Image.new('RGBA',(38,38));d=ImageDraw.Draw(tile)
  outer=[(8,1),(29,1),(36,8),(36,29),(29,36),(8,36),(1,29),(1,8)]
  p(d,[(x,min(37,y+1)) for x,y in outer], '#070d15','#070d15')
  p(d,outer,low if state else '#384653','#060b12',1)
  inner=[(9,3),(28,3),(34,9),(34,28),(28,34),(9,34),(3,28),(3,9)]
  p(d,inner,'#0e1f33' if state else '#111e2a',bright if state else '#59616a',1)
  inner2=[(10,5),(27,5),(32,10),(32,27),(27,32),(10,32),(5,27),(5,10)]
  p(d,inner2,'#1b3040' if state in (1,2,3,4) else '#18232e','#0c151d',1)
  if state in (1,2,3,4):
   line(d,[(10,4),(27,4)],bright,1);line(d,[(4,10),(4,27)],bright,1)
  if state==3:
   line(d,[(8,2),(29,2),(35,8)],'#ffe1a6',2);line(d,[(2,8),(2,29),(8,35)],'#ffe1a6',1);line(d,[(28,35),(35,28)],'#d9ad77',1)
  if state==4:
   for pt in [(9,6),(29,9),(6,29),(28,32)]:d.point(pt, '#ffeac1')
   line(d,[(9,3),(28,3)],'#f3d28a',1)
  badge.alpha_composite(tile,(state*38,bi*38))
badge.save(DEST/'medallions.png',optimize=True)
# One small copper compass-star emblem reused by the HUD and skill-point heading.
im=Image.new('RGBA',(32,32));d=ImageDraw.Draw(im)
ell(d,(1,1,30,30),SHADOW,BRONZE,2);ell(d,(3,3,28,28),None,GOLD,1)
p(d,[(16,3),(19,12),(29,16),(19,20),(16,29),(13,20),(3,16),(13,12)],GOLD,INK)
p(d,[(16,3),(16,16),(3,16),(13,12)],LIGHT,INK)
ell(d,(13,13,19,19),TEAL,INK);im.save(DEST/'compass_point.png',optimize=True)
print('Generated native glyph and medallion atlases:', len(icons), atlas.size, badge.size)
