"""Ten shop upgrade icons in the brass category-emblem language.

Usage: python tools/shop_upgrade_icons.py [output folder]
Shapes are authored in 32 units and rasterized natively at 48x48 pixels.
"""
import math
import sys
from pathlib import Path
import numpy as np
from PIL import Image
N=48
K=N/32
def ramp(*c): return [tuple(int(x[i:i+2],16) for i in (0,2,4)) for x in c]
BRASS=ramp('432a24','6b432f','96643b','c08d4f','e0b56d','f8e3a8')
COPPER=ramp('3d1d1f','6a342b','9a4e33','c57146','e5a06c','f9d2a4')
TEAL=ramp('15303a','234b56','376c73','5a9691','92c2b0','d5ead0')
STEEL=ramp('1f2b37','384a55','5a6f74','869a93','b7c4b1','eceacf')
ROPE=ramp('54402f','80664a','ad9062','d3b981','ecdba6','fbf3d0')
WOOD=ramp('38231f','573628','7a4e34','9f6d43','c39259','dfb77c')
GLOW=ramp('1e5a62','2f8a8a','4fc0ae','8fe6cb','cdfbe2','ffffff')
DARK=(14,24,33)
class Icon:
    def __init__(s): s.c=np.zeros((N,N,4),np.uint8)
    def p(s,x,y,c):
        # One authoring unit; neighbouring units join without gaps.
        x,y=math.floor(x),math.floor(y)
        for j in range(round(y*K),round((y+1)*K)):
            for i in range(round(x*K),round((x+1)*K)): s.px(i,j,c)
    def px(s,i,j,c):
        if 0<=i<N and 0<=j<N: s.c[j,i]=(*c,255)
    def fill(s,test,shade,r):
        for y in range(N):
            for x in range(N):
                X,Y=(x+.5)/K,(y+.5)/K
                if test(X,Y):
                    v=shade(X,Y)+(.16 if (x+y)%2 else -.16)
                    s.px(x,y,r[int(max(0,min(5,round(v))))])
    def edge(s,test,c=DARK):
        """Internal contour just outside a new part, over existing pixels."""
        for y in range(N):
            for x in range(N):
                X,Y=(x+.5)/K,(y+.5)/K
                if not test(X,Y) and s.c[y,x,3] and any(test(X+a/K,Y+b/K) for a,b in((1,0),(-1,0),(0,1),(0,-1))): s.px(x,y,c)
    def part(s,test,shade,r,edge=True):
        if edge: s.edge(test)
        s.fill(test,shade,r)
    def ball(s,cx,cy,a,b,r,lo=.6,hi=5):
        t=lambda x,y:((x-cx)/a)**2+((y-cy)/b)**2<=1
        s.part(t,lambda x,y:lo+(hi-lo)*max(0,min(1,.52-.36*(x-cx)/a-.44*(y-cy)/b)),r)
    def ring(s,cx,cy,R,w,r,squash=1.0,edge=True):
        def t(x,y):
            d=math.hypot((x-cx)/squash,y-cy); return R-w<=d<=R
        def sh(x,y):
            dx,dy=(x-cx)/squash,y-cy; d=math.hypot(dx,dy) or 1
            k=(d-(R-w/2))/(w/2)
            return 2.7+1.9*k*(-.62*dx/d-.78*dy/d)+.9*(1-abs(k))
        s.part(t,sh,r,edge)
    def box(s,x0,y0,x1,y1,r,axis='x',base=2.6,amp=2.1,edge=True):
        t=lambda x,y:x0<=x<x1 and y0<=y<y1
        def sh(x,y):
            k=((x-x0)/(x1-x0) if axis=='x' else (y-y0)/(y1-y0))
            return base+amp*math.cos((k-.28)*math.pi*1.25)-amp*.35
        s.part(t,sh,r,edge)
    def tube(s,pts,w,r,edge=True,twist=0):
        seg=list(zip(pts,pts[1:]))
        def near(x,y):
            b=(99,0,0,0); L=0
            for (ax,ay),(bx,by) in seg:
                l=math.hypot(bx-ax,by-ay); u=max(0,min(1,((x-ax)*(bx-ax)+(y-ay)*(by-ay))/(l*l)))
                qx,qy=ax+u*(bx-ax),ay+u*(by-ay); d=math.hypot(x-qx,y-qy)
                if d<b[0]: b=(d,x-qx,y-qy,L+u*l)
                L+=l
            return b
        t=lambda x,y:near(x,y)[0]<=w/2
        def sh(x,y):
            d,dx,dy,l=near(x,y); v=3-1.9*(dx*.6+dy*.8)/(w/2)
            if twist: v+=(-1.5,.1,.7,.1)[int((x+y)/.85)%4]
            return v
        s.part(t,sh,r,edge)
    def poly(s,P,sh,r,edge=True):
        def t(x,y):
            h=False;j=len(P)-1
            for i in range(len(P)):
                (a,b),(c,d)=P[i],P[j]
                if (b>y)!=(d>y) and x<(c-a)*(y-b)/(d-b)+a: h=not h
                j=i
            return h
        s.part(t,sh,r,edge)
    def done(s):
        a=s.c[...,3]>0; o=s.c.copy()
        for y in range(N):
            for x in range(N):
                if not a[y,x] and any(0<=x+i<N and 0<=y+j<N and a[y+j,x+i] for i,j in((1,0),(-1,0),(0,1),(0,-1))): o[y,x]=(*DARK,255)
        return Image.fromarray(o)
