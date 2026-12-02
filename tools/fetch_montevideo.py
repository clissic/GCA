"""Descarga plantas y calles de OpenStreetMap y las pasa a metros locales.

Fuente: © colaboradores de OpenStreetMap, ODbL 1.0.
No usa los archivos derivados de Ahí Voy.
"""
import json
import math
import urllib.request
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "data" / "montevideo" / "ciudad_vieja.json"

SOUTH = -34.9142
WEST = -56.2182
NORTH = -34.8996
EAST = -56.1964
ORIGIN_LAT = (SOUTH + NORTH) * 0.5
ORIGIN_LON = (WEST + EAST) * 0.5

QUERY = f"""
[out:json][timeout:90];
(
  way["building"]({SOUTH},{WEST},{NORTH},{EAST});
  way["highway"~"primary|secondary|tertiary|residential|unclassified|living_street|pedestrian|service"]({SOUTH},{WEST},{NORTH},{EAST});
  way["natural"="water"]({SOUTH},{WEST},{NORTH},{EAST});
  way["natural"="coastline"]({SOUTH},{WEST},{NORTH},{EAST});
  way["waterway"="riverbank"]({SOUTH},{WEST},{NORTH},{EAST});
);
out geom;
"""


def meters(lat: float, lon: float) -> tuple[float, float]:
    x = (lon - ORIGIN_LON) * 111320.0 * math.cos(math.radians(ORIGIN_LAT))
    z = -(lat - ORIGIN_LAT) * 110540.0
    return (round(x, 2), round(z, 2))


def height_of(tags: dict) -> float:
    raw = tags.get("height", "").lower().replace("m", "").strip()
    if raw:
        try:
            return max(2.4, min(120.0, float(raw.split()[0])))
        except ValueError:
            pass
    levels = tags.get("building:levels", "")
    if levels:
        try:
            return max(3.2, min(120.0, float(levels) * 3.2 + 0.8))
        except ValueError:
            pass
    kind = tags.get("building", "yes")
    if kind in ("garage", "shed", "roof", "kiosk", "carport"):
        return 3.2
    if kind in ("church", "cathedral", "civic", "public"):
        return 16.0
    return 9.6


def oneway_of(tags: dict) -> str:
    if tags.get("junction") == "roundabout":
        return "yes"
    raw = tags.get("oneway", "").lower()
    if raw in ("yes", "true", "1"):
        return "yes"
    if raw in ("-1", "reverse"):
        return "-1"
    return ""


def road_width(tags: dict) -> float:
    raw = tags.get("width", "")
    if raw:
        try:
            return max(2.0, min(24.0, float(raw.split(";")[0])))
        except ValueError:
            pass
    kind = tags.get("highway", "")
    return {
        "primary": 14.0,
        "secondary": 12.0,
        "tertiary": 10.0,
        "residential": 8.0,
        "unclassified": 8.0,
        "living_street": 6.0,
        "service": 4.5,
        "pedestrian": 6.0,
    }.get(kind, 7.0)


def ring(nodes: list) -> list[list[float]] | None:
    pts = []
    for node in nodes:
        if "lat" not in node:
            return None
        x, z = meters(node["lat"], node["lon"])
        if not pts or abs(pts[-1][0] - x) > 0.05 or abs(pts[-1][1] - z) > 0.05:
            pts.append([x, z])
    if len(pts) >= 2 and pts[0] == pts[-1]:
        pts.pop()
    if len(pts) < 3:
        return None
    return pts


def area(pts: list[list[float]]) -> float:
    total = 0.0
    for i, point in enumerate(pts):
        nxt = pts[(i + 1) % len(pts)]
        total += point[0] * nxt[1] - nxt[0] * point[1]
    return abs(total) * 0.5


def _cross_water(a: tuple[float, float], b: tuple[float, float], p: tuple[float, float]) -> float:
    # Costa OSM: tierra a la izquierda y agua a la derecha, en este y norte.
    sex = b[0] - a[0]
    sny = a[1] - b[1]
    pex = p[0] - a[0]
    pny = a[1] - p[1]
    return sex * pny - sny * pex


