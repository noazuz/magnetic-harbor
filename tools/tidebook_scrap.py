"""Six actual salvage finds, hand-drawn on the 32-pixel game atlas grid.

No commercial or symbolic icon base. The dock and both water renderers use the
same artwork. All detail coordinates describe the fixed material silhouettes.
"""
from pathlib import Path
from PIL import Image, ImageDraw

SIZE=32
SELECTED_NAILS='iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAYAAABzenr0AAADkklEQVR4nO2WbWhbZRTH/89Nem96kyYmTZralnSSlinWbp04h1XnC2OObTCcsm774DbUFnFgRYYfxmDgt+FLFYQirCIOtGPUOuoLOqtSJDobtR3rRpK2S2NfkqxJbm7S5Cb3HtlE0brU2BdE6e/jec5zzp/nnPM8D7DKKv9VXn2xnU60HqSlxtH/E+fOtoOU4VSENQPs1dWoyE9g54Y76Kx3mC1WAFes42t7NxOFR+AvsWNnjQzm6cGRnkEEpTRW/AS6Dz9G9koL5NAETn7Whz4phdvKy+C2ikjqSwH/CgsonZtGZDSCl/qvgDHgdocZjOdht1thIcPiswNYVO3amtfTXS4Bk8yBte5KSJKKJzu62Io34W9MZfIYifIodQpIBEMIWeswnzOtm6nCbIZvKoWeJI+zvZ+wJTXhH+kdvMD8V9MQ5Bh+VMzQmA79x/b/aSQ7zk3g6Mc+CHo9HtbJKASHRfKB9wIbHJ1AlbMciTE/QtEk3jzSfl3EM3t20frGemSJQ+9QEAKvw7Htd9OyCrhGz5CPlfi/h2ntrfAG4kjKEh7a0ER6VcPP4RgEkw3d3kvMWcYhLs1hWXrg6N5tpKgCZlSG2NQMTo0n8QR9jYS7EWJkHI80N6HzQw/WVNvw1bcD1+v++eWrSBSYFq7YxJ0HdlPXU4+TJHMIJLIQLTbEmQApLuH5vvPMbHXAL9ZAVjnsc1tx7ptfk19jPEk4NfDdDZuQLZR0x5YHqKXWgKTCIxgMI2c0YZSM0OKzSOdyyItGaFIMX/7gZS33NNL2Lc2IjF0CZ6/Dc6+8VdRYskILL+/fRmZBh+GZDFIEaPk8FE1DLKViJBzFWODyX/Ye2NRIZTdZ4LQ7UFUu4lDHu38rQn8j4+lnd1FoMorp2TkwTcRsVIJQQnjPM7RgwLc9Q+z403tISSvQ4lEUA5tvOL7jfpqU5uC2leD08DTOB0Z/96lb4yaniccmO4+o3oxsnnCzLgvJaAOfSSESjSOuMuxb58CZKwp21xpx6J1PFxTN5hu6Wu6jE55JXBwPFNx4i8tFW11WKMTBZBBg4vO4KAsw8yq+8IXxwkYn0pwFpKkQq2xof/39grHYfENdfT35fb6i7/UHNzaQQclCVyoilSGoqoqxRBoNVgNqKyvQVGVE68mPihewnBy+dx25amtQlkujrbufLdtjVCxvDPzE2pie5FQO/yqP3tmw5L/jKqv8f/kFGXhmIoTbRDEAAAAASUVORK5CYII='
NAMES=("rusty_nails","torn_boot","crushed_can","bent_fork","tangled_wire","bottle_shard")
INK='#39413e'
DARK='#4e5048'
RUST_DARK='#653f2f'
RUST='#a75c39'
RUST_MID='#c17b48'
RUST_LIGHT='#e3aa69'
BRASS='#b69a78'
IVORY='#dfc69e'
PATINA='#668b83'
SLATE='#798781'
STEEL='#a5ac9f'
STEEL_LIGHT='#d7d0b4'
LEATHER='#956c4a'
LEATHER_LIGHT='#c9a06e'
GLASS_DARK='#3e6961'
GLASS='#658f72'
GLASS_MID='#97b38d'
GLASS_LIGHT='#cad7ac'


