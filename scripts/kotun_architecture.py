"""Индивидуальные фасады и помещения эталонной очереди v0.7."""
from dataclasses import dataclass

import numpy as np


@dataclass(frozen=True)
class Opening:
    x: float
    z: float
    width: int
    height: int
    kind: str = "window"

    @property
    def left(self):
        return self.x - self.width / 2

    @property
    def right(self):
        return self.x + self.width / 2


# №10 — публичный исполком, №16 — служебный КВД. Палитра общая, ритм и входы разные.
SLOBODA_HOMES = {"04e", "04zh", "04z"}
ART_LOTS = {"04a", "05", "09", "10", "13", "16", "17", "18", "22", "23"} | SLOBODA_HOMES
LIGHTS = {"10": "gik", "16": "kvd", "17": "nkz", "22": "factory", "23": "canteen"}
ROOF_ANGLE = {"04a": 28, "17": 24, "22": 17, "23": 22}
SIGN_SIZE = {"05": (128, 18), "10": (115, 18), "16": (96, 18), "22": (184, 20), "23": (96, 20)}


def front_openings(lot, half_width, story):
    half = half_width
    if lot.id in ("05", "10", "16", "17"):
        center = {"05": 91, "10": 114, "16": 88, "17": 91}[lot.id]
        count = {"05": 6, "10": 5, "16": 4, "17": 3}[lot.id]
        wing = np.r_[np.linspace(-half + 78, -center - 53, count),
                     np.linspace(center + 53, half - 78, count)]
        gate = {"05": 64, "10": 80, "16": 72, "17": 84}[lot.id]
        openings = [Opening(0, 0, gate, 92, "door")]
        for level in range(lot.floors):
            h = level * story
            openings.extend(Opening(u, h + 34, 62 if lot.id == "10" else 56,
                                    60 if lot.id in ("10", "16") else 54) for u in wing)
            if level:
                openings.append(Opening(0, h + 14, center * 2 - 22, story - 25, "ribbon"))
        return openings
    if lot.id == "04a":
        axes = np.linspace(-half + 67, half - 67, 8)
        entry = {2, 5}
        openings = [Opening(float(u), 0, 52, 89, "door") for i, u in enumerate(axes) if i in entry]
        for k in range(2):
            openings.extend(Opening(float(u), k * story + 32, 48, 57, "home")
                            for i, u in enumerate(axes) if k > 0 or i not in entry)
        return openings
    if lot.id in SLOBODA_HOMES:
        wing = np.r_[np.linspace(-half + 81, -121, 3), np.linspace(121, half - 81, 3)]
        width = 46 if lot.id == "04e" else 55
        return [Opening(0, 0, 90, 100, "door"), Opening(0, story + 30, 45, 54, "window"),
                *(Opening(float(u), k * story + 32, width, 54,
                          "warm" if k == 0 and (i == 2 or (i == 4 and lot.id == "04zh")) else "home")
                  for k in range(lot.floors) for i, u in enumerate(wing))]
    if lot.id == "09":
        axes = np.linspace(-half + 70, half - 70, 8)
        return [Opening(-214, 0, 60, 90, "door"),
                *(Opening(float(u), k * story + 44, 44, 50)
                  for k in range(lot.floors) for u in axes)]
    if lot.id == "13":
        return [Opening(0, 0, 100, 100, "door"),
                *(Opening(u, 31, 123, 80, "warm") for u in (-587, -394, -201, 201, 394, 587))]
    if lot.id == "18":
        return [Opening(0, 0, 64, 91, "door"),
                *(Opening(u, k * story + 38, 48, 56) for k in range(lot.floors) for u in (-223, -123, 123, 223))]
    if lot.id == "22":
        positions = np.linspace(-half + 85, half - 85, 6)
        return [Opening(float(positions[0]), 0, 120, 128, "loading"),
                Opening(float(positions[-1]), 0, 48, 88, "door"),
                *[Opening(float(u), 72, 64, 56) for u in positions[1:-1]],
                Opening(float(positions[-1]), 112, 64, 56)]
    return [Opening(0, 0, 64, 88, "door"), Opening(-half * .73, 35, 76, 64, "warm"),
            Opening(-half * .35, 35, 76, 64, "warm"), Opening(half * .37, 35, 76, 64, "warm")]


def rear_openings(lot, w, story):
    if lot.id in SLOBODA_HOMES:
        return [Opening(w * u, k * story + 38, 48, 52, "home")
                for k in range(lot.floors) for u in (-.77, -.43, .22, .58, .81)]
    if lot.id not in ("10", "13", "16", "17", "22", "23"):
        return []
    door_x = 126 if lot.id == "10" else 0
    result = [Opening(door_x, 0, {"13": 96, "17": 72}.get(lot.id, 52), 89, "door")]
    if lot.id in ("10", "16", "17"):
        for level in range(lot.floors):
            for u in (-w * .66, -w * .37, w * .42, w * .71):
                result.append(Opening(u, level * story + 39, 50, 54, "window"))
    return result


def openings_wall(box, w, d, top, material, openings, *, rear=False):
    """Собирает стену из простенков и перемычек по фактическим границам окон."""
    side = 1 if rear else -1
    v0, v1 = sorted((side * d, side * (d - 14)))
    x_edges = sorted({-w, w, *(q for gap in openings for q in (gap.left, gap.right))})
    for left, right in zip(x_edges, x_edges[1:]):
        middle = (left + right) / 2
        floor = 0
        for gap in sorted((g for g in openings if g.left < middle < g.right), key=lambda g: g.z):
            if gap.z > floor:
                box(left, v0, right, v1, floor, gap.z, material)
            floor = max(floor, gap.z + gap.height)
        if floor < top:
            box(left, v0, right, v1, floor, top, material)


def glazing(box, gap, d, trim, *, rear=False):
    sign = 1 if rear else -1
    z, h = gap.z, gap.z + gap.height
    u0, u1 = gap.left, gap.right
    a, b = sorted((sign * (d - 9), sign * (d - 5)))
    frame = "blue" if gap.kind == "home" and gap.x < -350 else trim
    glass = "glass_warm" if gap.kind == "warm" else "glass"
    for lo, hi in ((u0, u0 + 3), (u1 - 3, u1)):
        box(lo, a, hi, b, z, h, frame)
    box(u0 + 3, a, u1 - 3, b, z, z + 3, frame)
    box(u0 + 3, a, u1 - 3, b, h - 3, h, frame)
    offset = 1 if rear else -1
    for u in ([gap.x - gap.width / 6, gap.x + gap.width / 6] if gap.kind == "ribbon" else [gap.x]):
        box(u - 1.6, a + offset, u + 1.6, b + offset, z + 3, h - 3, frame)
    box(u0 + 3, a + 1, u1 - 3, a + 2, z + 3, h - 3, glass)
    a, b = sorted((sign * (d - 10), sign * (d + 6)))
    box(u0 - 4, a, u1 + 4, b, z - 4, z, "concrete")
