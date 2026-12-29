"""py tools/icon_variants/overview.py -> numbered overview sheets on the game's real tab and HUD plates."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
A=Path(__file__).resolve().parents[2]/'art/ui';V=A/'icon_variants_r108'
F=lambda s:ImageFont.truetype('C:/Windows/Fonts/georgiab.ttf',s)
BG=(14,32,41);CR=(242,226,189)
op=lambda p:Image.open(p).convert('RGBA')
def put(W,m,s,cx,cy):
    m=m.resize((s,s),Image.LANCZOS);W.paste(m,(cx-s//2,cy-s//2),m)
idle,act=op(A/'shop_tabs_r107/tab_idle.png'),op(A/'shop_tabs_r107/tab_active.png')
W=Image.new('RGB',(10*210+20,4*165+60),BG);d=ImageDraw.Draw(W)
for c in range(10):
    d.text((20+c*210+95,28),f'{c+1:02d}',CR,F(28),anchor='mm')
    for r,g in enumerate(('equipment','deepwater','economy','boat')):
        t=(act if r==0 else idle).resize((190,137),Image.LANCZOS);x,y=20+c*210,56+r*165
        W.paste(t,(x,y),t);put(W,op(sorted((V/g).glob('*.png'))[c]),122,x+95,y+68)
W.save(V/'overview_tabs.png')
pl=op(A/'brass_r102/hud_bag.png')
W=Image.new('RGB',(10*210+20,2*360+50),BG);d=ImageDraw.Draw(W)
for r,g in enumerate(('coins','scrap')):
    for c,f in enumerate(sorted((V/g).glob('*.png'))):
        x,y=20+c*210,50+r*360;m=op(f);d.text((x+95,y-22),f'{c+1:02d}',CR,F(28),anchor='mm')
        put(W,m,186,x+95,y+93);p=pl.resize((190,95),Image.LANCZOS);W.paste(p,(x,y+200),p);put(W,m,58,x+58,y+247);d.text((x+122,y+247),'0',CR,F(30),anchor='mm')
W.save(V/'overview_coins_scrap.png')
