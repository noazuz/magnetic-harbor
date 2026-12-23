from pathlib import Path
from PIL import Image, ImageDraw

# A marine coin, worn copper/brass relief, pixel-grid SVG preserves existing scene URI.
coin=Image.new('RGBA',(32,32)); d=ImageDraw.Draw(coin)
d.ellipse((4,3,28,29),fill='#41362d')
d.ellipse((4,3,27,27),fill='#764c34')
d.ellipse((5,4,26,26),fill='#b47a43')
d.ellipse((7,6,24,24),fill='#75523a')
d.ellipse((8,7,23,23),fill='#a7794d')
d.arc((5,4,26,26),200,350,fill='#e1bc77',width=2)
d.arc((7,6,24,24),190,330,fill='#ca9e60',width=1)
d.arc((5,5,27,27),0,170,fill='#63412d',width=2)
# Raised anchor casting: oxidized dark side, warm embossed rim.
d.ellipse((14,9,18,13),fill='#533e30',outline='#deae6a')
d.line([(16,13),(16,21)],fill='#584333',width=3)
d.line([(15,13),(15,21)],fill='#e2bd7d')
d.line([(11,15),(20,15)],fill='#6a4a30',width=2)
d.line([(11,14),(19,14)],fill='#d4ae70')
d.line([(10,18),(11,21),(15,23),(19,21),(21,18)],fill='#654a32',width=3)
d.line([(10,18),(11,20),(15,22),(19,20),(20,18)],fill='#d0a363')
d.polygon([(9,17),(12,18),(10,20)],fill='#cdaa6d')
d.polygon([(19,18),(22,17),(21,20)],fill='#cdaa6d')
for x,y,c in [(8,9,'#bf9d62'),(11,7,'#d5a363'),(20,8,'#9a7047'),(25,12,'#55766a'),(8,22,'#58786a'),(22,23,'#975f3b'),(12,25,'#d09b61'),(6,16,'#926545'),(24,17,'#cc9658'),(18,25,'#b78f56'),(11,11,'#b88b58'),(20,12,'#d0a16a')]:
    d.point((x,y),fill=c)
coinpath=Path(__file__).resolve().parents[1]/'assets'/'ui'/'coin.svg'
def svg_pixels(im):
    rows=[]
    for y in range(im.height):
        x=0
        while x<im.width:
            p=im.getpixel((x,y)); end=x+1
            while end<im.width and im.getpixel((end,y))==p: end+=1
            if p[3]: rows.append(f'<rect x="{x}" y="{y}" width="{end-x}" height="1" fill="#{p[0]:02x}{p[1]:02x}{p[2]:02x}"/>')
            x=end
    return '<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32" viewBox="0 0 32 32" shape-rendering="crispEdges">\n'+ '\n'.join(rows)+'\n</svg>\n'
coinpath.write_text(svg_pixels(coin),encoding='utf-8')
