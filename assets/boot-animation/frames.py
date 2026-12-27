"""Draw the start animation from boot.js and pack it: frames.py OUTPUT.zip

Needs Playwright with Chrome, and Pillow. Only for whoever changes the animation:
the finished file is addon/files/bootanimation.zip.
"""
import io
from pathlib import Path
import sys
import zipfile

from PIL import Image
from playwright.sync_api import sync_playwright

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from tools.bootanimation import write_entry  # noqa: E402

SIZE, FPS, BACK = 720, 30, "#0A1530"
# It draws itself, runs until Android is ready, then ends on the official logo.
PARTS = [(0, 1.8), (1.8, 4.2), (4.2, 5.0)]


def main():
    here = Path(__file__).resolve().parent
    logo = SIZE * .62
    with sync_playwright() as p, zipfile.ZipFile(sys.argv[1], "x") as out:
        browser = p.chromium.launch(channel="chrome")
        page = browser.new_page(viewport={"width": SIZE, "height": SIZE})
        page.set_content(f'<body style="margin:0;background:{BACK};height:{SIZE}px;display:grid;place-items:center"><div id="a" style="width:{logo}px;height:{logo}px"></div></body>')
        page.add_script_tag(path=str(here / "boot.js"))
        write_entry(out, "desc.txt", (f"{SIZE} {SIZE} {FPS}\n" + "".join(f"c {n} 0 part{i} {BACK}\n" for i, n in enumerate((1, 0, 1)))).encode())
        number = 0
        for index, (start, end) in enumerate(PARTS):
            for k in range(round((end - start) * FPS)):
                page.evaluate("t => { document.getElementById('a').innerHTML = svg(t, 1) }", start + k / FPS)
                picture = io.BytesIO()
                Image.open(io.BytesIO(page.screenshot())).convert("RGB").save(picture, "PNG")
                write_entry(out, f"part{index}/{number:04d}.png", picture.getvalue())
                number += 1
        browser.close()


if __name__ == "__main__":
    main()