def rot(cx,cy,a,r): return cx+math.cos(a)*r,cy+math.sin(a)*r
def line():
    s=Icon()
    s.ball(15,24,12,4.6,ROPE,.2,3)
    for k,y in enumerate((23,19,15)):      # stacked coils of laid rope
        a=11.5-k*.6
        s.tube([(15+a*math.cos(t),y+3.6*math.sin(t)) for t in np.linspace(math.pi,0,17)],4.4,ROPE,True,3.1)
    s.tube([(15+10.2*math.cos(t),13.5+3.7*math.sin(t)) for t in np.linspace(0,2*math.pi,25)],3.8,ROPE,True,3.1)
    s.fill(lambda x,y:((x-15)/7.6)**2+((y-13.6)/1.7)**2<1,lambda x,y:0,WOOD)
    s.tube([(20,14),(23,9),(25,6)],3.4,ROPE,True,3.1)
    s.tube([(24.2,7.4),(26,4)],5.0,BRASS); s.ring(27,3.8,3.4,1.7,STEEL)
    return s.done()
def time():
    s=Icon()
    glass=lambda x,y: 6<=y<=26 and abs(x-16)<=1.3+7.2*(abs(y-16)/10)**.62
    s.part(glass,lambda x,y:1.5+1.5*(x<13)+.4*(x>20),TEAL)
    s.fill(lambda x,y:glass(x,y) and 10.5<=y<=15.5 and abs(x-16)<6.6*(abs(y-16)/10)**.62+.8,lambda x,y:4.2-.22*(x-11),BRASS)
    s.fill(lambda x,y:glass(x,y) and y>25.5-5.2*max(0,1-abs(x-16)/7.4) and y<26,lambda x,y:4.4-.22*(x-11),BRASS)
    for y in range(15,22): s.p(16,y,BRASS[5 if y%2 else 4]); 
    for y in range(8,13): s.p(10+(y>10),y,TEAL[5])
    for y in range(21,25): s.p(9 if y>22 else 10,y,TEAL[5])
    for x in (5,24.5): s.box(x,6,x+2.5,26,COPPER)
    for y in (2.5,25.5):
        s.box(3,y,29,y+4,BRASS,'y'); 
        for x in (5,26): s.p(x,y+1.5,BRASS[5]); s.p(x,y+2.5,BRASS[0])
    return s.done()
def speed():
    s=Icon(); c=16
    for k in range(8):
        a=k*math.pi/4
        s.tube([rot(c,c,a,9),rot(c,c,a,12.6)],2.2,WOOD)
        x,y=rot(c,c,a,13.6); s.ball(x,y,1.9,1.9,COPPER,1.6,5)
    s.ring(c,c,11,3.2,BRASS)
    for k in range(8): s.tube([rot(c,c,k*math.pi/4,2),rot(c,c,k*math.pi/4,8.2)],1.9,WOOD[1:]+WOOD[5:],False)
    for k in range(8):
        x,y=rot(c,c,k*math.pi/4+math.pi/8,9.4); s.p(x,y,BRASS[0]); s.p(x-.9,y-.9,BRASS[5])
    s.ball(c,c,3.3,3.3,BRASS,1,5); s.ball(c,c,1.2,1.2,COPPER,0,2)
    return s.done()
def horseshoe(s,cx,cy,R,w,leg,r):
    pts=[(cx-R,cy+leg)]+[(cx+R*math.cos(t),cy+R*math.sin(t)) for t in np.linspace(math.pi,2*math.pi,19)]+[(cx+R,cy+leg)]
    s.tube(pts,w,r)