def _inside(poly: list[list[float]], x: float, z: float) -> bool:
    inside = False
    j = len(poly) - 1
    for i, point in enumerate(poly):
        other = poly[j]
        if (point[1] > z) != (other[1] > z):
            cross = (other[0] - point[0]) * (z - point[1]) / (other[1] - point[1]) + point[0]
            if x < cross:
                inside = not inside
        j = i
    return inside


def _nearest_side(coasts: list[list[tuple[float, float]]], x: float, z: float) -> float | None:
    best = 1.0e12
    side = None
    for line in coasts:
        for i in range(len(line) - 1):
            a = line[i]
            b = line[i + 1]
            dx = b[0] - a[0]
            dz = b[1] - a[1]
            span = dx * dx + dz * dz
            if span < 1.0:
                continue
            t = max(0.0, min(1.0, ((x - a[0]) * dx + (z - a[1]) * dz) / span))
            qx = a[0] + dx * t
            qz = a[1] + dz * t
            dist = (x - qx) ** 2 + (z - qz) ** 2
            if dist < best:
                best = dist
                side = _cross_water(a, b, (x, z))
    if side is None or best > 650.0 ** 2:
        return None
    return side


def water_cells(rings: list[list[list[float]]], coasts: list[list[tuple[float, float]]], step: float = 16.0) -> list[list[float]]:
    min_x, max_x, min_z, max_z = 1.0e9, -1.0e9, 1.0e9, -1.0e9
    pools = [rings, [[list(p) for p in line] for line in coasts]]
    for group in pools:
        for line in group:
            for point in line:
                min_x = min(min_x, point[0])
                max_x = max(max_x, point[0])
                min_z = min(min_z, point[1])
                max_z = max(max_z, point[1])
    if min_x > max_x:
        return []
    cells = []
    x = min_x
    while x < max_x:
        z = min_z
        while z < max_z:
            cx = x + step * 0.5
            cz = z + step * 0.5
            wet = any(_inside(poly, cx, cz) for poly in rings)
            if not wet:
                side = _nearest_side(coasts, cx, cz)
                wet = side is not None and side < 0.0
            if wet:
                cells.append([round(x, 1), round(z, 1), round(min(x + step, max_x), 1), round(min(z + step, max_z), 1)])
            z += step
        x += step
    return cells


def fetch_map() -> dict:
    url = f"https://api.openstreetmap.org/api/0.6/map?bbox={WEST},{SOUTH},{EAST},{NORTH}"
    request = urllib.request.Request(url, headers={"User-Agent": "SandboxCenital/0.1 (Montevideo personal prototype)"})
    with urllib.request.urlopen(request, timeout=120) as response:
        root = ET.fromstring(response.read())
    nodes = {}
    trees = []
    for node in root.findall("node"):
        lat = float(node.attrib["lat"])
        lon = float(node.attrib["lon"])
        nodes[node.attrib["id"]] = (lat, lon)
        tags = {tag.attrib["k"]: tag.attrib["v"] for tag in node.findall("tag")}
        if tags.get("natural") == "tree":
            trees.append({"lat": lat, "lon": lon})
    elements = []
    for way in root.findall("way"):
        tags = {tag.attrib["k"]: tag.attrib["v"] for tag in way.findall("tag")}
        geometry = []
        for ref in way.findall("nd"):
            point = nodes.get(ref.attrib["ref"])
            if point is None:
                if geometry:
                    elements.append({"tags": tags, "geometry": geometry})
                    geometry = []
                continue
            geometry.append({"lat": point[0], "lon": point[1]})
        if geometry:
            elements.append({"tags": tags, "geometry": geometry})
    return {"elements": elements, "trees": trees}


