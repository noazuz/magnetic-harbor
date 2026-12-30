"""Offline shaded nautical controls; render once, no runtime shaders/GPU passes.
The 4x surfaces use signed-distance cross sections of chamfered cast-metal
profiles, directional lighting, layered lacquer/oxidized brass, and rivets.
All dimensions match the authored UI and preserve transparent gutters.
"""
from PIL import Image, ImageDraw, ImageFilter
from pathlib import Path
import math,sys
out=Path(sys.argv[1]);out.mkdir(parents=True,exist_ok=True)
BRASS=(173,114,50); BRONZE=(109,63,31); STEEL=(44,62,69)
BLUE=(25,62,80); TEAL=(26,76,82); GOLD=(219,163,77)
def clamp(v,a=0,b=1):return max(a,min(b,v))
def lerp(a,b,t):return a+(b-a)*t
def mix(a,b,t):return tuple(lerp(x,y,t) for x,y in zip(a,b))
def rgb(v):return tuple(max(0,min(255,int(x+.5))) for x in v)
def frac(a):return a-math.floor(a)
def noise(x,y):return ((x*73856093 ^ y*19349663 ^ (x*y+31)*83492791)&255)/255-.5
# For each pixel, analytical closest edge and inward normal (negative signed distance outside).
def make_shape(w,h,pad,cut,drop,kind):
 l=pad;r=w-pad;t=pad;b=h-pad-drop
 cx=(l+r)/2;cy=(t+b)/2;rx=(r-l)/2;ry=(b-t)/2
 def dxy(x,y):
  X=x-cx;Y=y-cy
  if kind=='oval':
   nx=X/rx;ny=Y/ry;rr=math.sqrt(nx*nx+ny*ny)
   if rr<=.00001:return min(rx,ry),0,-1
   gx=-nx/rx/rr;gy=-ny/ry/rr
   length=math.sqrt(gx*gx+gy*gy)
   return (1-rr)/max(length,.00001),gx/length,gy/length
  if kind=='round':
   qx=abs(X)-(rx-cut);qy=abs(Y)-(ry-cut)
   a=max(0,qx);bb=max(0,qy);length=math.sqrt(a*a+bb*bb)
   d=cut-length-min(max(qx,qy),0)
   if length>0:return d,-math.copysign(a/length,X),-math.copysign(bb/length,Y)
   return (d,-math.copysign(1,X),0) if qx>qy else (d,0,-math.copysign(1,Y))
  # Asymmetric notched/swept profiles for category sockets, same footprint.
  q=(x-l,1,0)
  for candidate in [(r-x,-1,0),(y-t,0,1),(b-y,0,-1),
      ((x-l+y-t-cut)*.70710678,.70710678,.70710678),
      ((r-x+y-t-cut)*.70710678,-.70710678,.70710678),
      ((x-l+b-y-cut)*.70710678,.70710678,-.70710678),
      ((r-x+b-y-cut)*.70710678,-.70710678,-.70710678)]:
   if candidate[0]<q[0]:q=candidate
  if kind=='hull':
   for c in [((x-l+(b-y)*1.35-cut*2.20)*.595,.595,-.803),((r-x+(b-y)*1.35-cut*2.20)*.595,-.595,-.803)]:
    if c[0]<q[0]:q=c
  if kind=='magnet':
   # A heavy hexagonal switchplate rather than a second generic rectangular frame.
   for c in [((x-l+abs(y-cy)*.30-cut*.45)*.958,.958,.287 if y>cy else -.287),((r-x+abs(y-cy)*.30-cut*.45)*.958,-.958,.287 if y>cy else -.287)]:
    if c[0]<q[0]:q=c
  return q
 return dxy
def metal(base,slope,gx,gy,u,v,grain,patina=0):
 length=math.sqrt(1+slope*slope);nx=-slope*gx/length;ny=-slope*gy/length;nz=1/length
 diffuse=max(0,nx*(-.49)+ny*(-.62)+nz*.61)
 fill=max(0,nx*.51+ny*.22+nz*.83)
 half=max(0,nx*(-.262)+ny*(-.34)+nz*.903)
 spec=half**15
 rim=max(0,nx*.26+ny*.48+nz*.837)**28
 # Brushed cast faces have reflections, not painted outlines.
 reflect=.15*math.sin(v*11+.6)+.10*math.cos(v*23-.4)+grain*.055
 mult=.42+.68*diffuse+.15*fill+reflect
 c=[base[i]*mult + spec*(83,66,43)[i]+rim*(12,20,24)[i] for i in range(3)]
 if patina:c=mix(c,(30,78,80),patina*.36)
 return rgb(c)
