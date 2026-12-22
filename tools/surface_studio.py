"""Daybreak harbor: construction at 3x, authored/published at one texel per world pixel.
Water stays at its existing authoring resolution. No external artwork or font files."""
from math import sin, cos, exp, pi, sqrt
from pathlib import Path
import random
from PIL import Image, ImageDraw, ImageFilter, ImageColor

S=3
W=960
def rgb(h):return ImageColor.getrgb(h) if isinstance(h,str) else h
def mix(a,b,t):
    a,b=rgb(a),rgb(b);return tuple(round(x*(1-t)+y*t) for x,y in zip(a,b))
def slope(stops,t):
    for (a,c),(b,d) in zip(stops,stops[1:]):
        if t<=b:return mix(c,d,max(0,min(1,(t-a)/(b-a))))
    return rgb(stops[-1][1])
def ps(p):return [(round(x*S),round(y*S)) for x,y in p]
class Ink:
    def __init__(self,im):self.im=im;self.d=ImageDraw.Draw(im)
    def pg(self,p,c):self.d.polygon(ps(p),fill=c)
    def ln(self,p,c,w=.42):self.d.line(ps(p),fill=c,width=max(1,round(w*S)),joint='curve')
    def el(self,x,y,rx,ry,c):self.d.ellipse((round((x-rx)*S),round((y-ry)*S),round((x+rx)*S),round((y+ry)*S)),fill=c)
    def box(self,x,y,x1,y1,c):self.d.rectangle((round(x*S),round(y*S),round(x1*S),round(y1*S)),fill=c)
