from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter
import math, random
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'art/ui/talent'
OUT.mkdir(parents=True,exist_ok=True)
S=2
W,H=620,340
def sc(p): return tuple(round(v*S) for v in p)
def pts(q): return [sc(p) for p in q]
def poly(d,q,fill,outline=None,width=1): d.polygon(pts(q),fill=fill,outline=outline,width=max(1,round(width*S)))
def line(d,q,c,width=1): d.line(pts(q),fill=c,width=max(1,round(width*S)),joint='curve')
def rect(d,b,fill,outline=None,width=1): d.rectangle(sc(b),fill=fill,outline=outline,width=max(1,round(width*S)))
def ell(d,b,fill,outline=None,width=1): d.ellipse(sc(b),fill=fill,outline=outline,width=max(1,round(width*S)))
def arc(d,b,a,z,c,width=1): d.arc(sc(b),a,z,fill=c,width=max(1,round(width*S)))
def rrect(d,b,r,fill,outline=None,width=1): d.rounded_rectangle(sc(b),radius=round(r*S),fill=fill,outline=outline,width=max(1,round(width*S)))
def dash(d,a,b,c,w=.7,step=5):
 dx,dy=b[0]-a[0],b[1]-a[1]; n=math.hypot(dx,dy)
 if n<.001:return
 for k in range(0,int(n),step):
  t=k/n;u=min(1,(k+step*.55)/n)
  line(d,[(a[0]+dx*t,a[1]+dy*t),(a[0]+dx*u,a[1]+dy*u)],c,w)
def bow(d,x,y,r,c):
 for a in range(0,360,45):
  t=math.radians(a)
  line(d,[(x+math.cos(t)*r*.35,y+math.sin(t)*r*.35),(x+math.cos(t)*r,y+math.sin(t)*r)],c,.6)
 ell(d,(x-r*.75,y-r*.75,x+r*.75,y+r*.75),None,c,.6);ell(d,(x-2,y-2,x+2,y+2),None,c,.55)
