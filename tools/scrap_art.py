"""Original starter salvage sprites for Magnetic Harbor.

Art coordinates below are hand-authored pixel geometry, not gameplay parameters.
The atlas first four rows are depth grades; the remaining rows belong to the
magnet, fish and effects and are never modified here.
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageColor

CELL = 32
ICON_CELL = 24
ITEM_COUNT = 6
DEPTH_GRADES = (
    ((48, 131, 150), 0.25),
    ((39, 106, 130), 0.36),
    ((32, 83, 109), 0.46),
    ((28, 69, 95), 0.54),
)


def sprites():
    """Return six transparent tiles in the same order as the game's catalog."""
    tiles = []
    def tile():
        image = Image.new('RGBA', (CELL, CELL))
        tiles.append(image)
        return ImageDraw.Draw(image)

    # 0 — Rusty nails. Two bent lengths and a stub with unmistakable flat heads.
    d = tile()
    rust_shadow, rust, rust_light = '#674f48', '#a47857', '#c79569'
    d.line([(7, 9), (12, 16), (16, 16), (21, 22)], fill='#444b4c', width=4)
    d.line([(7, 9), (12, 16), (16, 16), (21, 22)], fill=rust, width=2)
    d.line([(5, 7), (9, 6), (10, 8), (6, 11)], fill=rust_shadow, width=2)
    d.line([(5, 7), (9, 6)], fill=rust_light)
    d.line([(24, 9), (19, 14), (20, 19), (15, 25)], fill='#504d45', width=3)
    d.line([(24, 9), (19, 14), (20, 19), (15, 25)], fill='#8a6c55', width=2)
    d.line([(22, 8), (25, 7), (27, 10)], fill='#584e45', width=2)
    d.line([(23, 8), (25, 8)], fill='#b28b61')
    d.line([(9, 22), (15, 19)], fill='#715f4d', width=3)
    d.line([(9, 21), (14, 19)], fill='#b28b61')
    d.rectangle((6, 20, 8, 23), fill='#60574c')
    d.point((14, 16), fill='#d3a370')
    d.point((21, 13), fill='#a6896a')

    # 1 — Torn boot. Folded leather upper, ragged opening, exposed toe and sole.
    d = tile()
    d.polygon([(9,5),(13,5),(14,6),(18,6),(19,9),(18,17),(20,19),
               (25,20),(27,23),(27,25),(24,27),(8,27),(5,25),(5,22),(8,19),(8,8)],
              fill='#494143')
    d.polygon([(10,7),(13,8),(15,7),(17,9),(16,18),(19,21),(24,21),(25,23),
               (23,24),(8,24),(7,22),(10,19)], fill='#8b6f54')
    d.polygon([(10,10),(13,11),(12,18),(10,20),(9,19),(10,13)], fill='#a78862')
    d.polygon([(14,10),(16,10),(15,18),(17,20),(14,20),(13,17)], fill='#715947')
    d.line([(10,7),(12,8),(14,7),(17,9)], fill='#b49269')
    d.line([(14,12),(17,12)], fill='#c0a47a')
    d.line([(13,15),(16,15)], fill='#b8a07a')
    d.line([(13,18),(16,18)], fill='#b8a07a')
    d.line([(9,24),(19,24),(23,23)], fill='#b2946a')
    # Missing toe cap: irregular split and a dark torn edge.
    d.polygon([(21,20),(24,20),(27,22),(24,24),(21,23),(22,22)], fill='#4e4741')
    d.line([(22,20),(24,21),(24,23)], fill='#af8b61')
    d.line([(7,26),(11,26),(13,25),(17,26),(22,26),(25,25)], fill='#66645a')
    for x in (9,15,20,24):
        d.point((x,27), fill='#3f4642')
    d.point((10,21), fill='#a19b70')

    # 2 — Crushed can. Rotten label, dented metal wall, partly exposed top and rim.
    d = tile()
    d.polygon([(9,5),(19,3),(24,5),(25,11),(22,15),(24,19),(22,25),(12,28),
               (7,24),(6,19),(9,15),(6,10)], fill='#485353')
    d.polygon([(9,8),(20,6),(23,8),(21,13),(18,15),(22,20),(20,24),(12,26),
               (9,23),(8,19),(11,15),(8,11)], fill='#9f9678')
    d.polygon([(9,11),(13,10),(19,8),(21,9),(18,13),(12,15),(10,15)], fill='#a17a58')
    d.polygon([(10,17),(14,16),(18,19),(20,22),(17,24),(12,25),(9,22)], fill='#a68461')
    d.line([(9,8),(12,9),(20,7),(23,8)], fill='#d3c4a0')
    d.line([(9,16),(13,15),(16,17),(19,16),(22,17)], fill='#675f50', width=2)
    d.line([(10,18),(13,17),(17,18)], fill='#b9ac86')
    d.line([(12,26),(21,24),(22,22)], fill='#c0b698')
    d.ellipse((9,4,23,9), fill='#757b70', outline='#b3b6a1')
    d.ellipse((13,5,19,7), fill='#4c5a56')
    d.line([(11,6),(15,5)], fill='#d0c5a5')
    d.point((22,11),fill='#5e765e')
    d.point((13,22),fill='#7d856c')

    # 3 — Bent fork. Deliberately skewed neck, chipped grip, separated tines.
    d = tile()
    d.line([(7,25),(13,19),(15,15),(14,12),(19,8)], fill='#495956', width=4)
    d.line([(7,25),(13,19),(15,15),(14,12),(19,8)], fill='#9c9e83', width=2)
    d.line([(7,24),(12,19),(14,15),(13,12)], fill='#c2baa0')
    d.polygon([(17,7),(20,10),(21,12),(18,14),(15,11),(14,9)], fill='#65746d')
    # Four prongs with water gaps in between; one bent outwards.
    for prong in [[(15,9),(18,5),(19,3)],[(17,10),(22,5)],[(19,11),(24,6)],[(20,12),(26,8),(27,5)]]:
        d.line(prong,fill='#515f58',width=2)
        d.line(prong,fill='#aea98e')
    d.line([(16,10),(18,12),(20,11)], fill='#d2c6a6')
    d.line([(8,23),(10,21)], fill='#797b67')
    d.point((15,15),fill='#9b7a60')

    # 4 — Tangled wire. Loops of old copper wire and kinked free tails.
    d = tile()
    shadow, mid, glint = '#4f5a52','#8b856a','#b0a17b'
    curves = [
        [(6,16),(7,10),(12,6),(18,6),(23,9),(25,15),(22,20),(15,21),(11,17),(11,13),(15,10),(19,12),(20,16),(17,19),(12,20),(8,22),(10,25),(15,26)],
        [(5,21),(5,18),(10,12),(16,12),(23,15),(26,20),(24,23),(20,24),(16,21),(12,17),(8,18),(6,24),(4,25)],
        [(13,24),(13,20),(17,16),(23,12),(23,8),(20,5),(16,3),(12,5)],
    ]
    for path in curves:
        d.line(path, fill=shadow,width=3)
        d.line(path, fill=mid)
    for path in [[(8,10),(12,7),(17,7)],[(16,12),(22,15)],[(20,24),(24,22)],[(13,20),(16,17)],[(7,22),(6,24)]]:
        d.line(path,fill=glint)
    d.point((25,15),fill='#a7b294')
    d.point((14,25),fill='#bbad8a')

    # 5 — Bottle shard. A fragment of curved olive bottle with jagged edge,
    # thicker bottom ridge and turquoise specular scratches, not a precious gem.
    d = tile()
    d.polygon([(12,5),(16,9),(18,8),(22,12),(20,15),(26,19),(25,23),(21,27),
               (10,25),(6,19),(9,14),(8,10)], fill='#456b62')
    d.polygon([(12,8),(16,12),(18,11),(20,13),(18,16),(23,20),(22,23),(20,25),
               (11,23),(8,19),(11,14),(10,11)], fill='#799779')
    d.polygon([(11,11),(14,14),(13,19),(10,20),(9,18),(11,14)], fill='#96b095')
    d.polygon([(17,15),(18,18),(21,19),(22,22),(17,23),(14,22),(15,18)], fill='#608a73')
    d.line([(12,6),(16,10),(18,9),(21,12)],fill='#aec2a1')
    d.line([(7,19),(10,23),(15,25),(21,26),(25,23)],fill='#416a62',width=2)
    d.line([(10,22),(15,24),(20,24),(23,22)],fill='#b0c2a0')
    d.line([(15,17),(17,15),(18,13)],fill='#aeb59a')
    d.point((10,17),fill='#c6c6aa')
    return tiles