def modelled_light(tile, kind):
    """A compact directional light pass, painted onto the existing solid texels.

    Top-left illumination travels across material relief; shaded lower/right
    sides make each original object read as a small solid piece, not a flat
    badge. No outlines, alpha changes, halos, filters or scaled silhouettes.
    """
    source = tile.copy()
    result = tile.copy()
    left, top, right, bottom = source.getbbox()
    width, height = max(1, right-left), max(1, bottom-top)
    def occupied(x,y):
        return 0 <= x < SIZE and 0 <= y < SIZE and source.getpixel((x,y))[3]>0
    for y in range(top,bottom):
        for x in range(left,right):
            rgb = source.getpixel((x,y))
            if not rgb[3]:
                continue
            r,g,b,a=rgb
            value=(r+2*g+b)/4
            # Oblique light on curved local surfaces and existing exposed rims.
            # Opposite edges remain real, unpainted body geometry.
            edge_lit = int(not occupied(x-1,y)) + int(not occupied(x,y-1))
            edge_shadow = int(not occupied(x+1,y)) + int(not occupied(x,y+1))
            plane=(.5-(x-left)/width)*5 + (.5-(y-top)/height)*8
            relief=edge_lit*4.5-edge_shadow*5.5+plane
            # Preserve the selected reference's own strong rust shading.
            if kind==0:
                relief*=.68
            # Already dark grooves remain dark; existing bright material faces
            # receive a narrow warm or cool directional rim rather than a stroke.
            if value<65 and relief>0:
                relief*=.40
            if value>140 and relief>0:
                relief+=min(3,edge_lit*1.5)
            adjustment=max(-16,min(16,relief))
            warmth=(1.04,1.0,.90) if kind in (0,1,2,4) else (.93,1.0,1.06)
            result.putpixel((x,y),(*tuple(max(0,min(255,round(channel+adjustment*weight)))
                for channel,weight in zip((r,g,b),warmth)),a))
    return result