def capacity():
    s=Icon()
    # finds clinging below: gear, nut, nail
    for k in range(8):
        x,y=rot(9,25,k*math.pi/4+.2,5.0); s.ball(x,y,1.5,1.5,STEEL,1,4)
    s.ring(9,25,4.8,3.0,STEEL,1.0,False)
    s.poly([rot(22.5,25,k*math.pi/3+.3,5.4) for k in range(6)],lambda x,y:3-.28*(x-22)-.34*(y-25),TEAL)
    s.fill(lambda x,y:math.hypot(x-22.5,y-25)<1.9,lambda x,y:0,STEEL)
    horseshoe(s,16,11.2,8.2,6.2,3.5,COPPER)
    for x in (4.7,20.9): s.box(x,14.5,x+6.4,20.5,STEEL,'x',3.0,1.9)
    s.tube([(11,7),(13,5.4),(16,4.6)],1.2,[COPPER[5]]*6,False)
    s.tube([(14.8,20),(16.6,28.6)],1.9,BRASS); s.box(13,19,18,21,BRASS,'x')
    return s.done()
def coin_stack(s,x,ys):
    for y in ys:
        s.box(x-6,y,x+6,y+3,BRASS,'x',2.7,2.2)
        for X in range(int(x-6),int(x+6),2): s.p(X,y+2,BRASS[1])
    y=ys[-1]
    s.ball(x,y,6,2.3,BRASS,2.4,5)
def value():
    s=Icon()
    coin_stack(s,24.5,(26,22,18,14)); 
    s.ball(13.6,17.8,11.4,11.4,BRASS,0,2.4,)
    s.ball(12.6,17,11.0,11.0,BRASS,1.2,5)
    s.fill(lambda x,y:math.hypot(x-12.6,y-17)<8.4,lambda x,y:2.05+.07*(x-12)+.09*(y-17),COPPER)
    s.ring(12.6,17,9.2,1.3,BRASS,1.0,False)
    arc=[(12.6+5.4*math.cos(t),17.2+5.2*math.sin(t)) for t in np.linspace(.12*math.pi,.88*math.pi,15)]
    for o,ink in ((.8,[COPPER[0]]*6),(0,[BRASS[5]]*6)):
        s.tube([(12.6+o,12+o),(12.6+o,22+o)],1.5,ink,False)
        s.tube([(9.4+o,13.9+o),(15.8+o,13.9+o)],1.4,ink,False)
        s.tube([(x+o,y+o) for x,y in arc],1.5,ink,False)
        for d in (-1,1): s.tube([(12.6+d*3.6+o,19.4+o),(12.6+d*5.5+o,17.9+o),(12.6+d*6.3+o,20.6+o)],1.1,ink,False)
        s.ring(12.6+o,10.6+o,1.9,1.05,ink,1.0,False)
    for x,y in ((27,6),(27,7),(27,8),(27,4),(27,5),(25,6),(26,6),(28,6),(29,6)): s.p(x,y,BRASS[5] if (x,y)==(27,6) else BRASS[4])
    return s.done()
def spawn():
    s=Icon()
    for k in range(8):
        x,y=rot(10.5,10,k*math.pi/4+.35,6.3); s.ball(x,y,1.7,1.7,COPPER,1,4.4)
    s.ring(10.5,10,6.2,3.6,COPPER,1.0,False)
    s.tube([(22.5,15),(22.5,8)],6.6,TEAL); s.box(20.9,2.6,24.2,6.4,TEAL,'x'); s.box(20.4,1.4,24.8,3.6,WOOD,'x')
    s.tube([(15.4,14),(17.2,4.6)],2.0,STEEL); s.box(15,3,20,5,STEEL,'x')
    s.box(3,13,29,30,WOOD,'x',2.6,1.3)
    for y in (18,24):
        for x in range(3,29): s.p(x,y,WOOD[0]); s.p(x,y+1,WOOD[4 if x<18 else 3])
    s.tube([(6,28),(26,16)],3.2,WOOD[1:]+WOOD[5:])
    for x in (3,25): s.box(x,13,x+4,30,WOOD[1:]+WOOD[5:],'x',2.6,1.6)
    for x,y in ((2,12),(24,12),(2,26),(24,26)):
        s.box(x,y,x+6,y+5,BRASS,'x',3,1.6); s.p(x+2,y+2,BRASS[0]); s.p(x+3,y+1,BRASS[5])
    return s.done()