def underwater(tile, tint, amount):
    """Blend material tones toward local water without changing silhouettes/alpha."""
    result = tile.copy()
    result.putdata([(
        *[round(component * (1 - amount) + water * amount)
          for component, water in zip(pixel[:3], tint)],
        pixel[3]
    ) if pixel[3] else (0, 0, 0, 0) for pixel in tile.getdata()])
    return result


# Adapted Game-icons.net resources; attribution and source links are in
# assets/ui/SALVAGE-ICON-SOURCES.md. Match the bay's established material ramps
# rather than drawing the light dock UI palette directly onto the water.
ITEM_IDS = ("rusty_nails","torn_boot","crushed_can","bent_fork","tangled_wire","bottle_shard")

def lightness(pixel):
    r, g, b = pixel[:3]
    return (r + 2 * g + b) / 4

def harbor_material(icon, reference):
    """Retain the icon silhouette; fit its physical footprint and local palette."""
    box = reference.getbbox()
    icon = icon.crop(icon.getbbox())
    icon.thumbnail((box[2] - box[0], box[3] - box[1]), Image.Resampling.NEAREST)
    colors = sorted({color[:3] for color in reference.getdata() if color[3] > 150}, key=lambda c: (lightness(c), c))
    levels = [lightness(c) for c in icon.getdata() if c[3] > 128]
    low, span = min(levels), max(30, max(levels) - min(levels))
    shaded = Image.new("RGBA",icon.size)
    for y in range(icon.height):
        for x in range(icon.width):
            pixel=icon.getpixel((x,y))
            if pixel[3] <= 102:
                continue
            value=min(1.0,max(0.0,(lightness(pixel)-low)/span))
            shaded.putpixel((x,y), (*colors[round(value*(len(colors)-1))],pixel[3]))
    cell=Image.new("RGBA",(CELL,CELL))
    cell.alpha_composite(shaded,((CELL-shaded.width)//2,(CELL-shaded.height)//2))
    return cell

def detail_material(tile, kind):
    """A little more readable material at the actual 24px and 21px draw sizes.
    This deliberately changes only the existing opaque texels. No halo, enlarged
    outline, or transparency/footprint change. Tiny worn high points come from
    the icon's actual shading, so scratches follow its material and silhouette.
    """
    source = tile.copy()
    result = tile.copy()
    visible = [lightness(c) for c in source.getdata() if c[3] > 128]
    pivot = (min(visible) + max(visible)) * .5
    # Warm rust/leather, cool metal, tarnished copper and glass keep distinct ramps.
    warm = [(1.0, .34, -.25), (.65, .36, -.18), (.54, .42, -.16),
            (.18, .52, .50), (.7, .48, -.15), (-.2, .55, .62)][kind]
    for y in range(source.height):
        for x in range(source.width):
            pixel = source.getpixel((x,y))
            if pixel[3] == 0:
                continue
            luminance = lightness(pixel)
            neighbors = [source.getpixel((nx,ny))
                         for nx,ny in ((x-1,y),(x+1,y),(x,y-1),(x,y+1))
                         if 0<=nx<source.width and 0<=ny<source.height]
            tones = [lightness(c) for c in neighbors if c[3] > 128]
            local = sum(tones)/max(1,len(tones))
            # Enhance the baked material accents instead of globally filtering the image.
            relief = (luminance-pivot)*.22 + (luminance-local)*.17 + 3
            top_exposed = y>0 and source.getpixel((x,y-1))[3]<100
            bottom_exposed = y+1<source.height and source.getpixel((x,y+1))[3]<100
            if top_exposed and luminance>=pivot-12:
                relief += 6
            if bottom_exposed and luminance<pivot:
                relief -= 3
            # A handful of deterministic 2px-wide worn high points on already lit surfaces.
            if luminance>pivot+6 and ((x//2)*187+y*113+kind*79)%31<3:
                relief += 7
            # Modest per-texel bound; no neon or black crush.
            lift=max(-13,min(20,relief))
            accent=max(0,min(5,(luminance-pivot)*.06))
            rgb=tuple(max(0,min(255,round(channel+lift+accent*bias)))
                      for channel,bias in zip(pixel[:3],warm))
            result.putpixel((x,y),(*rgb,pixel[3]))
    assert source.getchannel('A').tobytes()==result.getchannel('A').tobytes()
    return result


# Exact pre-Tidebook physical ink boxes, in 32x32 world-atlas coordinates.
# The new original art is fitted inside these fixed rectangles; no item hitbox,
# renderer offsets, depth band or sprite-cell dimension changes.
TIDEBOOK_BOXES = ((4,5,27,26),(6,4,25,27),(6,3,26,28),
                  (7,4,25,28),(4,4,28,28),(5,5,26,26))

def tidebook_cell(source, box):
    x0,y0,x1,y1 = box
    size = (x1-x0,y1-y0)
    body = source.crop(source.getbbox()).resize(size,Image.Resampling.NEAREST)
    # Tight normalization handles a thin extremity missed by a nearest sample.
    for _ in range(3):
        if body.getbbox()==(0,0,*size):
            break
        body=body.crop(body.getbbox()).resize(size,Image.Resampling.NEAREST)
    cell=Image.new('RGBA',(CELL,CELL))
    cell.paste(body,(x0,y0))
    assert cell.getbbox()==box,(cell.getbbox(),box)
    return cell

def paint_scrap(output):
    """Replace only the first six atlas cells per underwater depth row."""
    output = Path(output)
    atlas_path = output / 'salvage.png'
    atlas = Image.open(atlas_path).convert('RGBA')
    original = atlas.copy()
    ui = Path(__file__).resolve().parents[1] / 'assets' / 'ui'
    # Original hand-painted Tidepool salvage on the actual 32px game grid, shared by dock and water.
    from tidebook_scrap import sprites as tidebook_sprites
    masters=tidebook_sprites()
    icons_by_kind=[tile.resize((32,32),Image.Resampling.NEAREST) for tile in masters]
    for name,icon in zip(ITEM_IDS,icons_by_kind):
        icon.save(ui/(name+'.png'),optimize=True)
    tiles=[tidebook_cell(tile,box) for tile,box in zip(masters,TIDEBOOK_BOXES)]
    for band, (tint, amount) in enumerate(DEPTH_GRADES):
        for index, tile in enumerate(tiles):
            atlas.paste(underwater(tile, tint, amount), (index * CELL, band * CELL))
    # The rest is the existing magnet/sky/fish atlas. Keep it byte-identical.
    y_end = CELL * len(DEPTH_GRADES)
    x_end = ITEM_COUNT * CELL
    assert atlas.crop((0, y_end, atlas.width, atlas.height)).tobytes() == original.crop((0, y_end, atlas.width, atlas.height)).tobytes()
    assert atlas.crop((x_end, 0, atlas.width, y_end)).tobytes() == original.crop((x_end, 0, atlas.width, y_end)).tobytes()
    atlas.save(atlas_path, optimize=True)
    # The scene's native loose-item Sprite2D references an independently
    # imported Texture2D atlas. Keep its item cells in exact RGBA sync with
    # the CPU attached-item Image atlas; preserve every unrelated scene pixel.
    scene_atlas_path = output / 'scene' / 'предмети.png'
    if scene_atlas_path.exists():
        scene_atlas = Image.open(scene_atlas_path).convert('RGBA')
        assert scene_atlas.size == atlas.size
        scene_atlas.paste(atlas.crop((0,0,x_end,y_end)),(0,0))
        assert scene_atlas.crop((0,0,x_end,y_end)).tobytes() == atlas.crop((0,0,x_end,y_end)).tobytes()
        scene_atlas.save(scene_atlas_path,optimize=True)

    icons = Image.new('RGBA', (ITEM_COUNT * ICON_CELL, ICON_CELL))
    for index, tile in enumerate(icons_by_kind):
        icons.paste(tile.resize((ICON_CELL, ICON_CELL), Image.Resampling.NEAREST),
                    (index * ICON_CELL, 0))
    icons.save(output / 'scrap-icons.png', optimize=True)
    return atlas, icons


if __name__ == '__main__':
    paint_scrap(Path(__file__).resolve().parents[1] / 'art')
