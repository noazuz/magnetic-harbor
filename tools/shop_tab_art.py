"""Shop side-tab plates (R107).

Usage: python tools/shop_tab_art.py [output folder]
Authored as SVG and rasterized by an installed Edge or Chrome, then saved as
transparent PNG at 4x the 640x360 layout size.
"""
import subprocess
import sys
import tempfile
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "art/ui/shop_tabs_r107"
BROWSERS = [
    r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
    r"C:\Program Files\Google\Chrome\Application\chrome.exe",
]

def plate(kind):
    """94x68 layout units. The active plate is open towards the item list."""
    fill, rim, op = {
        "idle": ("#0c232c", "#6f4a28", .75), "hover": ("#1d4650", "#d79a52", 1), "active": ("#7c4b22", "#f0b863", 1)}[kind]
    stop = "#1b414a" if kind == "active" else fill
    shape = "M376 6H34Q6 6 6 34V238Q6 266 34 266H376" if kind == "active" else "M34 6H340Q366 6 366 34V238Q366 266 340 266H34Q6 266 6 238V34Q6 6 34 6Z"
    return (f'<defs><linearGradient id="f"><stop stop-color="{fill}"/><stop offset=".85" stop-color="{stop}"/></linearGradient></defs>'
            f'<path d="{shape}" fill="url(#f)" fill-opacity="{op}" stroke="#170c08" stroke-width="11"/>'
            f'<path d="{shape}" fill="none" stroke="{rim}" stroke-width="6"/>')


def render(name, body, w, h):
    browser = next(b for b in BROWSERS if Path(b).exists())
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as tmp:
        page, shot = Path(tmp, "a.html"), Path(tmp, "a.png")
        page.write_text(f'<!doctype html><style>*{{margin:0}}svg{{display:block}}</style><svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}">{body}</svg>', encoding="utf8")
        subprocess.run([browser, "--headless", "--disable-gpu", "--hide-scrollbars", "--default-background-color=00000000",
                        f"--user-data-dir={Path(tmp, 'profile')}", "--window-size=700,600", f"--screenshot={shot}", page.as_uri()],
                       check=True, capture_output=True)
        Image.open(shot).convert("RGBA").crop((0, 0, w, h)).save(OUT / f"{name}.png", optimize=True)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for kind in ("idle", "hover", "active"):
        render(f"tab_{kind}", plate(kind), 376, 272)