def enamel(base,d,B,gx,gy,v,grain,state):
 # Deep vitreous blue, convex softly reflective face and dark cast recess.
 z=clamp((d-B)/max(4,B*.48))
 cavity=.72+.28*z
 wash=.83+.26*(1-v)+.16*math.exp(-((v-.24)/.19)**2)+.11*math.exp(-((v-.64)/.06)**2)
 if state=='hover':wash*=1.17
 elif state=='active':wash*=1.25
 elif state=='pressed':wash*=.84
 elif state=='disabled':wash*=.68
 rim=max(0,gy*.3+gx*.15)*(1-z)*8
 return rgb([c*cavity*wash+grain*3+rim for c in base])
def put_rivet(im,cx,cy,r,base=BRASS):
 if r<2:return
 pix=im.load();W,H=im.size
 for y in range(max(0,int(cy-r-1)),min(H,int(cy+r+3))):
  for x in range(max(0,int(cx-r-1)),min(W,int(cx+r+3))):
   dx=(x+.5-cx)/r;dy=(y+.5-cy)/r;q=dx*dx+dy*dy
   if q>1.07:continue
   if q>.86:c=(45,27,20)
   else:
    h=math.sqrt(max(0,1-q));light=clamp(-dx*.46-dy*.65+h*.60)
    sp=max(0,-dx*.24-dy*.40+h*.88)**20
    c=rgb([base[i]*(.48+light*.70)+sp*(95,72,43)[i] for i in range(3)])
    if abs(.32*dx+dy)<.10 and abs(dx)<.63:c=rgb([k*.32 for k in c])
   old=pix[x,y]
   if old[3]>180:pix[x,y]=(*c,old[3])
def plate(w,h,role='button',state='normal',kind='chamfer',face=BLUE,bolts=False,border=None):
 size=min(w,h)
 # original 4x textures: fixed depth scaled to their actual logical size.
 B=border or {'panel':26,'button':14,'rail':19,'row':11,'well':18,'badge':15,'track':10,'fill':6,'scroll':9,'medal':18,'tab':26,'xp':18,'knob':7}.get(role,14)
 B=min(B,size*.30)
 pad=3 if size>=70 else 1.5
 drop=min(9,size*.095)
 cut=min(size*.30, B*1.55+pad)
 if kind=='oval':cut=0
 shape=make_shape(w,h,pad,cut,drop,kind)
 im=Image.new('RGBA',(w,h));pix=im.load()
 for y in range(h):
  v=y/max(1,h-1)
  for x in range(w):
   u=x/max(1,w-1);n=noise(x,y);d,gx,gy=shape(x+.5,y+.5)
   if state=='focus':
    # Transparent in the center; a restrained amber/bezel highlight on focus.
    if 0<=d<=max(2,B*.25):
     pix[x,y]=(230,184,94,int(230*clamp(d+.5)*clamp(B*.25-d+.5)))
    continue
   if d<-.55:
    sd=shape(x+.5,y+.5-drop*.86)[0]
    if sd>-1.9:pix[x,y]=(1,8,13,int(125*clamp((sd+1.9)/3.4)))
    continue
   q=d/B
   alpha=int(255*clamp(d+.6))
   rise=-.92 if state=='pressed' else 1.0
   if role=='row':base=(91,78,56)
   elif state=='disabled':base=(105,99,83)
   else:base=BRASS
   if q<.13: c=metal(BRONZE,2.2,gx,gy,u,v,n)
   elif q<.40: c=metal(base,1.0*rise,gx,gy,u,v,n,.11)
   elif q<.67: c=metal(mix(base,GOLD,.24),.10*rise,gx,gy,u,v,n,.05)
   elif q<.79: c=metal(base,-1.5*rise,gx,gy,u,v,n,.17)
   elif q<1.0:
    c=rgb(mix((39,28,20),base,(1-q)*.61))
   else:c=enamel(face,d,B,gx,gy,v,n,state)
   # Prominent warm polished shoulders on raised surfaces, rich blue center.
   if state=='active' and q<.72 and q>.15:c=rgb(mix(c,(242,185,85),.18))
   if state=='hover' and q<.75:c=rgb(mix(c,(234,172,85),.085))
   if state=='disabled' and q<1.0:c=rgb(mix(c,(83,88,88),.38))
   if role=='row' and q<1:c=rgb(mix(c,(38,52,55),.40))
   pix[x,y]=(*c,alpha)
 if bolts and state!='focus':
  r=max(3,B*.29);edge=pad+B*.49
  if role=='panel':
   # Flange screws must remain fully in the fixed 60px nine-slice corner,
   # not the stretching middle band. Place them on the actual diagonal bevel.
   span=pad+cut*.50+B*.39
   candidates=[(span,span),(w-span,span),(span,h-span-drop),(w-span,h-span-drop)]
  elif role=='tab':
   span=pad+cut*.82+B*.37
   candidates=[(span,edge),(w-span,edge),(span,h-edge-drop),(w-span,h-edge-drop)]
  else:candidates=[(edge,h/2-drop/2),(w-edge,h/2-drop/2)]
  for x,y in candidates:put_rivet(im,x,y,r)
 if state=='pressed':
  # Depressed material (not a changed button hit area).
  pass
 return im
