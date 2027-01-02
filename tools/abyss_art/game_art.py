import math
from PIL import Image,ImageDraw,ImageFilter
D='D:/Magnetic Harbor Work/test-tools/sharks/';OUT='C:/Users/user/Documents/ChatGPT/game/art/scene/'
def load(n,w,h,q=56):
    a=Image.frombytes('RGBA',(w,h),open(D+n+'.raw','rb').read());al=a.getchannel('A').point(lambda v:255 if v>120 else 0)
    c=a.convert('RGB').quantize(q,method=Image.MEDIANCUT,dither=Image.Dither.NONE).convert('RGBA');c.putalpha(al);return c
# --- The chained shark: four cells of 96x48 texels at 7 px a texel, and below them its far fin and anchors.
L={n:load('giant_'+n,630,426) for n in ['body','jaw','mouth','pec','far','hang','drag']}
TOPM=[(112,66),(128,62.5),(150,58),(178,56),(190,54)];LOW=[(173,86),(156,87),(142,82.5),(128,76),(112,70)];HG=(113,70)
CW,CH=672,336
S=Image.new('RGBA',(CW*4,CH*2))
def cell(im,c,r=0):
    S.paste(im.crop((0,3,630,339)),(c*CW,r*CH))
cell(L['body'],0)
jaw=L['jaw'].rotate(19.5,Image.NEAREST,center=(HG[0]*3,HG[1]*3));cell(jaw,1)
cell(L['pec'],2)
def along(line,u):
    line=sorted(line);x=line[0][0]+(line[-1][0]-line[0][0])*u
    for a,b in zip(line,line[1:]):
        if x<=b[0]: t=(x-a[0])/(b[0]-a[0]);return (x,a[1]+(b[1]-a[1])*t)
    return line[-1]
mo=Image.frombytes('RGBA',(630,426),open(D+'giant_mouth.raw','rb').read());mp=mo.load();sp=S.load()
last=(60,16,20,255)
for j in range(CH):
    for i in range(CW):
        u=i/(CW-1);v=j/(CH-1);a=along(TOPM,u);b=along(LOW,u);x=a[0]+(b[0]-a[0])*v;y=a[1]+(b[1]-a[1])*v
        q=mp[min(629,int(x*3)),min(425,int(y*3))]
        if q[3]>120: last=q[:3]+(255,)
        sp[CW*3+i,j]=last
cell(L['far'],0,1);cell(L['hang'],1,1);cell(L['drag'],2,1)
S.save(D+'abyss_shark.png');print({n:L[n].getbbox() for n in L},jaw.getbbox())
bg=Image.new('RGB',S.size,(24,40,58));bg.paste(S,(0,0),S);bg.save(D+'v.png')
# --- Three eels: a strip of the body, then jaw, mouth and head of every one.
for k in ['moray','ghost','wreck']:
    E=Image.new('RGBA',(1230,720))
    for r,n in enumerate(['body','jaw','mouth','head']):
        im=load(f'eel_{k}_{n}',1230,366)
        E.paste(im.crop((0,60,1230,240)) if n=='body' else im.crop((0,100,1230,280)),(0,r*180))
    E=E.crop((0,0,1230,720));E.save(D+f'abyss_{k}.png')
# --- Anchors with their chains, free of the cell borders.
A=load('giant_hang',630,426);B=load('giant_drag',630,426)
S.paste(Image.new('RGBA',(CW*3,CH)),(CW,CH))
ha=A.crop(A.getbbox());db=B.crop(B.getbbox());S.paste(ha,(CW,CH));S.paste(db,(CW+140,CH));print('anchors',ha.size,db.size)
S=S.crop((0,0,CW*4,CH*2));S.save(OUT+'abyss-shark.png')
import shutil
for k in ['moray','ghost','wreck']: shutil.copy(D+f'abyss_{k}.png',OUT+f'abyss-eel-{k}.png')
def raw(n,w,h): return Image.frombytes('RGBA',(w,h),open(D+n+'.raw','rb').read())
raw('arm',1400,120).save(OUT+'abyss-arm.png');raw('lair',420,360).save(OUT+'abyss-lair.png')
F=Image.new('RGBA',(1400,760))
for n,w,h,x in [('hang',420,760,0),('fall',620,620,420),('stand',360,760,1040)]: F.paste(raw('father_'+n,w,h),(x,0))
F.save(OUT+'abyss-father.png')
b=Image.new('RGB',(1400,900),(60,86,100));a=raw('arm',1400,120);b.paste(a,(0,0),a)
y=130
for k in ['moray','wreck']:
    e=Image.open(D+f'abyss_{k}.png');b.paste(e,(0,y),e);y+=360
b.paste(ha,(1260,150),ha);b.save(D+'v.png')