def soft_noise(im,mask,seed,base):
 rng=random.Random(seed); n=Image.new('L',im.size)
 n.putdata([rng.randrange(55,199) for _ in range(im.width*im.height)])
 fine=n.filter(ImageFilter.GaussianBlur(.45))
 coarse=n.resize((im.width//16,im.height//16),Image.Resampling.BILINEAR).resize(im.size,Image.Resampling.BICUBIC)
 # Warm fibrous paper, coarse marbling and soft brown edge weathering.
 px=fine.load(); co=coarse.load(); m=mask.load(); data=im.load()
 for y in range(im.height):
  for x in range(im.width):
   if not m[x,y]:continue
   distance=min((x/S-24),(596-x/S),(y/S-37),(321-y/S))
   spine=abs(x/S-341)
   shade=max(0,18-distance*2.2)+max(0,13-spine*1.7)
   drift=(px[x,y]-127)*.11+(co[x,y]-127)*.6-shade
   data[x,y]=tuple(max(0,min(255,round(v+drift))) for v in base)+(255,)
# Book cover and functional header
im=Image.new('RGBA',(W*S,H*S),'#0a1925');d=ImageDraw.Draw(im)
# Fine ruled blue shadow behind the leather, not a header title strip.
for y in range(1,340,5):
 line(d,[(2,y),(618,y)],('#0e202b' if y%15 else '#112533'),.5)
poly(d,[(4,10),(11,3),(609,3),(616,10),(616,330),(609,337),(11,337),(4,330)],'#14222b','#090f13',2)
poly(d,[(7,12),(13,6),(607,6),(613,12),(613,328),(607,334),(13,334),(7,328)],None,'#966344',1)
poly(d,[(10,14),(15,9),(605,9),(610,14),(610,326),(605,331),(15,331),(10,326)],None,'#d0a06e',.65)
for x,y in [(12,12),(608,12),(12,328),(608,328)]:
 ell(d,(x-1.7,y-1.7,x+1.7,y+1.7),'#c29967','#4b302a',.5)
# Status wells; the left half of the top remains unbranded.
for box in [(350,5,431,30),(437,5,567,30)]:
 poly(d,[(box[0]+5,box[1]),(box[2]-5,box[1]),(box[2],box[1]+5),(box[2],box[3]-5),(box[2]-5,box[3]),(box[0]+5,box[3]),(box[0],box[3]-5),(box[0],box[1]+5)],'#142633','#aa7956',1)
# Leather binding and rounded spine beneath pages.
rrect(d,(13,34,608,330),10,'#341f20','#100f17',2)
rrect(d,(15,32,605,328),9,'#764834','#a56a47',1.5)
rrect(d,(18,35,602,326),7,'#4f2d25','#bc8456',1)
for x in range(23,599,5):
 line(d,[(x,37),(x+2,37)],'#d49b6c',.65);line(d,[(x,323),(x+2,323)],'#b67c50',.65)
for y in range(44,321,5):
 line(d,[(20,y),(20,y+2)],'#bf8c60',.65);line(d,[(600,y),(600,y+2)],'#bf8c60',.65)
# Layered paper block silhouettes. Broad left folio, slightly narrower right folio.
left=[(25,45),(31,39),(85,37),(170,38),(266,36),(303,38),(325,43),(341,50),(339,318),(322,311),(295,309),(207,311),(100,313),(32,313),(25,307)]
right=[(343,50),(358,43),(382,38),(468,36),(549,37),(583,40),(593,47),(593,309),(587,315),(535,313),(453,311),(370,309),(351,313),(343,318)]
for off,fill in [(5,'#624236'),(3,'#a27853'),(2,'#c69c6b'),(1,'#ebd1a1')]:
 for q in [left,right]:poly(d,[(x,y+off) for x,y in q],fill,'#76513d',.7)
page_mask=Image.new('L',im.size);md=ImageDraw.Draw(page_mask)
for q in [left,right]:poly(md,q,255)
soft_noise(im,page_mask,69,(238,215,173))
d=ImageDraw.Draw(im)
for q in [left,right]:
 line(d,q+[q[0]],'#855738',.9)
# Page edge folds and engraved double margin.
line(d,[(30,49),(35,44),(95,42),(170,43),(265,41),(306,44),(329,50),(337,55)],'#9b6b45',.85)
line(d,[(31,51),(36,47),(95,45),(171,46),(265,44),(305,47),(328,53)],'#c49b67',.65)
line(d,[(31,52),(31,302),(36,307),(97,308),(207,306),(295,304),(322,306),(333,310)],'#ac7d52',.85)
line(d,[(34,53),(34,299),(38,304),(97,305),(207,303),(295,301),(319,303)],'#c7a06c',.65)
line(d,[(350,53),(366,47),(385,43),(468,41),(549,42),(583,45),(588,50),(588,305),(583,310),(535,308),(453,306),(370,304),(350,309)],'#ab784c',.85)
line(d,[(354,55),(368,50),(387,46),(468,44),(549,45),(581,48),(585,51),(585,302),(580,307),(535,305),(453,303),(370,301)],'#c49b67',.65)
line(d,[(341,50),(341,318)],'#553629',2.2)
line(d,[(338.5,56),(338.5,313)],'#9a714e',.8);line(d,[(344,55),(344,313)],'#cd9e64',.8)
# Four brass binder loops, rendered over seam.
for y in [79,142,205,267]:
 ell(d,(330,y-3.7,338,y+3.7),'#9b7049','#4a352a',.7)
 ell(d,(346,y-3.7,354,y+3.7),'#9b7049','#4a352a',.7)
 arc(d,(331,y-8,353,y+9),180,360,'#3f2b21',4)
 arc(d,(331,y-8,353,y+9),180,360,'#ac7846',2.4)
 arc(d,(331,y-8,353,y+9),185,340,'#efc680',.7)
# Branch cloth pennants in three ink colours, narrow and understated.
for x,c,ed,hi in [(37,'#79493e','#4e2b27','#b17c51'),(136,'#305f59','#20423f','#80a49a'),(235,'#826838','#534221','#c5a263')]:
 q=[(x,52),(x+8,48),(x+81,48),(x+89,52),(x+89,76),(x+82,72),(x+7,72),(x,76)]
 poly(d,[(xx+1,yy+2) for xx,yy in q],'#a78360')
 poly(d,q,c,ed,1)
 line(d,[(x+5,54),(x+8,51),(x+81,51),(x+84,54)],hi,.8)
 line(d,[(x+5,68),(x+84,68)],hi,.5)
# Delicate printed press flourishes under left-page tree (not dense).
ink='#b19370'
for y in [281,286,291]:
 line(d,[(41,y),(54,y-1),(69,y),(86,y-1),(103,y)],ink,.55)
# Lighthouse on a tiny rocky coast.
poly(d,[(49,286),(58,252),(69,252),(77,286)],None,ink,.7)
rect(d,(57,248,70,253),None,ink,.65);poly(d,[(56,248),(63,242),(71,248)],None,ink,.7)
rect(d,(61,256,65,263),None,ink,.55);rect(d,(61,274,65,285),None,ink,.65)
for yy in range(266,284,4):line(d,[(56,yy),(69,yy)],'#c3a37b',.45)
# Survey compass and dotted route corners.
bow(d,283,279,11,ink)
for k in range(7):dash(d,(106+15*k,286-(k%3)*2),(119+15*k,286-((k+1)%3)*2),'#c3a37b',.6,4)
line(d,[(41,296),(320,296)],'#bd915f',.8)
line(d,[(42,298),(319,298)],'#dbc297',.55)
# Right page section rules, corner ornaments and lower wax seal.
for y in [101,143,229,273]:
 line(d,[(365,y),(579,y)],'#c29c70',.65)
 for sign,x in [(1,366),(-1,578)]:
  line(d,[(x,y),(x+sign*2.5,y-2),(x+sign*5,y)],'#a77f51',.5)
# Bookmark tabs on outer cover.
poly(d,[(596,94),(610,94),(610,126),(604,123),(596,126)],'#795537','#3e2a23',1)
line(d,[(599,98),(607,98),(607,120)],'#c89e58',.75)
poly(d,[(596,157),(610,157),(610,185),(604,181),(596,185)],'#29514c','#243a35',1)
line(d,[(599,160),(607,160),(607,178)],'#d2ae70',.7)
poly(d,[(597,230),(609,230),(609,258),(603,254),(597,258)],'#7f523c','#50372b',1)
line(d,[(600,233),(606,233),(606,252)],'#d4b47c',.65)
# Stamped red wax seal beside the purchase action.
poly(d,[(369,290),(377,295),(374,315),(370,310),(366,313)],'#a67a43','#704529',.8)
poly(d,[(378,292),(385,290),(391,312),(386,309),(383,314)],'#bd914b','#704529',.8)
ell(d,(362,275,392,305),'#8c3e2b','#482a23',1.5)
q=[]
for k in range(24):
 t=math.radians(k*15); r=14.0+(.9 if k%2 else -.6)
 q.append((377+math.cos(t)*r,289+math.sin(t)*r))
poly(d,q,'#9f4932','#6d3126',.8)
ell(d,(365.5,277.5,388.5,300.5),None,'#c9794e',1)
ell(d,(367.5,279.5,386.5,298.5),None,'#74382c',.65)
arc(d,(364,276,390,302),195,300,'#e4a16b',.7)
ell(d,(375,281,379,285),None,'#e3b376',.9)
line(d,[(377,285),(377,296)],'#e3b376',1.1)
line(d,[(373.5,287),(380.5,287)],'#e3b376',.85)
arc(d,(370.5,285,383.5,298),0,180,'#e3b376',1.1)
line(d,[(370.5,292),(371,289),(373,291)],'#e3b376',.7)
line(d,[(383.5,292),(383,289),(381,291)],'#e3b376',.7)
im.save(ROOT.parent/'Magnetic Harbor Art R69'/'R69-draft-book-preview.png',optimize=True)
print('Book saved', im.size)