def save(name,im):
 f=out/name; f.parent.mkdir(parents=True,exist_ok=True);im.save(f,optimize=True)
def native(name,w,h,role,state='normal',kind='chamfer',face=BLUE,bolts=False,border=None):
 im=plate(w,h,role,state,kind,face,bolts,border);save(name,im);return im
for name,state in [('button','normal'),('button_hover','hover'),('button_pressed','pressed'),('button_disabled','disabled'),('button_focus','focus')]:
 native(name+'.png',400,112,'button',state,'chamfer',BLUE,False,17)
native('panel.png',512,336,'panel',kind='chamfer',face=(16,38,52),bolts=True,border=34)
for name,state in [('rail_normal','normal'),('rail_hover','hover'),('rail_pressed','pressed')]:
 native(name+'.png',416,120,'rail',state,'chamfer',(24,53,71),True,23)
native('row_even.png',416,136,'row',face=(19,43,57),border=10)
native('row_odd.png',416,136,'row',face=(24,52,63),border=10)
native('icon_well.png',144,144,'well',kind='chamfer',face=(19,37,51),border=17)
native('key_tag.png',80,80,'well',kind='chamfer',face=(31,61,74),border=9)
native('badge.png',84,84,'badge',kind='oval',face=(106,33,23),border=15)
native('meter_track.png',400,56,'track',kind='round',face=(11,25,37),border=9)
native('meter_fill.png',400,56,'fill',kind='round',face=(44,132,147),border=5)
native('scroll_track.png',48,144,'scroll',kind='round',face=(12,28,40),border=6)
native('scroll_thumb.png',48,144,'scroll',kind='round',face=(77,82,64),border=8)
save('slider_knob.png',plate(40,64,'knob','normal','chamfer',(28,72,86),False,10).resize((10,16),Image.Resampling.LANCZOS))
native('hud_bag.png',232,116,'rail',kind='chamfer',face=(21,55,74),bolts=True,border=22)
native('hud_watch.png',288,124,'rail',kind='round',face=(25,56,72),bolts=True,border=24)
native('hud_line.png',288,92,'rail',kind='chamfer',face=(20,56,71),bolts=True,border=18)
# 4 different discipline hues, five original semantic states per atlas row.
faces=[(21,56,72),(19,70,76),(64,57,31),(34,56,87)]
for name,branches in [('medallions.png',range(3)),('defense_medallions.png',[3])]:
 atlas=Image.new('RGBA',(760,len(branches)*152))
 for row,i in enumerate(branches):
  for state,sw in enumerate(('disabled','normal','hover','active','pressed')):
   t=faces[i] if state not in (0,4) else mix(faces[i],(28,35,40),.45)
   tile=plate(152,152,'medal',sw,'chamfer',t,False,18 if state!=3 else 21)
   atlas.alpha_composite(tile,(state*152,row*152))
 save(name,atlas)
# Category bays: background is a sculpted socket, each with distinctive shape.
for k,kind,face in [('magnet','magnet',(22,53,72)),('diving','oval',(17,65,78)),('trade','chamfer',(55,47,34)),('boats','hull',(28,60,69))]:
 for state in ('normal','hover','pressed','active'):
  # selected/open is an illuminated fitted socket, not additional photo frame.
  tile=plate(376,272,'tab',state,kind,face,kind!='oval',25)
  save('tabs/'+k+'_'+state+'.png',tile)
