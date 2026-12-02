"""Descarga texturas CC0 de ambientCG y arma las fachadas de revoque."""

import io
import urllib.request
import zipfile
from pathlib import Path

from PIL import Image, ImageEnhance

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets" / "textures" / "library"
CACHE = ROOT / ".tools" / "ambientcg"
BASE = "https://ambientcg.com/get?file="

PACKS = {
    "PavingStones107_1K-JPG.zip": "sidewalk",
    "Plaster001_1K-JPG.zip": "plaster",
    "Grass004_1K-JPG.zip": "grass",
    "Gravel020_1K-JPG.zip": "path",
    "Concrete034_1K-JPG.zip": "roof",
    "RoofingTiles004_1K-JPG.zip": "roof_tiles",
}


def download(name: str) -> Path:
    CACHE.mkdir(parents=True, exist_ok=True)
    target = CACHE / name
    if target.exists() and target.stat().st_size > 10000:
        return target
    url = BASE + name
    print("baja", name)
    request = urllib.request.Request(url, headers={"User-Agent": "MontevideoSandbox/1.0"})
    with urllib.request.urlopen(request, timeout=120) as response:
        target.write_bytes(response.read())
    return target


def color_image(zip_path: Path) -> Image.Image:
    with zipfile.ZipFile(zip_path) as archive:
        color = [item for item in archive.namelist() if item.endswith("_Color.jpg")]
        if not color:
            raise RuntimeError(f"sin color en {zip_path.name}: {archive.namelist()[:8]}")
        with archive.open(color[0]) as handle:
            return Image.open(io.BytesIO(handle.read())).convert("RGB")


def save(image: Image.Image, name: str) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    image.save(OUT / name, optimize=True)
    print(name, image.size)


def tint(image: Image.Image, rgb: tuple[float, float, float]) -> Image.Image:
    pixels = image.load()
    out = Image.new("RGB", image.size)
    dest = out.load()
    width, height = image.size
    for y in range(height):
        for x in range(width):
            r, g, b = pixels[x, y]
            dest[x, y] = (min(255, int(r * rgb[0])), min(255, int(g * rgb[1])), min(255, int(b * rgb[2])))
    return out


def facade(plaster: Image.Image, rgb: tuple[float, float, float]) -> Image.Image:
    wall = tint(plaster.resize((512, 512), Image.Resampling.LANCZOS), rgb)
    wall = ImageEnhance.Contrast(wall).enhance(1.08)
    pixels = wall.load()
    width, height = wall.size

    def shade(x0, y0, x1, y1, color):
        for y in range(y0, y1):
            for x in range(x0, x1):
                pixels[x, y] = color

    shade(0, 0, width, 18, tuple(max(0, c - 28) for c in pixels[20, 8]))
    shade(0, height - 16, width, height, tuple(max(0, c - 36) for c in pixels[20, height - 4]))
    for origin in (96, 292):
        x0, y0, x1, y1 = origin, 78, origin + 124, 360
        shade(x0 - 10, y0 - 14, x1 + 10, y1 + 18, tuple(min(255, c + 18) for c in pixels[x0, y0]))
        shade(x0, y0, x1, y1, (28, 42, 54))
        shade(x0 + 8, y0 + 10, x1 - 8, y0 + 118, (168, 196, 204))
    return wall


def main() -> None:
    images = {}
    for pack, key in PACKS.items():
        try:
            images[key] = color_image(download(pack))
        except Exception as exc:
            print("no", pack, exc)
    if "plaster" not in images or "sidewalk" not in images or "grass" not in images:
        raise SystemExit("Faltan texturas base de ambientCG.")
    save(images["sidewalk"].resize((512, 512), Image.Resampling.LANCZOS), "sidewalk.png")
    save(images["grass"].resize((512, 512), Image.Resampling.LANCZOS), "grass.png")
    if "path" in images:
        save(images["path"].resize((512, 512), Image.Resampling.LANCZOS), "path.png")
    roof = images.get("roof_tiles") or images.get("roof")
    if roof is not None:
        save(roof.resize((512, 512), Image.Resampling.LANCZOS), "roof.png")
    save(facade(images["plaster"], (1.05, 0.98, 0.88)), "facade_a.png")
    save(facade(images["plaster"], (1.08, 0.78, 0.74)), "facade_b.png")
    save(facade(images["plaster"], (0.82, 0.84, 0.88)), "facade_c.png")
    print("listo", OUT)


if __name__ == "__main__":
    main()