def sprites():
    result=[]
    def tile():
        art=Image.new('RGBA',(SIZE,SIZE))
        result.append(art)
        return ImageDraw.Draw(art)

    # Three crossed rusty iron nails: battered broad heads, warm oxidized
    # faces, dark steel underneath. Each shaft has a taper rather than an outline.
    d=tile()
    # rear diagonal, head low-left, point high-right
    d.polygon([(5,21),(9,18),(11,20),(10,24),(7,26),(4,23)],fill='#493c32')
    d.polygon([(5,21),(8,19),(10,20),(7,23)],fill=RUST_MID)
    d.polygon([(9,21),(14,15),(22,7),(23,5),(25,5),(24,9),(17,17),(11,23)],fill='#57473a')
    d.line([(9,21),(14,16),(22,8),(24,5)],fill=RUST,width=2)
    d.line([(9,20),(14,15),(17,12),(20,9)],fill=RUST_LIGHT)
    d.point((7,22),fill='#d79559');d.point((16,15),fill='#6e4937')
    # main nail from upper left, a crooked point and deeply pitted head
    d.polygon([(4,6),(8,5),(11,8),(10,11),(7,11),(4,9)],fill='#594132')
    d.polygon([(4,6),(8,5),(10,7),(7,9),(5,8)],fill=RUST_MID)
    d.line([(5,6),(8,6)],fill=RUST_LIGHT)
    d.polygon([(8,9),(12,11),(17,16),(20,17),(25,21),(26,24),(23,23),(18,20),(15,19),(11,14),(7,11)],fill='#534034')
    d.line([(8,9),(12,12),(17,17),(20,18),(25,22)],fill=RUST,width=3)
    d.line([(9,9),(13,12),(17,16),(20,17),(23,20)],fill=RUST_MID)
    d.line([(10,10),(13,12)],fill=RUST_LIGHT)
    d.point((16,17),fill='#e1a163');d.point((19,19),fill='#77452d')
    d.point((23,21),fill='#d78f53');d.point((8,7),fill='#825038')
    # front upright crooked nail, broad cold-charcoal underside, one lit plane
    d.polygon([(19,7),(23,6),(26,8),(26,10),(23,12),(20,10)],fill='#543d30')
    d.polygon([(20,7),(23,6),(26,8),(23,9)],fill=RUST_MID)
    d.line([(21,7),(24,7)],fill=RUST_LIGHT)
    d.polygon([(22,9),(23,12),(19,17),(17,22),(14,25),(13,25),(14,21),(17,16),(19,12)],fill='#51433b')
    d.line([(22,10),(21,13),(18,17),(16,22),(14,24)],fill=RUST,width=2)
    d.line([(21,12),(18,16),(16,21)],fill=RUST_MID)
    d.point((18,17),fill='#dca56b');d.point((15,23),fill='#c78b58')

    # The selected #04 nail sprite is an exact alpha-isolated sample from the
    # user-approved sheet. The source raster is encoded in this file during
    # authoring so subsequent builds have no image/network dependency.
    if SELECTED_NAILS:
        import base64, io
        result[0]=Image.open(io.BytesIO(base64.b64decode(SELECTED_NAILS))).convert('RGBA')

    # Torn high-top work boot: uneven cuff, actual folded tongue, visible
    # patch stitching, ragged toe hole and a heavy separate sole.
    d=tile()
    d.polygon([(8,4),(12,5),(14,4),(18,6),(18,11),(17,15),(18,18),
               (22,19),(24,21),(24,24),(22,26),(8,26),(6,24),(6,21),
               (8,17),(8,10)],fill=INK)
    d.polygon([(9,6),(12,7),(14,6),(16,7),(16,11),(15,16),(17,19),
               (21,20),(22,21),(22,23),(9,24),(8,22),(10,17)],fill=LEATHER)
    d.line([(9,6),(12,7),(14,6),(16,7)],fill=LEATHER_LIGHT)
    d.polygon([(10,8),(12,9),(12,15),(10,17),(10,13)],fill=LEATHER_LIGHT)
    d.polygon([(13,9),(15,9),(14,16),(15,18),(13,18)],fill=RUST_DARK)
    for y in [10,13,16]:
        d.line([(13,y),(16,y+1)],fill=IVORY)
        d.point((13,y),fill=DARK)
    d.line([(9,19),(11,18),(13,19),(15,19)],fill=BRASS)
    d.line([(8,22),(10,20)],fill=LEATHER_LIGHT)
    # Distinct exposed split at the square toe.
    d.polygon([(19,19),(22,19),(24,21),(23,23),(20,23),(19,22),(21,21)],fill=DARK)
    d.line([(20,20),(22,21),(21,22)],fill=RUST_LIGHT)
    d.line([(8,24),(15,24),(22,23)],fill=LEATHER_LIGHT)
    d.line([(7,25),(22,25)],fill='#6c7061')
    for x in [9,13,17,21]:
        d.point((x,26),fill=DARK)
    d.point((11,16),fill=PATINA);d.point((16,21),fill=RUST_DARK)

    # Ribbed, crushed tin with visible rolled lid, crinkled paper label,
    # angular crease and rusty flecks. Broad highlights survive scaling.
    d=tile()
    d.polygon([(9,4),(19,3),(24,5),(25,9),(23,13),(20,15),
               (23,18),(24,22),(22,26),(14,27),(8,24),(6,20),
               (9,16),(7,11),(7,7)],fill=INK)
    d.polygon([(9,8),(19,6),(23,8),(21,12),(18,15),(21,18),
               (22,22),(20,24),(14,25),(9,23),(8,20),(11,16),(9,12)],fill=SLATE)
    d.ellipse((8,4,24,9),fill=DARK,outline=INK)
    d.arc((9,4,23,9),185,355,fill=STEEL_LIGHT)
    d.ellipse((13,5,20,7),fill=INK)
    d.line([(10,9),(17,10),(22,9)],fill=STEEL_LIGHT)
    # Peeling two-tone old printed label over a ribbed shell.
    d.polygon([(9,11),(16,11),(21,10),(19,13),(16,15),(10,14)],fill=RUST_MID)
    d.line([(10,11),(14,12),(20,11)],fill=IVORY)
    d.line([(10,14),(15,15),(18,14)],fill=RUST_DARK)
    d.line([(10,16),(14,17),(18,16),(21,17)],fill=DARK,width=2)
    d.line([(10,17),(14,18),(18,17)],fill=STEEL_LIGHT)
    d.polygon([(10,19),(15,18),(20,20),(20,22),(15,23),(10,22)],fill=BRASS)
    d.line([(10,20),(15,21),(19,20)],fill=STEEL_LIGHT)
    d.line([(10,22),(15,23),(20,22)],fill=DARK)
    d.line([(10,24),(15,25),(21,24)],fill=STEEL_LIGHT)
    d.point((22,12),fill=RUST);d.point((12,19),fill=PATINA)
    d.point((19,22),fill=RUST_DARK)

    # Bent fork. Actual stem/profile, short four separated prongs and
    # warped neck; restrained metallic worn rim and a dark oxide patch.
    d=tile()
    d.line([(8,27),(12,23),(15,19),(16,16),(15,13),(18,10)],fill=INK,width=4)
    d.line([(8,27),(12,23),(15,19),(16,16),(15,13),(18,10)],fill=SLATE,width=2)
    d.line([(8,26),(11,23),(13,21)],fill=STEEL_LIGHT)
    d.line([(15,18),(15,16)],fill=STEEL)
    d.polygon([(16,9),(19,10),(22,13),(22,15),(19,17),(16,15),(14,12)],fill=INK)
    d.polygon([(16,11),(19,12),(20,14),(19,15),(17,14)],fill=SLATE)
    for prong in [[(16,11),(17,8),(18,4)],[(18,12),(20,8),(21,5)],
                  [(20,13),(22,9),(23,6)],[(21,14),(24,11),(24,8)]]:
        d.line(prong,fill=INK,width=2)
        d.line(prong,fill=STEEL_LIGHT,width=1)
    d.line([(16,13),(18,15),(20,14)],fill=IVORY)
    d.point((13,22),fill=PATINA);d.point((15,18),fill=RUST_MID)
    d.point((7,27),fill=SLATE)

    # Insulated wire: compact hand-wound coil shape rather than a symbolic
    # tangle/spool. Broad oxidized insulation, three parallel turns, raw
    # copper end visible where the old sleeve is torn.
    d=tile()
    # Each loop shares the same diagonal elliptical winding; small openings
    # are transparent. The shallow rim is light, undersides are dark.
    loops=[[(6,15),(7,9),(12,5),(19,5),(24,8),(25,13),(23,18),
            (18,21),(12,21),(8,18),(6,15)],
           [(7,17),(8,11),(13,7),(20,7),(25,10),(26,15),(24,20),
            (19,23),(13,23),(9,20),(7,17)],
           [(8,19),(9,13),(14,9),(21,9),(26,12),(27,17),(25,22),
            (20,25),(14,25),(10,22),(8,19)]]
    for i,path in enumerate(loops):
        d.line(path,fill=INK,width=4)
        d.line(path,fill=('#787d69','#887f65','#8f876d')[i],width=2)
        d.line(path[:5],fill=BRASS,width=1)
        d.line(path[6:9],fill='#65776d',width=1)
    d.line([(7,16),(5,19),(5,23),(9,26),(12,26)],fill=INK,width=3)
    d.line([(7,16),(5,19),(5,23),(9,26),(12,26)],fill=PATINA)
    d.line([(22,23),(23,25),(25,26),(27,26)],fill=INK,width=3)
    d.line([(22,23),(23,25),(25,26),(27,26)],fill=RUST_MID)
    d.line([(25,26),(27,26)],fill=IVORY)
    d.point((10,8),fill=STEEL_LIGHT);d.point((16,7),fill=IVORY)
    d.point((24,14),fill=PATINA)
    d.point((20,25),fill=RUST_DARK)

    # Broken bottle: an actual squat bottle body, narrow angular shoulders and
    # neck cut open with one chipped corner, not a flame or precious crystal.
    d=tile()
    d.polygon([(11,5),(15,5),(17,7),(17,10),(19,11),(23,14),(25,17),
               (25,23),(22,25),(9,25),(6,23),(6,16),(8,13),(11,10)],fill=INK)
    d.polygon([(12,7),(14,7),(16,8),(15,11),(18,12),(22,15),(23,17),
               (23,22),(21,23),(10,23),(8,22),(8,17),(10,14),(12,11)],fill=GLASS)
    # Broken top rim and notch across shoulder.
    d.polygon([(11,5),(13,6),(15,5),(17,7),(15,9),(13,8),(12,7)],fill=GLASS_DARK)
    d.line([(11,5),(13,6),(15,5),(17,7)],fill=GLASS_LIGHT)
    d.line([(12,10),(12,12),(9,15),(8,18)],fill=GLASS_MID,width=2)
    d.line([(15,12),(18,13),(20,15)],fill=GLASS_LIGHT)
    d.polygon([(14,15),(19,16),(21,19),(20,21),(15,21)],fill=GLASS_DARK)
    d.line([(10,20),(10,22),(13,23),(20,23),(22,21)],fill=GLASS_LIGHT,width=1)
    d.line([(8,23),(11,24),(20,24),(23,23)],fill=GLASS_DARK)
    d.line([(12,16),(13,14)],fill=IVORY)
    d.point((16,19),fill=GLASS_MID)
    d.point((21,17),fill=STEEL)

    # Micro-relief made of finite, deterministic material clusters. Only existing
    # opaque pixels are recolored: silhouette, centers and gameplay bounds stay fixed.
    # Grain is deliberately sparse so the texture reads at the native water scale.
    for kind, art in enumerate(result):
        if kind==0 and SELECTED_NAILS:
            continue
        clean=art.copy()
        for y in range(1,SIZE-1):
            for x in range(1,SIZE-1):
                r,g,b,a=clean.getpixel((x,y))
                if not a:
                    continue
                v=(r+2*g+b)/4
                h=(x*131+y*193+kind*79+x*y*17)%101
                upper=not clean.getpixel((x,y-1))[3]
                lower=not clean.getpixel((x,y+1))[3]
                # Lit exterior planes, chipped natural edges instead of black borders.
                offset=0
                if upper and not lower and v<120:
                    offset=9
                elif lower and v<135:
                    offset=-4
                if 75<v<175:
                    if h in (3,4,22,23,24,60,61):
                        offset+=13
                    elif h in (41,42,43,73,74,94):
                        offset-=11
                if offset:
                    grain=(offset,offset*.85,offset*.70) if kind in (0,1,2,4) else (offset*.86,offset,offset*.94)
                    art.putpixel((x,y),(*tuple(max(0,min(255,round(c+d))) for c,d in zip((r,g,b),grain)),a))
    return [modelled_light(tile,kind) for kind,tile in enumerate(result)]


def write_ui(output):
    output=Path(output)
    for name,tile in zip(NAMES,sprites()):
        tile.save(output/(name+'.png'),optimize=True)

if __name__=='__main__':
    write_ui(Path(__file__).resolve().parents[1]/'assets/ui')