# Real physical dial and casing, exact animation anchor & glass well dimensions.
xp=plate(976,136,'xp','normal','chamfer',(16,40,56),True,20)
# Subdued recessed track. The original animated liquid is drawn inside x42..230 y9..25.
track=plate(790,88,'track','normal','round',(8,21,32),False,10)
xp.alpha_composite(track,(153,24))
save('xp_frame.png',xp)
dial=plate(128,128,'badge','normal','oval',(16,45,66),False,19);dr=ImageDraw.Draw(dial)
cx=cy=64
for i in range(32):
 a=math.tau*i/32-math.pi/2
 r=40;length=7 if i%8==0 else 4 if i%4==0 else 2.3
 x1=cx+math.cos(a)*(r-length);y1=cy+math.sin(a)*(r-length);x2=cx+math.cos(a)*r;y2=cy+math.sin(a)*r
 dr.line((x1,y1,x2,y2),fill=(224,186,112,255) if i%4==0 else (116,129,118,255),width=2 if i%4==0 else 1)
for i in range(4):
 a=i*math.pi/2-math.pi/2;x=cx+math.cos(a)*27;y=cy+math.sin(a)*27
 tri=[(x,y),(cx+math.cos(a+math.pi/2)*5,cy+math.sin(a+math.pi/2)*5),(cx,cy)]
 dr.polygon(tri,fill=(151,113,62,255))
 dr.polygon([(x,y),(cx,cy),(cx+math.cos(a-math.pi/2)*5,cy+math.sin(a-math.pi/2)*5)],fill=(224,185,104,255))
save('xp_dial.png',dial)
needle=Image.new('RGBA',(128,128));dr=ImageDraw.Draw(needle)
dr.polygon([(64,24),(55,63),(64,104),(73,63)],fill=(46,24,20,255))
dr.polygon([(64,26),(57,63),(64,64)],fill=(244,130,75,255));dr.polygon([(64,26),(64,64),(71,63)],fill=(157,54,31,255))
dr.polygon([(64,64),(57,63),(64,101)],fill=(229,212,153,255));dr.polygon([(64,64),(64,101),(71,63)],fill=(119,111,77,255))
save('xp_needle.png',needle)
pin=Image.new('RGBA',(128,128));dr=ImageDraw.Draw(pin);dr.ellipse((55,55,73,73),fill=(38,26,19,255));dr.ellipse((57,56,71,71),fill=(208,152,68,255));dr.ellipse((59,57,65,62),fill=(255,226,160,255));save('xp_pin.png',pin)
# Brass map destination porthole. Keep actual bullseye icon & size.
marker=plate(96,96,'badge','normal','oval',(19,69,79),False,14);dr=ImageDraw.Draw(marker)
dr.ellipse((31,29,65,63),outline=(213,165,80,255),width=3);dr.ellipse((42,40,54,52),fill=(245,210,139,255));save('map_pin.png',marker)
# A narrow engraved line with cast ends, no new decorative motif.
rule=Image.new('RGBA',(1560,28));dr=ImageDraw.Draw(rule)
dr.line((36,13,1523,13),fill=(34,31,25,255),width=7)
dr.line((39,10,1520,10),fill=(182,127,62,255),width=3)
dr.line((42,12,1517,12),fill=(237,186,105,255),width=2)
for x in (23,1537):
 dr.polygon([(x-11,14),(x,5),(x+11,14),(x,23)],fill=(127,78,37,255));dr.polygon([(x-10,14),(x,5),(x+10,14),(x,13)],fill=(224,165,83,255))
save('rule.png',rule)
# Rank meters use a tiny physical compartment and reflective fill (shared texture).
native('rank_cell.png',80,64,'well',kind='chamfer',face=(10,25,38),border=12)
# Gradient and highlight authored to multiply by existing accent colors.
fill=Image.new('RGBA',(128,64));pix=fill.load()
for y in range(64):
 v=y/63.0
 k=.74+.32*math.exp(-((v-.18)/.18)**2)+.14*math.exp(-((v-.6)/.12)**2)-.19*v
 for x in range(128):
  shade=clamp(k+.025*noise(x,y));pix[x,y]=(int(255*shade),int(255*shade),int(255*shade),255)
save('rank_fill.png',fill)
print('generated',len(list(out.rglob('*.png'))),'textures')