def make_surface(out):
    out=Path(out);out.mkdir(exist_ok=True)
    rng=random.Random(7279)
    sky=Image.new('RGB',(W*S,93*S));pix=sky.load()
    grad=[(0,'#7e8ba8'),(.27,'#b09cae'),(.57,'#d4a9aa'),(.81,'#ecc0a5'),(1,'#e3c6ad')]
    for yy in range(sky.height):
        y=yy/S; base=slope(grad,y/93)
        for xx in range(sky.width):
            x=xx/S
            halo=.28*exp(-((x-456)/83)**2-((y-58)/37)**2)
            v=.022*(.5+.5*sin(x*.027+y*.051))
            pix[xx,yy]=mix(mix(base,'#ffe0ad',halo),'#d7bbbd',v)
    # Soft sun under atmosphere, not a bright flat coin.
    sk=Ink(sky)
    for yy in range(41*S,82*S):
        for xx in range(437*S,483*S):
            x=xx/S;y=yy/S;rr=sqrt(((x-460)/14.8)**2+((y-61)/14.45)**2)
            halo=.22*exp(-max(0,rr-1)*4) if rr<1.55 else 0
            disk=clamp((1.035-rr)*14)
            c=mix(pix[xx,yy],'#f7cfa0',halo)
            # Atmospheric absorption warms the lower half without hard concentric bands.
            c=mix(c,mix('#ffdfab','#f9cfa0',clamp((y-52)/24)),disk*.92)
            pix[xx,yy]=c
    sky.save(out/'daybreak-sky.png',optimize=True)
    # Feathered and streaked altocumulus; soft alpha edges, darker cool undersides.
    # These are individual authored sprites, never scaled up from a tiny atlas.
    cell_w,cell_h=148,28
    cloud_sheet=Image.new('RGBA',(cell_w*S,cell_h*S*4))
    for j in range(4):
        c=Image.new('RGBA',(cell_w*S,cell_h*S));pts=c.load()
        seed=2.3+j*3.77;span=[129,97,141,89][j];cx=cell_w*.5
        for yy in range(c.height):
            y=yy/S
            for xx in range(c.width):
                x=xx/S;u=(x-cx)/(span*.5)
                if abs(u)>1:continue
                # Billows are overlapping changing density fields, not a single
                # scalloped silhouette. The lee end thins into horizontal filaments.
                st=max(.025,1-u*u)
                plume=0.0
                for k in range(6):
                    centre=-.64+k*.242+.035*sin(j*2.03+k*1.72)
                    centre_y=16.0-2.4*sin(k*1.41+j*.7)-.85*cos(k*.74+j)
                    sx=.13+.068*(1+sin(2.04*k+j))*.5
                    sy=1.55+1.8*(1+cos(k*1.66+j))/2
                    plume+=(.65+.30*(1+sin(k+2.2*j))/2)*exp(-((u-centre)/sx)**2-((y-centre_y)/sy)**2)
                wind=.36*exp(-((y-(18.1-1.45*u+.36*sin(x*.091+seed)))/1.02)**2)*st**.52
                wisp=.18*exp(-((y-(19.2-1.95*u+.37*sin(x*.12+seed)))/.53)**2)*st**.65
                density=plume+wind+wisp
                if density<.023:continue
                opacity=(1-exp(-density*1.8))*clamp(st*4.7)
                lit=clamp(.52+(15.2-y)*.135+.18*sin(x*.153+seed)+.08*cos(x*.28+seed))
                tint=mix(['#ac90a8','#bb98a7','#a3a1b1','#ae93a9'][j],['#edc5b7','#f1cbb8','#dec4bc','#ebc6b8'][j],lit)
                if wind>plume:tint=mix(tint,'#ead0bd',.32)
                pts[xx,yy]=(*tint,round(255*opacity*[.91,.80,.67,.79][j]))
        # Discontinuous cirrus ribbons below the body anchor its light direction.
        ci=Ink(c)
        for k in range(3):
            x=cx-span*.23+k*7+rng.uniform(-7,4); y=19.8+k*.64
            ci.ln([(x,y),(x+3,y-.04),(x+10+k*2,y-.37)],(235,199,181,round(47-k*9)),.33)
        c=c.filter(ImageFilter.GaussianBlur(.72))
        cloud_sheet.alpha_composite(c,(0,j*cell_h*S))
    cloud_sheet.save(out/'daybreak-clouds.png',optimize=True)
    shore=Image.new('RGBA',(W*S,93*S))
    si=Ink(shore)
    for layer,(base,amp,col,seed) in enumerate([(77,9,'#c29fa2',8),(82,11,'#b098a3',2.4),(89,10,'#8a929f',5.5)]):
        def yp(x):return base-amp*(.44+.38*sin(x*.015+seed)+.17*sin(x*.043+seed*.8)+.06*sin(x*.097+seed))-.33*sin(x*.19+seed)
        layer_im=Image.new('RGBA',shore.size);li=Ink(layer_im)
        curve=[(x,yp(x)) for x in range(-2,W+4,2)]
        li.pg(curve+[(W+3,92.3),(-2,92.3)],col)
        # Long broken warm rock planes follow hill contours; no sawtooth rectangle tiling.
        for j in range(44):
            x=rng.uniform(-15,W);y=yp(x)+.55;length=rng.uniform(3.5,22);run=rng.uniform(1,5)
            li.pg([(x,y),(x+length*.32,y+.6),(x+length,y+run),(x+length*.51,y+run-.4)],mix(col,'#ddbaab',.12+layer*.045))
        # Atmospheric gradient towards distant estuary.
        if layer<2:
            px=layer_im.load()
            for yy in range(68*S,92*S):
                mist=clamp((yy/S-72)/22)*.19
                if mist<=0:continue
                for xx in range(layer_im.width):
                    v=px[xx,yy]
                    if v[3]:px[xx,yy]=(*mix(v[:3],'#d7b7aa',mist),v[3])
        shore.alpha_composite(layer_im)
    # Tapered painted lighthouse and low keeper's cottage with reflected highlights.
    si=Ink(shore)
    si.pg([(492,91),(505,88),(513,86.8),(524,85.2),(539,84),(550,86.6),(563,90.6)],'#798a93')
    si.ln([(501,89.6),(513,87.4),(525,86.4),(534,86.2)],'#9da099',.6)
    si.pg([(523.5,83.6),(525.4,65.4),(527.8,65.4),(530.4,83.5)],'#ded0b4')
    si.pg([(527.4,65.5),(528.2,65.6),(530.4,83.5),(528.4,83.7)],'#a4a2a4')
    si.pg([(524.8,71.3),(528.8,71),(529.1,74.6),(524.4,74.8)],'#ac8586')
    si.ln([(524.2,65.4),(529.1,65.4)],'#7b7d89',1)
    si.pg([(524.5,65),(524.7,61.5),(528.5,61.5),(529,65)],'#6e7886');si.box(525.3,62.1,527.6,64.2,'#f8dcb1')
    si.pg([(523.6,61.5),(526.3,58.2),(529.8,61.4)],'#717785');si.ln([(526.4,58.2),(526.3,56.6)],'#797b86',.45)
    si.pg([(534,82.7),(534.1,78.4),(540,78),(540,83)],'#cbb8a5');si.pg([(532.7,78.6),(536.3,75.4),(542.2,78.2)],'#8e828b')
    for j in range(210):
        x=rng.uniform(0,W);y=rng.uniform(90.2,92.1)
        si.ln([(x,y),(x+rng.uniform(.8,6),y)],rng.choice(['#a2aaa2','#a7afa9','#969fa4']),.34)
    shore.save(out/'daybreak-estuary.png',optimize=True)
    # Pier is a perspective structure on a stone abutment, not a floating rectangular shed.
    pier=Image.new('RGBA',(154*S,163*S));d=Ink(pier)
    # Eroded slate bank meets the left edge and falls into submerged stonework.
    d.pg([(-2,65),(5,63),(18,66),(23,70),(33,73),(41,77),(44,82),(42,90),(35,98),(25,104),(16,108),(-2,110)],'#52666a')
    for poly,colr in [([(-2,69),(13,66),(22,70),(13,75),(-1,76)],'#859387'), ([(3,77),(20,70),(33,74),(22,78),(13,82)],'#748580'), ([(22,79),(36,75),(41,79),(37,84),(28,82)],'#889085'), ([(-1,88),(13,80),(25,79),(18,88),(6,94)],'#687d79'), ([(18,90),(27,83),(37,85),(34,91),(23,95)],'#61777a'), ([(0,98),(19,91),(33,92),(24,102),(0,107)],'#486d73')]:
        d.pg(poly,colr)
    for j in range(42):
        x=rng.uniform(0,32);y=rng.uniform(73,94)
        if x>19 and y>88:continue
        d.ln([(x,y),(x+1.5,y-.35),(x+3.1,y-.9)],rng.choice(['#7a8c85','#87968b','#526f73']),.38)
    # Back pile line and diagonal braces; near piles are tapered, banded and tide-stained.
    for x,dep in [(29,33),(54,44),(77,33),(101,39),(121,24)]:
        d.pg([(x,83),(x+2,82.6),(x+2.6,92+dep),(x+.9,91+dep)],'#416975')
        d.ln([(x+1.4,84),(x+1.8,99)],'#718780',.5)
    for x,dep,lean in [(22,40,1.3),(49,64,-1.2),(80,49,1.3),(109,58,-.6),(129,32,.6)]:
        d.pg([(x-1.8,85),(x+2.3,84.9),(x+1.5+lean,92+dep),(x-.4+lean,92+dep+1)],'#385865')
        d.pg([(x-1.6,85),(x+.35,85),(x+.55+lean,91+dep),(x-.5+lean,92+dep)],'#677b77')
        d.ln([(x-1.25,86),(x-.85,104),(x-.12+lean,90+dep)],'#81938a',.46)
        d.ln([(x+.95,89),(x+.9,98),(x+.6,103)],'#475d63',.5)
        for yy in [86.8,92,99.5]:
            d.ln([(x-1.7,yy),(x+2.3,yy-.25)],'#415663',1)
            d.ln([(x-1.5,yy-.35),(x+.35,yy-.55)],'#a09a80',.38)
        for j in range(6):
            yy=95+j*1.52
            d.el(x-1+rng.random()*1.4,yy,.4,.5,'#91a997')
    for x in [27,56,85,113]:
        d.ln([(x,107),(x+15,86)],'#405f68',2)
        d.ln([(x-.4,106),(x+14.9,85.8)],'#7c8d82',.55)
    # Pier neck broadens toward the camera on the left. Fine staggered deck boards,
    # fascia shadows, nail caps, end grain and rope give the boards real scale.
    d.pg([(-2,82),(28,77),(124,79),(136,81.6),(134,85.7),(18,84.8),(-2,86)],'#504f51')
    d.pg([(-2,80.5),(29,75.8),(124,77.6),(136.7,80.5),(13,81.8)],'#b29478')
    d.pg([(-1,82),(136,80.7),(134,84),(12,85)],'#866d61')
    d.ln([(0,81.7),(29,80.7),(134.9,80.6)],'#d1b191',.68)
    d.ln([(0,84.7),(52,83.7),(134,83.9)],'#635a56',.7)
    for j in range(35):
        x=j*4.1-4
        if x<134:d.ln([(x,81.55-x*.006),(x+2.9,78.5-x*.006)],'#8b796b',.38)
    for j in range(45):
        x=rng.uniform(4,131);y=rng.uniform(82.05,83.2)
        d.ln([(x,y),(x+rng.uniform(.45,3.2),y-.05)],rng.choice(['#9c8573','#a68c77','#6b615d']),.32)
    for x in [8,22,49,80,109,130]:d.el(x,82.6,.52,.47,'#493f44');d.el(x-.13,82.45,.17,.17,'#bfac8b')
    # Weatherboard boathouse in three-quarter profile. The far wall recedes
    # towards the water; narrow lap siding is interrupted by real frames.
    d.pg([(7,58),(35,57.2),(49,62.5),(49,78.1),(7,78.8)],'#725c54')
    d.pg([(7,57.4),(35,56.7),(35,78.2),(7,78.6)],'#95765f')
    d.pg([(35,56.7),(48.7,61.5),(48.7,77.8),(35,78.2)],'#78675b')
    for j in range(10):
        yy=59.6+j*1.82
        d.ln([(7.3,yy),(35,yy-.55)],'#806956',.44)
        d.ln([(7.5,yy+.38),(34.5,yy-.12)],'#ae8b6e',.37)
        d.ln([(35.5,yy-.3),(48.4,yy+2.7-j*.19)],'#675b54',.39)
    # Door and tall sunset-lit sash with divided panes; muted reflections, no blinking squares.
    d.pg([(26,61.7),(32.6,61.4),(32.6,77.9),(26,78.1)],'#554e49')
    d.pg([(27,63),(31.4,62.9),(31.5,77.1),(27,77.2)],'#806b55')
    d.ln([(27.6,64),(31.1,63.8),(31.1,69.4),(27.6,69.7),(27.6,64)],'#9b8163',.4)
    d.el(30.7,71.7,.5,.46,'#d3ab74')
    d.pg([(11,61.6),(22.3,61.1),(22.3,71.7),(11,72)],'#574e4b')
    d.pg([(12.1,62.5),(21.3,62.1),(21.3,70.9),(12.1,71.2)],'#c6a77e')
    for j in range(14):
        yy=62.5+j*.57
        d.ln([(12.3,yy),(20.9,yy-.3)],mix('#f4cb8b','#ad8d73',j/14),.55)
    d.ln([(12.6,62.8),(12.6,69.8)],'#f4d5a0',.5)
    d.ln([(16.5,62.2),(16.5,71.1)],'#77644f',.62);d.ln([(12,66.8),(21.3,66.4)],'#796b58',.65)
    d.ln([(10.2,72.4),(23,71.9)],'#c3a182',1)
    d.pg([(38,62.5),(44.8,64.3),(44.8,69.4),(38,68)],'#5b5954')
    d.pg([(39,63.7),(43.7,65),(43.7,68.1),(39,67.2)],'#99a6a0');d.ln([(41.5,64.3),(41.5,67.7)],'#656e67',.45)
    # Hipped zinc/cedar roof: a broad weathered teal plane, a smaller sunlit hip, fine seams.
    d.pg([(3.4,58.9),(11.7,47.8),(34.4,45.8),(50.8,58.9),(49.7,61.8),(34.7,58.4),(4.2,60.6)],'#525958')
    d.pg([(4,58.2),(12.3,48.1),(33.4,46.8),(34.9,57)],'#81908c')
    d.pg([(33.4,46.8),(38.6,48.2),(50.5,59.2),(35,57)],'#6e7d7b')
    for j in range(12):
        x=6.5+j*2.46
        d.ln([(x,57.8-j*.07),(13.1+j*1.78,48-j*.10)],'#6e7e7c',.43)
        d.ln([(x+.4,57.5-j*.065),(13.5+j*1.78,48-j*.1)],'#9aa39a',.34)
    d.ln([(11.7,47.8),(33.7,46.4),(38.9,47.8)],'#bcad92',.68)
    d.ln([(3.2,58.9),(35,57.6),(50.6,60)],'#bdab8f',.87)
    d.ln([(35.1,57.6),(35.5,78)],'#b19676',.7)
    d.ln([(49,61.5),(48.9,73.3),(47.9,74.5)],'#909b90',.54)
    # Slim chimney in actual mouth coordinate used by the animated smoke.
    d.pg([(25.1,48),(25.6,40.8),(28.6,40.6),(28.4,47.4)],'#796e67')
    d.ln([(25.7,41.3),(25.5,46.8)],'#ae9380',.63);d.ln([(24.9,40.8),(29.3,40.4)],'#667274',1.06)
    # Bollards and a sagging, worn rail which ends before the working hoist.
    for x in [54.5,64,75,84]:
        d.ln([(x,78.5),(x-.1,71.7)],'#71685b',1.2);d.el(x,71.7,.81,.4,'#c0a386')
    for a,b in [(55,64),(64,75),(75,84)]:
        d.ln([(a,73),(a+(b-a)*.52,74.45),(b,72.8)],'#b7a78b',.54)
    # Mooring line, canvas sacks and a lobster pot by the store room.
    for x,y in [(54,78),(58,78.8),(62,78.4)]:
        d.el(x,y-1,2.5,1.7,'#7e7968');d.el(x-.4,y-1.45,1.8,.8,'#b8aa8c')
    d.pg([(70,78),(71.5,74.7),(77.8,74.8),(79.8,78.2)],'#685e54')
    for j in range(5):d.ln([(71+j*1.65,77.8),(72+j*1.3,75.2)],'#b19876',.45)
    # Trussed harbor derrick with a cast-iron bearing and sheave aligned to PULLEY=(143,64).
    d.pg([(89.5,78.8),(94,56.9),(96.2,55.6),(97,78.5)],'#545c58')
    d.pg([(90.5,78.1),(94.7,58.6),(95.1,63.5),(93.3,78.3)],'#a1987d')
    d.ln([(88.1,78.5),(95.5,56.6),(104.6,78.3)],'#6e756a',1.75)
    d.ln([(89.3,78.1),(95.5,58.3)],'#b9a98c',.62)
    d.pg([(94.7,51.6),(97.4,51.8),(143.8,62.4),(144.6,65.1),(141.8,65.1),(96.1,56.3)],'#5c645f')
    d.ln([(95.5,52.1),(142.7,62.9)],'#c3ad89',.83)
    d.ln([(96.4,55.2),(141.3,64.5)],'#8f927e',.62)
    for j in range(9):
        x=99+j*4.7;y=53.1+j*1.06
        d.ln([(x,y+.2),(x+2,y+2.7),(x+4.2,y+.9)],'#778476',.42)
    d.ln([(94.8,52.2),(93.7,43.7),(141.3,62.4)],'#696e68',.5)
    d.ln([(94.4,43.7),(95.7,55.3)],'#9a9f8b',.5)
    d.el(95.9,55.5,2,2,'#5c6764');d.el(95.7,55.25,1.05,.95,'#b2a38c')
    d.el(143,64,2.55,2.5,'#596461');d.el(143,63.85,1.9,1.8,'#ab9f85');d.el(143,64,.9,.85,'#5b6867')
    d.pg([(85,78.5),(85.3,74.3),(94.5,74.1),(97.1,78.5)],'#62675e')
    d.el(90,74.3,3.1,2.8,'#52605c');d.el(89.8,74,2.3,2.15,'#a99879')
    d.el(89.8,74,1.3,1.35,'#687569');d.el(89.7,73.9,.57,.6,'#d1b597')
    # Down-light at end of dock.
    d.ln([(122,79),(121.8,70.3),(125.1,70.2)],'#586463',.86)
    d.ln([(124.4,70.4),(124.3,71.9)],'#767b6c',.37)
    d.pg([(122.7,72.2),(125.9,72.1),(125.3,75.7),(123.1,75.7)],'#6e7367')
    d.pg([(123.4,72.6),(125.2,72.6),(124.8,74.9),(123.6,74.9)],'#f2cf94')
    d.ln([(122.5,72.1),(126,72.1)],'#96957d',.75)
    # Under the surface, wood is gently absorbed into the existing water, not a solid black wall.
    pix=pier.load()
    for yy in range(92*S,pier.height):
        q=clamp((yy/S-92)/67)
        for xx in range(pier.width):
            r,g,b,a=pix[xx,yy]
            if a:pix[xx,yy]=(*mix((r,g,b),'#367f86',.20+q*.37),round(a*(.93-q*.57)))
    pier.save(out/'daybreak-pier.png',optimize=True)
    # Update only the occluder strip of the logical simulation atlas: the water,
    # bed, physics row and all their pixels are identical to the prior revision.
    packed=Image.open(out/'brasswater.png').convert('RGBA')
    fg=Image.new('RGBA',(W,166))
    fg.alpha_composite(shore.resize((W,93),Image.Resampling.LANCZOS))
    fg.alpha_composite(pier.resize((154,163),Image.Resampling.LANCZOS))
    packed.paste(fg,(0,620));packed.save(out/'brasswater.png',optimize=True)
    raster_coast(out)
    from pier_foundations import extend_pier
    extend_pier(out)