def reel():
    s=Icon()
    s.ball(7.5,17,4.6,12,BRASS,.6,3.8)
    s.box(9,9,21,25,ROPE,'y',2.7,2.3)
    for x in np.arange(10.8,20,2.05):   # grooves between line windings
        i=int(x*K); s.c[int(9*K):int(25*K),i,:3]=(s.c[int(9*K):int(25*K),i,:3]*.68).astype(np.uint8)
    s.ball(21,17,5.6,12.2,BRASS,1.0,5)
    s.fill(lambda x,y:((x-21)/3.7)**2+((y-17)/9)**2<1,lambda x,y:2.2+.08*(y-17),COPPER)
    s.ring(21,17,9.6,1.6,BRASS,.42,False)
    s.tube([(21,17),(27.4,11)],2.6,STEEL); s.ball(21,17,2,2.4,STEEL,1.5,5)
    s.box(25.6,7.4,31,12.2,COPPER,'y')
    for (x,y,l) in ((12,5,8),(9,2,11)):       # motion strokes
        for k in range(l): s.p(x+k,y,TEAL[5] if k>l-4 else TEAL[4] if k>2 else TEAL[3])
    return s.done()
def ballast():
    s=Icon()
    s.ring(12.5,6.4,4.7,2.3,STEEL)
    s.box(9.4,9,15.8,13,BRASS,'x')
    s.poly([(8,12.5),(17,12.5),(22.6,29.5),(2.4,29.5)],lambda x,y:4.3-.23*(x-4)-.04*(y-12)+(-1.0 if y>27 else 0),STEEL)
    s.poly([(5.3,20),(19.9,20),(21.2,24),(4,24)],lambda x,y:4.4-.17*(x-5)-(.9 if y>23 else 0),COPPER)
    for x in (7,12,17): s.p(x,21,COPPER[5]); s.p(x,22,COPPER[0])
    for y0 in (8,15,22):
        P=[(22.6,y0),(26.4,y0+3.4),(30.2,y0),(30.2,y0+3),(26.4,y0+6.6),(22.6,y0+3)]
        s.poly(P,lambda x,y,y0=y0:3.7+.3*(26-x)*.3-(y0-15)*-.06,TEAL)
    return s.done()
def pressure():
    s=Icon(); c=16
    s.ball(c,c,14.4,14.4,BRASS,.2,4)
    s.ring(c,c,14.2,5.4,BRASS)
    for k in range(8):
        x,y=rot(c,c,k*math.pi/4+math.pi/8,11.6); s.ball(x,y,1.75,1.75,STEEL,1.6,5)
    s.ring(c,c,9.3,1.9,[(28,20,24),(45,30,31),(66,42,40),(88,57,50),(112,76,62),(140,98,78)])
    g=lambda x,y:math.hypot(x-c,y-c)<7.4
    s.fill(g,lambda x,y:2.5-.13*(x-c)-.17*(y-c),TEAL)
    s.fill(lambda x,y:g(x,y) and 24.5<x+y<28,lambda x,y:4.3,TEAL)
    s.fill(lambda x,y:g(x,y) and 29.6<x+y<31,lambda x,y:3.8,TEAL)
    for x,y in ((18,20),(20,17),(19,18)): s.ring(x+.5,y+.5,1.3,1.0,TEAL,1,False)
    return s.done()
def flux():
    s=Icon()
    s.box(12.4,3,19.6,29,STEEL,'x',2.6,2.1)
    for k in range(5):
        y=7+k*4.1
        s.tube([(8.2,y+2.0),(12,y+2.5),(17,y+1.6),(23.8,y)],3.5,COPPER)
    s.tube([(8.4,25.4),(5.4,26.6),(3.4,29.2)],2.2,COPPER); s.tube([(23.6,7),(26.6,5.6),(28.8,3)],2.2,COPPER)
    s.box(10.6,1.6,21.4,5,BRASS,'y'); s.box(10.6,27.2,21.4,30.6,BRASS,'y')
    for pts in ([(4.5,8),(2.5,11),(4.8,13),(1.8,16),(4.4,19),(3,22)],[(27.5,10),(29.6,13),(27.2,15),(30.2,18),(27.6,21),(29,24)]):
        s.tube(pts,1.7,[GLOW[1],GLOW[2],GLOW[2],GLOW[3],GLOW[3],GLOW[4]],False)
    return s.done()
ICONS=dict(reinforced_line=line,longer_dives=time,faster_steering=speed,magnet_capacity=capacity,reel_speed=reel,
    salvage_value=value,more_scrap=spawn,deepwater_ballast=ballast,pressure_seal=pressure,flux_coil=flux)
if __name__=='__main__':
    out=Path(sys.argv[1] if len(sys.argv)>1 else 'assets/ui/shop_upgrades')
    out.mkdir(parents=True,exist_ok=True)
    for name,draw in ICONS.items(): draw().save(out/f'{name}.png')