def main() -> None:
    try:
        payload = fetch_map()
    except Exception as exc:
        print(f"api.openstreetmap.org {exc}")
        payload = None
    if payload is None:
        endpoints = [
            "https://overpass-api.de/api/interpreter",
            "https://overpass.kumi.systems/api/interpreter",
        ]
        for url in endpoints:
            request = urllib.request.Request(
                url,
                data=QUERY.encode("utf-8"),
                headers={"User-Agent": "SandboxCenital/0.1 (Montevideo personal prototype)"},
            )
            try:
                with urllib.request.urlopen(request, timeout=90) as response:
                    payload = json.loads(response.read().decode("utf-8"))
                break
            except Exception as exc:
                print(f"{url} {exc}")
    if payload is None:
        raise SystemExit("No se pudo descargar OpenStreetMap.")
    buildings = []
    roads = []
    rings = []
    coasts = []
    plazas = []
    paths = []
    for element in payload.get("elements", []):
        tags = element.get("tags", {})
        geom = element.get("geometry", [])
        if tags.get("natural") == "coastline":
            line = []
            for node in geom:
                if "lat" not in node:
                    line = []
                    break
                line.append(meters(node["lat"], node["lon"]))
            if len(line) >= 2:
                coasts.append(line)
            continue
        leisure = tags.get("leisure", "")
        landuse = tags.get("landuse", "")
        if leisure in ("park", "garden", "playground") or landuse in ("grass", "recreation_ground"):
            pts = ring(geom)
            if pts is not None and area(pts) > 70.0:
                plazas.append({"poly": pts, "kind": leisure or landuse})
            continue
        if tags.get("natural") == "water" or tags.get("waterway") == "riverbank":
            pts = ring(geom)
            if pts is not None and area(pts) > 40.0:
                rings.append(pts)
            continue
        if "building" in tags:
            pts = ring(element.get("geometry", []))
            if pts is None or area(pts) < 18.0:
                continue
            buildings.append({
                "h": round(height_of(tags), 2),
                "poly": pts,
                "name": tags.get("name", ""),
            })
        elif "highway" in tags:
            pts = []
            for node in element.get("geometry", []):
                if "lat" not in node:
                    pts = []
                    break
                x, z = meters(node["lat"], node["lon"])
                if not pts or abs(pts[-1][0] - x) > 0.4 or abs(pts[-1][1] - z) > 0.4:
                    pts.append([x, z])
            if len(pts) < 2:
                continue
            if tags.get("highway") in ("footway", "path", "cycleway"):
                paths.append({"w": 2.2, "pts": pts})
                continue
            roads.append({
                "w": road_width(tags),
                "kind": tags.get("highway", ""),
                "oneway": oneway_of(tags),
                "pts": pts,
            })
    water = water_cells(rings, coasts)
    land = meters(-34.9069, -56.2054)
    river = meters(-34.9132, -56.2060)
    bay = meters(-34.9004, -56.2080)

    def wet(point: tuple[float, float]) -> bool:
        if any(_inside(poly, point[0], point[1]) for poly in rings):
            return True
        side = _nearest_side(coasts, point[0], point[1])
        return side is not None and side < 0.0

    print(f"costa={len(coasts)} agua_polys={len(rings)} celdas={len(water)} matriz_agua={wet(land)} rio_agua={wet(river)} bahia_agua={wet(bay)}")
    # Vereda de la esquina de Juncal y Buenos Aires.
    spawn = meters(-34.9070755, -56.2006784)
    city = {
        "name": "Ciudad Vieja",
        "origin": {"lat": ORIGIN_LAT, "lon": ORIGIN_LON},
        "spawn": [spawn[0], spawn[1]],
        "buildings": buildings,
        "roads": roads,
        "water": water,
        "plazas": plazas,
        "paths": paths,
        "trees": [list(meters(tree["lat"], tree["lon"])) for tree in payload.get("trees", [])],
    }
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(city, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(f"edificios={len(buildings)} calles={len(roads)} agua={len(water)} plazas={len(plazas)} senderos={len(paths)} arboles={len(city['trees'])} bytes={OUT.stat().st_size}")


if __name__ == "__main__":
    main()