def raster_coast(out):
    """Grade large construction masters onto the very same texel grid as the bed.
    One partly covered pixel may carry a soft rim; never sub-pixel scenery at runtime."""
    palettes={
      'pier':'#364d56 #41606a #52646a #5b5856 #74645d #87705d #997b63 #ac8f71 #c3a584 #ddc397 #556b6c #6e807b #8a9790 #aab09f #d0bca0 #f0cf92',
      'estuary':'#6f848c #7c8e93 #8a979d #92949b #a09aa5 #b09ba5 #c39fa3 #d1ada4 #b0a69c #aba49b #bea397 #d0c0a6 #e2cba9 #6c7380 #f0d3a1',
      'clouds':'#a08da4 #ad95a7 #bc9caa #c6a4ad #d0a8aa #dab2ad #e6bfae #edcbb5 #d1b5b1'}
    rgbp={n:[rgb(v) for v in s.split()] for n,s in palettes.items()}
    def limited(v,pal):
        return min(pal,key=lambda k:sum(w*(i-j)**2 for i,j,w in zip(v,k,(.85,1.1,1.0))))
    for name in ['sky','clouds','estuary','pier']:
        path=out/('daybreak-'+name+'.png')
        source=Image.open(path).convert('RGBA')
        sizes={'sky':(960,93),'clouds':(148,112),'estuary':(960,93),'pier':(154,163)}
        img=source.resize(sizes[name],Image.Resampling.BOX)
        px=img.load()
        rng=random.Random(845)
        if name=='sky':
            for y in range(img.height):
                for x in range(img.width):
                    c=px[x,y]
                    # 2x1 clusters only near gradient transitions; never full-screen grain.
                    n=((x//2*13+y*11+(x//7)*17)%19)/19.0
                    rgbv=tuple(min(255,int((v+n*2.1)/3)*3) for v in c[:3])
                    px[x,y]=(*rgbv,255)
        else:
            pal=rgbp[name]
            for y in range(img.height):
                for x in range(img.width):
                    r,g,b,a=px[x,y]
                    if a<({'clouds':27,'estuary':57,'pier':48}[name]): px[x,y]=(0,0,0,0);continue
                    col=limited((r,g,b),pal)
                    if name=='clouds':a=min(210,32*round(a/32))
                    elif name=='pier' and y>=92:
                        col=mix(col,'#48818a',.28);a=min(248,40*round(a/40))
                    else:a=255 if a>125 else 175
                    px[x,y]=(*col,a)
        if name=='estuary':
            # Isolated intertidal ledges, tidal grasses and a sparse distant treeline.
            # The irregular rock facets rhyme with those of the seabed, not a flat vector hill.
            dr=ImageDraw.Draw(img)
            for i in range(90):
                x=rng.randrange(0,960); y=rng.randint(80,91)
                r,g,b,a=px[x,y]
                if a<245 or 514<x<545:continue
                c=mix((r,g,b),'#657d87',rng.uniform(.12,.23)); le=rng.randint(2,10)
                dr.line((x,y,x+le,y),fill=(*c,255))
                if i%3==0:dr.line((x+le//2,y-1,x+le+2,y-1),fill=(*mix((r,g,b),'#bdad9e',.40),255))
            for left,span,yy in [(83,18,79),(181,13,85),(293,34,79),(563,30,84),(682,32,81),(801,28,83)]:
                for cluster in range(2):
                    x=left+rng.randrange(max(2,span//3))+cluster*max(5,span//3)
                    top=next((y for y in range(68,91) if px[x,y][3]>230),yy)
                    col=px[x,min(92,top+2)]
                    if not col[3]:continue
                    c=(*mix(col[:3],'#7b8994',.25),255); w=rng.randint(3,7)
                    dr.polygon([(x,top+1),(x+1,top),(x+w//2,top-1),(x+w//2+1,top-1),(x+w,top+1)],fill=c)
        if name=='pier':
            dr=ImageDraw.Draw(img)
            # Independent grain marks and slate runs; a few glints, not regular stripes.
            for x,y,w in [(8,57,4),(12,53,2),(20,50,4),(27,49,3),(23,54,3),(32,53,2),(38,53,2),(42,56,2)]:
                dr.line((x,y,x+w,y-1),fill=(153,161,144,255))
            for x,y,w in [(5,76,4),(9,74,3),(32,64,2),(32,67,2),(39,70,3),(24,81,6),(62,82,4),(52,83,4),(103,82,5)]:
                dr.line((x,y,x+w,y),fill=(176,149,117,255))
        img.save(path,optimize=True)
    base=Image.open(out/'brasswater.png').convert('RGBA')
    fg=Image.new('RGBA',(960,166))
    fg.alpha_composite(Image.open(out/'daybreak-estuary.png').convert('RGBA'))
    fg.alpha_composite(Image.open(out/'daybreak-pier.png').convert('RGBA'))
    base.paste(fg,(0,620));base.save(out/'brasswater.png',optimize=True)

def clamp(v):return min(1,max(0,v))
if __name__=='__main__':
    make_surface(Path(__file__).resolve().parents[1]/'art')
