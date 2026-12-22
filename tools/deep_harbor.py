"""Native 640 x 360 pixel painting and pre-baked sprite animation, no runtime shader."""
from PIL import Image, ImageDraw, ImageColor
from math import sin, cos, pi
from random import Random

def bed(x):
    return round(303 + 11*sin(x*.013+.2)+10*sin(x*.030-.8)+4*sin(x*.067))
def col(s): return ImageColor.getrgb(s) if isinstance(s,str) else s
def blend(a,b,t): return tuple(round(i*(1-t)+j*t) for i,j in zip(col(a),col(b)))
def steps(anchors,t):
    for (x,c),(z,e) in zip(anchors,anchors[1:]):
        if t<=z:return blend(c,e,max(0,min(1,(t-x)/(z-x))))
    return col(anchors[-1][1])
def paint(out,pier):
    """One continuous, traversable shelf. Alpha foreground & physics profile stored
    below the main canvas so the exported game needs no generated sidecar config."""
    W,H,SL=960,620,92
    rng=Random(19049)
    bg=Image.new('RGB',(W,H));d=ImageDraw.Draw(bg)
    fg=Image.new('RGBA',(W,166));f=ImageDraw.Draw(fg)
    sky=[(0,'#7887a1'),(.4,'#bd9ba5'),(.72,'#eab098'),(1,'#f4c399')]
    sea=[(0,'#529e9a'),(.15,'#327f88'),(.37,'#286476'),(.62,'#264d65'),(.84,'#233c56'),(1,'#192d46')]
    for y in range(H):d.line((0,y,W-1,y),steps(sky,y/SL) if y<SL else steps(sea,min(1,(y-SL)/505)))
    d.ellipse((448,42,477,71),fill='#f7d19d');d.ellipse((450,44,475,69),fill='#ffe0a8')
    d.line((445,60,456,60),fill='#e6b39e');d.line((463,65,480,65),fill='#dfb49e')
    for base,amp,c,ph in [(82,14,'#c39c9b',7),(86,15,'#ad9095',2.7),(93,12,'#858592',12)]:
        ridge=[]
        for x in range(-4,W+7,3):
            y=int(base-amp*(.45+.4*sin(x*.017+ph)+.15*sin(x*.058+ph)))
            ridge.extend([(x,y),(x+2,y)])
        f.polygon(ridge+[(W+4,92),(-4,92)],fill=c)
    f.polygon([(493,91),(513,85),(531,83),(548,86),(561,91)],fill='#71838f')
    f.polygon([(522,83),(524,64),(528,64),(530,83)],fill='#cbb9a4');f.line((528,66,529,81),fill='#988d94',width=2)
    f.rectangle((524,70,528,73),fill='#ac7a78');f.rectangle((523,61,529,64),fill='#747381')
    f.line((524,62,527,62),fill='#ecd29d');f.polygon([(521,61),(526,57),(531,61)],fill='#646d7c')
    f.rectangle((533,78,540,83),fill='#b3a49d');f.polygon([(532,78),(536,74),(542,78)],fill='#837d88')
    # All opaque buildings, truss and keeper occlude sky animation with their exact silhouettes.
    pier=pier.resize((149,145),Image.Resampling.NEAREST);fg.alpha_composite(pier,(0,22))
    # Separate shafts merge into the natural underwater gradient.
    for j in range(15):
        t=j*70+rng.randrange(-17,18);w=rng.randrange(8,28);slant=rng.randrange(65,115)
        for y in range(95,382):
            v=(y-95)/287;left=round(t-slant*v+2*sin(v*7+j))
            for u in range(w):
                x=left+u
                if 0<=x<W:
                    edge=min(1,(u+1)/4,(w-u)/4)
                    bg.putpixel((x,y),blend(bg.getpixel((x,y)),'#a9d7b7',(.09+.065*(j%4==2))*(1-v)**1.4*edge))
    anchors=[(0,223),(88,253),(140,285),(202,342),(276,371),(351,407),(435,431),(539,487),(663,475),(739,538),(815,520),(907,478),(960,491)]
    def floor(x):
        x=max(0,min(960,x));i=next((j for j in range(len(anchors)-1) if anchors[j+1][0]>=x),len(anchors)-2)
        a,b=anchors[i:i+2];k=(x-a[0])/(b[0]-a[0]);k=k*k*(3-2*k)
        return round(a[1]+(b[1]-a[1])*k+3.6*sin(x*.066)+2.3*sin(x*.145))
    # Three deeper banks each have dry-brush shale lips and lower weathered faces.
    for off,relief,c,ph in [(-124,8,'#346d79',1),(-77,15,'#2d596c',9),(-35,11,'#2a4c61',4)]:
        def top(x):return floor(x)+off+round(relief*sin(x*.014+ph)+5*sin(x*.054+ph))
        pts=[]
        for x in range(-4,W+6,3):
            y=top(x);pts.extend([(x,y),(x+2,y)])
        d.polygon(pts+[(W+4,H),(-4,H)],fill=c)
        for x in range(W):
            y=top(x)
            for z in range(2,32):
                bg.putpixel((x,y+z),blend(c,'#1a304b',z/32*.1))
            if (x%36)<21 and rng.random()<.84:d.point((x,y+1),blend(c,'#91aaa0',.16))
        for _ in range(90):
            x=rng.randrange(W);z=rng.randrange(6,30);span=rng.randrange(3,15)
            for k in range(span):
                if x+k<W and rng.random()<.8:d.point((x+k,top(x+k)+z+k//7),blend(c,'#a5b0a0',.075))
    # Drowned stone aqueduct: a quiet visual landmark in the deeper camera.
    aqu=Image.new('RGBA',(180,100));a=ImageDraw.Draw(aqu)
    a.polygon([(0,37),(35,29),(73,25),(129,21),(173,19),(170,32),(27,46),(0,48)],fill='#3c6170')
    for x in [12,48,84,120,156]:
        y=round(41-x*.091);a.polygon([(x,y),(x+22,y-2),(x+19,y+5),(x+13,y+8),(x+11,83),(x+5,84),(x+6,y+9)],fill='#375b6c')
        a.line((x+6,y+8,x+5,81),fill='#527780')
    for x in range(2,170,8):
        y=round(37-x*.097);a.line((x,y,x+5,y-1),fill='#6d8383')
    bg.paste(aqu,(469,317),aqu)
    points=[(x,floor(x)) for x in range(-3,W+5,2)]
    d.polygon(points+[(W+4,H),(-4,H)],fill='#264454')
    for x in range(W):
        y=floor(x)
        if x%3:d.point((x,y),'#77958e')
        d.point((x,y+1),'#608481')
        for z in range(3,64):
            if z%6==0 and sin(x*.05+z*.1)>.7:
                d.point((x,y+z),blend('#315261','#7b928b',max(0,.20-z*.002)))
    for _ in range(4200):
        x=rng.randrange(W);z=rng.randrange(2,100);y=floor(x)+z
        if y<H:
            d.line((x,y,x+rng.choice([0,0,1,2,4,6]),y),rng.choice(['#446a72','#53797b','#6f8784']) if z<14 else rng.choice(['#294a5b','#203b50','#355364']))
    def rock(x,y,w,h):
        p=[(x,y),(x+int(w*.14),y-int(h*.55)),(x+int(w*.38),y-h),(x+int(w*.63),y-h+1),(x+int(w*.86),y-int(h*.35)),(x+w,y)]
        d.polygon(p,fill='#2d4d5e');d.polygon([p[1],p[2],p[3],(x+w*.49,y-h*.45),(x+w*.18,y-h*.35)],fill='#507378')
        d.line(p[1:4],fill='#78928c');d.line([(x+w*.51,y-h*.60),(x+w*.49,y-h*.38),(x+w*.65,y-h*.18)],fill='#3c5c6a')
    for x in range(0,W,21):
        w=rng.randrange(9,30);rock(x,floor(x+w//2)+4,w,rng.randrange(5,14))
    def fan(x,y,h,c,high):
        for j in [-2,-1,0,1,2]:
            tx=x+j*h*.32;ty=y-h+abs(j)*1.5
            d.line([(x,y),(x+j*1.2,y-h*.39),(tx,ty)],fill=c,width=2)
            for k in [.58,.78]:
                px=x+(tx-x)*k;py=y+(ty-y)*k
                for side in [-1,1]:d.line([(px,py),(px+side*2,py-2),(px+side*3,py-5)],fill=c)
            d.point((tx,ty),high)
    for x in [17,47,102,142,199,311,372,435,533,547,610,712,775,839,902,933]:
        fan(x,floor(x)+1,rng.randrange(6,19),'#977a76','#c79883')
    # Sloop's raised ribs pinned to bed, with an incomplete mast, porthole and shell fouling.
    x,y=654,floor(694)-10
    def sp(v):return [(x+a,y+b) for a,b in v]
    d.polygon(sp([(0,-7),(16,1),(39,7),(77,5),(106,-11),(99,0),(77,15),(38,19),(14,11)]),fill='#344d5a')
    d.line(sp([(1,-7),(18,2),(41,9),(75,6),(106,-11)]),fill='#92917f',width=2)
    d.line(sp([(10,2),(20,7),(42,14),(78,11),(100,-4)]),fill='#677976')
    for j in range(5):
        u=11+j*18;v=round(5+4*sin(j*.8));d.line(sp([(u+2,v+4),(u,v-11),(u-3,v-18+j%3)]),fill='#51666a',width=3)
        d.line(sp([(u-3,v-16),(u-1,v-9)]),fill='#85908a')
    d.line(sp([(45,5),(42,-21),(33,-43)]),fill='#627773',width=3);d.line(sp([(35,-37),(39,-24)]),fill='#8f9583')
    d.line(sp([(36,-37),(73,6)]),fill='#526b70');d.line(sp([(39,-26),(24,4)]),fill='#526b70')
    # Shape language ties finds to their surroundings: an actual mooring, trap and rocky druse.
    d.line([(270,floor(270)),(271,302),(266,247),(271,204),(271,186)],fill='#587b7c')
    d.ellipse((269,172,278,182),fill='#6c807d',outline='#8a9586');d.line((270,176,277,175),fill='#b29c7c')
    tx,ty=435,floor(435)-2
    for j in range(5):d.line([(tx-15+j*6,ty-19),(tx-12+j*5,ty-1)],fill='#526d72')
    d.line([(tx-16,ty-19),(tx+14,ty-20),(tx+12,ty),(tx-12,ty),(tx-16,ty-19)],fill='#708482')
    d.line((tx-14,ty-9,tx+12,ty-10),fill='#617b7b')
    # Distant particles and mini crustaceans on the bed. No screen-aligned faux noise.
    for _ in range(770):
        x=rng.randrange(W);y=rng.randrange(101,H)
        if y<floor(x)-6:d.point((x,y),blend(bg.getpixel((x,y)),'#a1b7a3',rng.uniform(.07,.26)))
    bundle=Image.new('RGBA',(W,H+166+1));bundle.paste(bg,(0,0));bundle.paste(fg,(0,H))
    for x in range(W):
        n=floor(x);bundle.putpixel((x,H+166),(n&255,n>>8,0,255))
    bundle.save(out/'brasswater.png',optimize=True)
    make_sprites(out)
def make_sprites(out):
    # Every object has a material motif first, then marine patina and depth absorption.
    rng=Random(143)
    atlas=Image.new('RGBA',(320,256))
    for idx in range(6):
        im=Image.new('RGBA',(32,32));d=ImageDraw.Draw(im)
        def L(v,c,w=1):d.line(v,fill=c,width=w)
        def P(v,c):d.polygon(v,fill=c)
        def E(v,c,outline=None,w=1):d.ellipse(v,fill=c,outline=outline,width=w)
        if idx==0: # Worn compass: tarnished octagonal case, glass, needle + cardinal ticks.
            E((13,2,20,9),'#966f51');E((15,4,18,7),(0,0,0,0))
            P([(9,8),(20,6),(25,10),(26,20),(22,25),(11,27),(6,21),(5,13)],'#314751')
            E((6,7,25,26),'#977e54');E((7,8,24,24),'#c7ab72');E((9,10,22,23),'#41696c')
            E((10,11,21,22),'#638c83');L([(11,16),(13,16)],'#b3b89a');L([(18,19),(20,20)],'#b8b898')
            P([(15,15),(20,11),(17,17)],'#e0af76');P([(16,17),(12,21),(14,16)],'#4d6172')
            E((15,15,17,17),'#ddcca2');L([(9,11),(12,9),(17,8)],'#eee0aa')
            L([(11,20),(14,21),(20,15)],'#89aca0');L([(8,23),(10,24),(12,24)],'#6d9585')
        if idx==1: # Moon shell: ridged spiral with differentiated growth rings and chipped lip.
            P([(4,20),(5,14),(9,10),(16,7),(22,8),(27,12),(27,18),(25,22),(20,25),(10,25),(7,22)],'#575963')
            P([(5,19),(6,15),(10,11),(16,8),(22,9),(25,13),(25,19),(22,22),(16,23),(10,23)],'#c39a8c')
            for a,c in [(0,'#e2b6a1'),(3,'#c99385'),(6,'#997a79')]:
                L([(6+a,18),(9+a,13),(13+a,11)],c)
            L([(8,20),(11,22),(16,22),(21,19),(22,15),(20,12),(16,11),(12,13),(11,17),(13,19),(17,19),(19,17),(18,15),(16,14),(14,16),(16,17)],'#916f72',2)
            L([(12,14),(14,12),(17,12),(19,13)],'#e3c3a8');L([(20,21),(24,19),(25,16)],'#efd9b9')
            P([(7,20),(5,23),(8,25),(12,25),(14,23)],'#a8897d');L([(6,23),(9,24),(12,24)],'#d9b69b')
        if idx==2: # Tilted brass skeleton key, proper open bow, asymmetric wards.
            L([(12,13),(26,24)],'#44585a',5);L([(12,12),(26,23)],'#98794f',4);L([(13,12),(25,22)],'#d0ac74',2)
            L([(18,18),(21,15)],'#b19269',3);L([(22,21),(26,17)],'#ac8960',3);L([(24,19),(26,17)],'#dfc292')
            E((4,5,17,17),'#4d605e');E((5,5,16,16),'#b69362');E((7,7,14,14),'#ddbd84');E((8,8,13,13),(0,0,0,0))
            L([(6,10),(7,7),(11,6)],'#ecd5a0');L([(8,15),(11,16),(13,15)],'#6f9c8b');L([(16,14),(18,16)],'#74a195',2)
        if idx==3: # Worn violet mineral, faceted cuts grow from a real dark matrix.
            P([(3,25),(5,20),(11,19),(17,16),(24,18),(28,24),(24,27),(10,28)],'#495c6a')
            for x,y,w,h,pal in [(8,12,6,12,['#887f9c','#b4a9bd','#6f718a']),(15,3,9,20,['#918ba9','#c4c1cf','#726d91']),(23,13,5,11,['#85869d','#bbbdc5','#626988'])]:
                P([(x-w//2,y+4),(x,y),(x+w//2,y+4),(x+w//2-1,y+h),(x-2,y+h+1)],pal[0])
                P([(x,y),(x,y+h-1),(x-w//2+1,y+h),(x-w//2,y+4)],pal[1]);L([(x+w//2,y+5),(x+w//2-1,y+h)],pal[2])
            for x,y in [(8,25),(14,23),(19,26),(24,23)]:L([(x,y),(x+2,y-1)],'#809193')
        if idx==4: # Sea glass with a side seam, palest light at rim, a thick, chipped heel.
            P([(12,5),(20,4),(21,6),(19,8),(19,12),(23,16),(24,23),(22,26),(12,27),(8,24),(8,18),(13,12)],'#3a646e')
            P([(14,7),(18,7),(17,13),(21,16),(22,22),(20,24),(12,25),(10,23),(10,18),(14,13)],'#689f98')
            L([(11,20),(12,17),(15,14),(15,9)],'#b5c9ae',2);L([(17,9),(17,14),(20,17),(21,22)],'#518885')
            P([(10,21),(14,22),(21,19),(21,22),(13,25),(10,24)],'#85ada0')
            L([(12,5),(19,4),(20,5)],'#c6d1b5');L([(13,25),(20,23)],'#b5c4a5');L([(15,17),(17,16)],'#aac2aa')
        if idx==5: # Old harbor token: raised anchor, aged oxidized edge, rotated profile.
            E((6,8,25,25),'#475c60');E((6,7,25,23),'#9d805c');E((7,7,23,22),'#c1a16e');E((9,9,22,21),'#9f956f')
            L([(8,14),(10,10),(15,8),(18,8)],'#dfc693');L([(12,22),(19,22),(22,19)],'#71968a')
            E((14,10,17,13),'#646f65');L([(15,13),(17,18)],'#68756e',2);L([(13,15),(19,13)],'#d2b985')
            L([(12,17),(14,19),(17,19),(20,16)],'#e0c393');L([(9,16),(10,18)],'#83a699')
        # Salt pits follow existing opaque material; no glow/outline around the outside.
        for _ in range(28):
            x=rng.randrange(4,27);y=rng.randrange(6,27)
            r,g,b,a=im.getpixel((x,y))
            if a>0 and im.getpixel((x,y+1))[3] and im.getpixel((x-1,y))[3]:
                im.putpixel((x,y),(*blend((r,g,b),'#628c88',rng.uniform(.15,.48)),255))
        for depth,amt in enumerate([.13,.20,.30,.39]):
            tex=im.copy()
            for y in range(32):
                for x in range(32):
                    r,g,b,a=tex.getpixel((x,y))
                    if a:tex.putpixel((x,y),(*blend((r,g,b),('#488b91' if depth<2 else '#305c70'),amt),a))
            atlas.paste(tex,(idx*32,depth*32))
    # Dredging puck. 15px drum, copper winding, silver bottom shoe and small lifting eye.
    head=Image.new('RGBA',(22,24));d=ImageDraw.Draw(head)
    d.ellipse((8,2,13,8),outline='#293e48',width=2);d.line((9,3,12,3),fill='#b6b296');d.point((9,4),fill='#e1ceb1')
    d.polygon([(7,8),(14,8),(17,10),(18,12),(18,17),(15,19),(6,19),(3,17),(3,12)],fill='#293d48')
    d.ellipse((3,8,18,14),fill='#577778');d.ellipse((5,8,16,12),fill='#89958b');d.line((7,9,12,9),fill='#cac6a5')
    d.rectangle((4,13,17,15),fill='#966d59');d.line((5,13,15,13),fill='#c59269');d.line((5,15,12,15),fill='#b47f5e')
    d.line((6,16,16,16),fill='#405863');d.line((5,17,15,17),fill='#90aaa4');d.line((7,18,14,18),fill='#b2bdb1')
    d.point((5,12),fill='#bfc4a7');d.point((15,12),fill='#344855');d.line((10,10,12,10),fill='#60766f')
    for i,deg in enumerate([-21,-14,-7,0,7,14,21]):
        atlas.paste(head.rotate(deg,Image.Resampling.NEAREST,center=(10,3)),(i*28,128))
    # Distant cloud sprites, two separated depth groups at runtime.
    for i,(w,h) in enumerate([(63,10),(76,10),(51,8),(38,8)]):
        cloud=Image.new('RGBA',(80,13));dd=ImageDraw.Draw(cloud)
        shade=['#ca9ba0','#d7a39d','#d9a6a0','#e0ada2'][i]
        for j in range(8):
            x=int((w-12)*j/8);hh=int(2+(h-2)*sin((j+1)*pi/9)**2)
            dd.rectangle((x,11-hh,x+12+rng.randrange(3,10),10),fill=shade)
        dd.line((4,11,w-7,11),fill='#edb7a6')
        atlas.paste(cloud,(i*80,157))
    # Side profiles of schools, hand animated tail beats, one near species and one distant.
    for species in range(2):
        for idx in range(4):
            fish=Image.new('RGBA',(20,12));fd=ImageDraw.Draw(fish)
            body,lit,shadow=(('#618e91','#a5b3a0','#427383') if species==0 else ('#4b7985','#78989a','#396577'))
            fd.polygon([(4,6),(8,3),(13,3),(17,5),(18,6),(14,8),(8,8)],fill=body)
            fd.line([(8,4),(11,3),(14,4)],fill=lit);fd.line([(8,8),(12,8),(15,7)],fill=shadow)
            fd.polygon([(5,6),(1+(idx%2),3+idx%3),(2,6),(1+(idx%2),9-idx%2)],fill=body);fd.point((15,5),fill='#365b68')
            if species==1:fish=fish.resize((12,7),Image.Resampling.NEAREST)
            atlas.paste(fish,(idx*24,180+species*16))
            atlas.paste(fish.transpose(Image.Transpose.FLIP_LEFT_RIGHT),(96+idx*24,180+species*16))
    atlas.save(out/'salvage.png',optimize=True)
