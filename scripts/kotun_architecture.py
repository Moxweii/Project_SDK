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
ART_LOTS = {"04a", "05", "10", "16", "22", "23"}
LIGHTS = {"10": "gik", "16": "kvd", "22": "factory", "23": "canteen"}
ROOF_ANGLE = {"04a": 28, "22": 17, "23": 22}
SIGN_SIZE = {"05": (128, 18), "10": (115, 18), "16": (96, 18), "22": (184, 20), "23": (96, 20)}


def front_openings(lot, half_width, story):
    half = half_width
    if lot.id in ("05", "10", "16"):
        center = {"05": 91, "10": 114, "16": 88}[lot.id]
        count = 6 if lot.id == "05" else 4
        wing = np.r_[np.linspace(-half + 78, -center - 53, count),
                     np.linspace(center + 53, half - 78, count)]
        gate = {"05": 64, "10": 80, "16": 72}[lot.id]
        openings = [Opening(0, 0, gate, 92, "door")]
        for level in range(lot.floors):
            h = level * story
            openings.extend(Opening(u, h + 34, 56, 60 if lot.id == "16" else 54) for u in wing)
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
    if lot.id == "22":
        positions = np.linspace(-half + 85, half - 85, 6)
        return [Opening(float(positions[0]), 0, 120, 128, "loading"),
                Opening(float(positions[-1]), 0, 48, 88, "door"),
                *[Opening(float(u), 72, 64, 56) for u in positions[1:-1]],
                Opening(float(positions[-1]), 112, 64, 56)]
    return [Opening(0, 0, 64, 88, "door"), Opening(-half * .73, 35, 76, 64, "warm"),
            Opening(-half * .35, 35, 76, 64, "warm"), Opening(half * .37, 35, 76, 64, "warm")]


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


def rooms(box, lot_id, w, d, story):
    """Неподвижные перегородки с дверными просветами и свободным главным проходом."""
    if lot_id in ("05", "10", "16"):
        for level in range(2):
            base = level * story
            # Коридор проходит вдоль фасада. Дверные просветы ведут в кабинеты за ним.
            for x0, x1 in ((-w + 14, -w * .68 - 24), (-w * .68 + 24, -182),
                           (182, w * .68 - 24), (w * .68 + 24, w - 14)):
                if x0 < x1:
                    box(x0, d * .12, x1, d * .12 + 6, base, base + story - 9, "plaster")
            for u in (-w * .47, w * .47):
                box(u - 3, d * .12, u + 3, d - 14, base, base + story - 9, "plaster")
    elif lot_id == "04a":
        for level in range(2):
            base = level * story
            for u in (-w * .28, w * .28):
                box(u - 3, -d + 14, u + 3, -38, base, base + story - 9, "plaster")
    elif lot_id in ("22", "23"):
        tail = w * (.57 if lot_id == "22" else .48)
        box(tail, -d + 14, tail + 6, -33, 0, story - 12, "plaster")
        box(tail, 33, tail + 6, d - 14, 0, story - 12, "plaster")
        box(tail + 6, d * .25, w - 14, d * .25 + 6, 0, story - 12, "plaster")
        if lot_id == "23":
            box(tail - 38, -d * .78, tail - 6, -46, 0, 39, "tile")
        else:
            for x in np.linspace(-w + 120, tail - 52, 4):
                box(x - 34, d * .48, x + 34, d * .48 + 48, 0, 33, "metal")
                box(x - 27, d * .48 + 3, x + 12, d * .48 + 45, 33, 48, "blue")
