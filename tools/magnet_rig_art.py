"""Extract the original seven magnet poses into an editable Godot Sprite2D strip."""
from pathlib import Path
from PIL import Image
POSES=7
CELL_WIDTH=22
CELL_HEIGHT=24
SOURCE_STRIDE=28
SOURCE_Y=128
def extract_magnet(art):
    atlas=Image.open(art/'salvage.png').convert('RGBA')
    strip=Image.new('RGBA',(POSES*CELL_WIDTH,CELL_HEIGHT))
    for pose in range(POSES):
        x=pose*SOURCE_STRIDE
        strip.paste(atlas.crop((x,SOURCE_Y,x+CELL_WIDTH,SOURCE_Y+CELL_HEIGHT)),(pose*CELL_WIDTH,0))
    strip.save(art/'magnet-rig.png',optimize=True)
if __name__=='__main__':
    extract_magnet(Path(__file__).resolve().parents[1]/'art')
