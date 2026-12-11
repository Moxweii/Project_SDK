"""Геометрия инфраструктуры, первых зданий и отдельного горизонта."""
from math import cos, radians, sin, tan
from random import Random

import numpy as np
from srctools import Vec
from srctools.vmf import DispFlag, Side, Solid, UVAxis

from kotun_architecture import (ART_LOTS, LIGHTS, ROOF_ANGLE, SIGN_SIZE, SLOBODA_HOMES, Opening,
                                front_openings, glazing, openings_wall, rear_openings)
from kotun_departments import DEPARTMENT_PLANS, DEPARTMENT_SIGNS
from kotun_layout import JUNCTION_APRON, LANDMARKS, LOTS, SEARCH_SITES, WALLS, atlas_bounds
from kotun_landscape import HILL_TRAIL, outside_convex, segment_distances, shore_sections
from kotun_interiors import HOME_PATHS, REFERENCE_LOTS, ROOM_SIGNS, floor_patches, render_home, render_office
from kotun_props import (CONTAINER, CONTAINER_DARK, CRATE, DRUM, LAMPPOST,
                         OUTSIDE_BENCH, TREES, TRUCK, interior_layout, mounted_prop, prop)
from kotun_storeys import Storeys

PREFIX = "wagtail_kotun/"
SKY = "tools/toolsskybox"
NO_DRAW = "tools/toolsnodraw"
SKY_ORIGIN = Vec(14500, 0, 0)
SKY_SCALE = 16
FOG_COLOR = "163 177 186"
FOG_START = 7200
FOG_END = 32800
FOG_DENSITY = .76


def convex(vmf, polygons):
    points = [point for face, _ in polygons for point in face]
    center = sum(points, Vec()) / len(points)
    sides = []
    for vertices, mat in polygons:
        a, b, c = vertices[:3]
        # VMF задаёт внешнюю нормаль обратным порядком трёх точек.
        if (b - a).cross(c - a).dot(center - a) < 0:
            b, c = c, b
        normal = (b - a).cross(c - a).norm()
        if abs(normal.z) > .67:
            u, v = Vec(1, 0, 0), Vec(0, -1, 0)
        else:
            u, v = Vec(-normal.y, normal.x, 0).norm(), Vec(0, 0, -1)
        scale = .16 if mat in (PREFIX + "brick", PREFIX + "silicate") else 1
        sides.append(Side(vmf, [a, b, c], mat=mat, lightmap=32,
                          uaxis=UVAxis(*u, scale=scale), vaxis=UVAxis(*v, scale=scale)))
    return Solid(vmf, sides=sides)


def prism(vmf, top, depth, material, visible=False, skirt=None):
    bottom = [point - Vec(0, 0, depth) for point in top]
    side_mat = PREFIX + material if visible else NO_DRAW
    faces = [(top, PREFIX + material), (bottom, side_mat)]
    for i, current in enumerate(top):
        j = (i + 1) % len(top)
        faces.append(([current, bottom[i], bottom[j], top[j]], PREFIX + skirt if skirt else side_mat))
    return convex(vmf, faces)


def mark(vmf, name, xy, z, angle=0):
    return vmf.create_ent("info_target", targetname="kotun_" + name,
                          origin=Vec(*xy, z), angles=f"0 {angle:g} 0")


def rect(vmf, x0, y0, x1, y1, low, high, material):
    return vmf.make_prism(Vec(x0, y0, low), Vec(x1, y1, high), PREFIX + material).solid


def displacement(vmf, x, y, base, heights, material, power, blend=None):
    low, high = Vec(x[0], y[0], base - 16), Vec(x[-1], y[-1], base)
    terrain = vmf.make_prism(low, high)
    top = Side(vmf, terrain.top.planes, mat=PREFIX + material, lightmap=64,
               uaxis=UVAxis(1, 0, 0, scale=1), vaxis=UVAxis(0, -1, 0, scale=1),
               disp_power=power)
    top.disp_pos = Vec(low.x, low.y, base)
    # От юго-западного угла каждая строка идёт на восток, строки — на север.
    for row, values in enumerate(heights):
        for column, z in enumerate(values):
            vertex = top[column, row]
            vertex.normal = Vec(0, 0, 1)
            vertex.offset_norm = Vec(0, 0, 1)
            vertex.distance = float(z - base)
            if blend is not None:
                vertex.alpha = float(blend[row, column])
    if blend is None:
        top.disp_flags = DispFlag.COLL_NONE
    terrain.solid.sides[terrain.solid.sides.index(terrain.top)] = top
    vmf.add_brush(terrain.solid)


def junction_bands(routes):
    junctions = {}
    for route_id, (_, xy, offsets, _, _, _) in enumerate(routes):
        for i, point in enumerate(xy):
            junctions.setdefault(tuple(np.round(point, 2)), []).append((route_id, i))
    for matches in junctions.values():
        if len(matches) > 1:
            yield [(route_id, np.flatnonzero(abs(routes[route_id][2] - routes[route_id][2][i]) <= JUNCTION_APRON + .01))
                   for route_id, i in matches]


def road_surfaces(routes, ground):
    surfaces = []
    for road, xy, _, transverse, height, _ in routes:
        left = xy + transverse * road.width / 2
        right = xy - transverse * road.width / 2
        # Учитываем реальную сетку рельефа и поперечник, чтобы не было снежных ступеней на настиле.
        rise = np.maximum(ground(left[:, 0], left[:, 1]), ground(right[:, 0], right[:, 1])) + 2
        middle = (left + right) / 2
        rise = np.maximum(rise, ground(middle[:, 0], middle[:, 1]) + 2)
        deck = np.maximum(height, rise)
        surfaces.append((left, right, deck))
    bands = list(junction_bands(routes))
    for _ in range(len(bands) + 2):
        previous = [deck.copy() for _, _, deck in surfaces]
        for connections in bands:
            level = max(surfaces[route_id][2][indices].max() for route_id, indices in connections)
            for route_id, indices in connections:
                surfaces[route_id][2][indices] = level
        for (_, _, offsets, _, _, span), (_, _, deck) in zip(routes, surfaces):
            if span:
                first, last = span
                deck[first:last + 1] = max(deck[first:last + 1])
            # Поднимаем низкие станции, если они образуют слишком резкий перегиб.
            limits = np.diff(offsets) * .17
            for i, limit in enumerate(limits):
                deck[i + 1] = max(deck[i + 1], deck[i] - limit)
            for i in range(len(limits) - 1, -1, -1):
                deck[i] = max(deck[i], deck[i + 1] - limits[i])
        if all(np.array_equal(before, deck) for before, (_, _, deck) in zip(previous, surfaces)):
            break
    else:
        raise ValueError("Отметки дорожных стыков не сошлись")
    return surfaces


def render_roads(vmf, routes, ground):
    aprons = set()
    existing = {}
    for bands in junction_bands(routes):
        for route_id, indices in bands:
            aprons.update((route_id, int(i)) for i in indices[:-1])
    for route_id, ((road, xy, offsets, _, _, span), (left, right, deck)) in enumerate(
        zip(routes, road_surfaces(routes, ground))
    ):
        detail = vmf.create_ent("func_detail")
        if span:
            first, last = span
            bridge_deck = max(deck[first:last + 1])
            mark(vmf, f"bridge_{road.bridge.lower()}", xy[(first + last) // 2], bridge_deck + 8)
            # Устои остаются под береговым концом, а пролёт над руслом свободен.
            for index in (first, last):
                p = xy[index]
                tangent = (xy[index + 1] - xy[index - 1])
                tangent /= np.linalg.norm(tangent)
                normal = np.array([-tangent[1], tangent[0]])
                deck_points = [Vec(*(p + s * tangent + t * normal), bridge_deck - 18)
                               for s, t in ((-38, -road.width / 2), (-38, road.width / 2),
                                            (38, road.width / 2), (38, -road.width / 2))]
                detail.solids.append(prism(vmf, deck_points, 160, "concrete"))
            length = offsets[last] - offsets[first]
            count = 2 if length > 1200 else 1
            for pier in range(1, count + 1):
                distance = offsets[first] + length * pier / (count + 1)
                index = int(np.searchsorted(offsets, distance))
                tangent = (xy[index] - xy[index - 1]) / (offsets[index] - offsets[index - 1])
                normal = np.array([-tangent[1], tangent[0]])
                p = xy[index - 1] + tangent * (distance - offsets[index - 1])
                points = [p + u * tangent + v * normal for u, v in
                          ((-28, -34), (-28, 34), (-14, 53), (14, 53), (28, 34), (28, -34), (14, -53), (-14, -53))]
                cap = bridge_deck - 25
                bottom = min(ground(*q) for q in points) - 18
                detail.solids.append(prism(vmf, [Vec(*q, cap) for q in points], cap - bottom, "concrete", visible=True))
                support = [Vec(*(p + u * tangent + v * normal), bridge_deck - 19)
                           for u, v in ((-33, -76), (33, -76), (33, 76), (-33, 76))]
                detail.solids.append(prism(vmf, support, 14, "concrete", visible=True))
                mark(vmf, f"r4pier_{road.bridge.lower()}_{pier}", p, cap - 32)
            # Бетонный борт и стальные перила по краям пролёта.
            for edge in (left, right):
                a, b = first, last
                for index in range(a, b):
                    c0, c1 = edge[index], edge[index + 1]
                    for floor, size, material in ((0, 8, "concrete"), (38, 4, "metal")):
                        detail.solids.append(beam(vmf, c0, c1, bridge_deck + floor, size, size, material))
                    if index % 2 == 0:
                        detail.solids.append(rect(vmf, c0[0] - 3, c0[1] - 3, c0[0] + 3, c0[1] + 3,
                                                  bridge_deck, bridge_deck + 39, "metal"))
        for index in range(len(xy) - 1):
            a, b = Vec(*left[index], deck[index]), Vec(*right[index], deck[index])
            c, d = Vec(*right[index + 1], deck[index + 1]), Vec(*left[index + 1], deck[index + 1])
            is_bridge = span and span[0] <= index < span[1]
            is_apron = (route_id, index) in aprons and not is_bridge
            pavement = "road_joint" if is_apron else "road_bridge" if is_bridge else (
                "road_slush" if road.urban else "road_packed")
            corners = np.array([(p.x, p.y) for p in (a, b, c, d)])
            # Сплошное основание до грунта по всему поперечнику. Пролёт остаётся пустым.
            across = (corners[[0, 3]] + corners[[1, 2]]) / 2
            probes = np.concatenate([corners, across, (corners + corners[[3, 2, 1, 0]]) / 2])
            depth = 22 if is_bridge else max(36, max(p.z for p in (a, b, c, d)) - min(ground(*probes.T)) + 24)
            crust = "concrete" if is_bridge else "gravel"
            if is_apron:
                # Срезаем общий плоский участок по уже выпущенным полигонам.
                assert abs(deck[index] - deck[index + 1]) < .02
                key = round(float(deck[index]), 3)
                emitted = existing.setdefault(key, [])
                pieces = [corners]
                for cutter in emitted:
                    if np.any(corners.min(axis=0) >= cutter.max(axis=0)) or np.any(corners.max(axis=0) <= cutter.min(axis=0)):
                        continue
                    pieces = [piece for polygon in pieces for piece in outside_convex(polygon, cutter)]
                for polygon in pieces:
                    polygon = np.asarray([q for i, q in enumerate(polygon)
                                          if np.linalg.norm(q - polygon[i - 1]) > .05])
                    if len(polygon) < 3:
                        continue
                    area = polygon[:, 0] @ np.roll(polygon[:, 1], -1) - polygon[:, 1] @ np.roll(polygon[:, 0], -1)
                    if area > 1:
                        detail.solids.append(prism(vmf, [Vec(*q, deck[index]) for q in polygon], depth, pavement, skirt=crust))
                emitted.append(corners)
                continue
            normal = (b - a).cross(c - a).norm()
            polygons = ([a, b, c, d],) if abs(normal.dot(d - a)) < .01 else ([a, b, c], [a, c, d])
            forward = (xy[index + 1] - xy[index]) / (offsets[index + 1] - offsets[index])
            side = np.array([-forward[1], forward[0]])
            scale = road.width / 256
            for polygon in polygons:
                brush = prism(vmf, polygon, depth, pavement, skirt=crust)
                brush.sides[0].uaxis = UVAxis(*side, 0, 128 - (xy[index] @ side) / scale, scale)
                brush.sides[0].vaxis = UVAxis(*forward, 0, offsets[index] - xy[index] @ forward, 1)
                detail.solids.append(brush)
        yield road, offsets, deck


def render_shore_ice(vmf, river, world, ground, water_z, routes, x_limit, y_limit):
    for index, (inner, outer) in enumerate(shore_sections(
        river, world, ground, water_z, [(xy, road.width) for road, xy, *_ in routes]
    ), 1):
        bounds = np.concatenate((inner, outer))
        if np.any(abs(bounds[:, 0]) >= x_limit - 4) or np.any(abs(bounds[:, 1]) >= y_limit - 4):
            continue
        shelf = vmf.create_ent("func_brush", targetname=f"kotun_r4ice_{index:02d}", Solidity=1, disableshadows=1)
        for a, b, c, d in zip(inner, inner[1:], outer[1:], outer):
            points = [Vec(*q, water_z + .62) for q in (a, b, c, d)]
            for triangle in (points[:3], (points[0], points[2], points[3])):
                shelf.solids.append(prism(vmf, triangle, 1.8, "ice_edge"))


def beam(vmf, a, b, low, width, height, material):
    d = b - a
    n = np.array([-d[1], d[0]]) * width / (2 * np.linalg.norm(d))
    top = [Vec(*xy, low + height) for xy in (a + n, a - n, b - n, b + n)]
    return prism(vmf, top, height, material, visible=True)


def render_wall(vmf, world, ground):
    detail = vmf.create_ent("func_detail")
    for chain in WALLS:
        for i in range(len(chain) - 1):
            ends = np.array([world(*point) for point in chain[i:i + 2]])
            length = np.linalg.norm(ends[1] - ends[0])
            sections = np.linspace(*ends, round(length / 160) + 1)
            for a, b in zip(sections, sections[1:]):
                top = round(max(ground(*a), ground(*b)) / 4) * 4 + 128
                low = min(ground(*a), ground(*(a + b) / 2), ground(*b)) - 24
                detail.solids.append(beam(vmf, a, b, low, 14, top - low, "wall"))
        point = np.array(world(*chain[-1]))
        low = ground(*point) - 12
        detail.solids.append(rect(vmf, point[0] - 12, point[1] - 12, point[0] + 12, point[1] + 12,
                                  low, low + 151, "concrete"))
    for name, point in (("gate_e", (704, 517)), ("gate_s", (241, 764))):
        xy = world(*point)
        mark(vmf, name, xy, ground(*xy) + 26)


# Уточнённые отступы внутри кварталов, в HU. Оси улиц и контуры участков задаёт атлас.
BUILDING_SETBACKS = {
    # Сдвиг по X/Y, уменьшение половины ширины фасада и глубины.
    "01": (0, -70, 0, 0), "02": (-32, 0, 0, 0), "03": (0, -70, 0, 0),
    "04d": (0, -11, 0, 60), "04e": (0, -178, 0, 0), "04zh": (0, -178, 0, 0), "04z": (0, -178, 0, 0),
    "05": (-26, 43, 26, 0), "07": (-42, -22, 22, 78), "08": (48, 22, 22, 0),
    "11": (0, 32, 0, 0), "15": (-32, 0, 0, 0), "18": (-57, 0, 0, 0), "19": (0, 0, 0, 32),
}


def building_frame(lot, draft_size, world):
    x0, y0, x1, y1 = atlas_bounds(lot, draft_size)
    x, y = world((x0 + x1) / 2, (y0 + y1) / 2)
    a, b = world(x0, y0)
    ex, ey = x - a - 7, b - y - 7
    if lot.angle:
        axis = (cos(radians(lot.angle)), -sin(radians(lot.angle)))
        width, depth = ex * 1.1, ey * .42
    elif lot.facade in ("W", "E"):
        axis = (0, 1 if lot.facade == "E" else -1)
        width, depth = ey, ex
    else:
        axis = (1 if lot.facade == "S" else -1, 0)
        width, depth = ex, ey
    dx, dy, trim_w, trim_d = BUILDING_SETBACKS.get(lot.id, (0, 0, 0, 0))
    return np.array([x + dx, y + dy]), np.array(axis), width - trim_w, depth - trim_d


FACADES = {
    # Стены, окантовка, крыша, высота этажа в HU, число оконных осей.
    "civic": ("silicate", "frame", "metal", 136, 11),
    "kvd": ("silicate", "frame", "metal", 136, 11),
    "gsr": ("brick", "plaster", "maroon", 130, 5),
    "clinic": ("plaster", "blue", "metal", 130, 7),
    "pr": ("plaster", "blue", "maroon", 115, 6),
    "brick": ("brick", "concrete", "maroon", 118, 7),
    "station": ("plaster", "blue", "metal", 155, 6),
    "utility": ("plaster", "concrete", "metal", 126, 6),
    "workshop": ("brick", "concrete", "metal", 224, 6),
    "factoryworks": ("brick", "concrete", "metal", 211, 6),
    "canteen": ("silicate", "blue", "metal", 148, 5),
    "wood": ("wood", "metal", "maroon", 145, 4),
}
SIGNS = {
    "01": "РАСПРЕДЕЛИТЕЛЬ ОРС", "04e": "ОБЩЕЖИТИЕ № 1", "04zh": "СЕМЕЙНОЕ ОБЩЕЖИТИЕ",
    "04z": "ДОМ КОММУНАЛЬНЫХ СЛУЖБ", "05": "НКТ / БИРЖА ТРУДА", "09": "КПГБ",
    "10": "ИСПОЛКОМ ГИК", "11": "СОВХОЗМАГ", "13": "АВТОВОКЗАЛ",
    "16": "КОМИССАРИАТ КВД", "17": "ПОЛИКЛИНИКА НКЗ",
    "18": "ГРАЖДАНСКИЙ СОЮЗ РАБОЧИХ", "19": "РЕМОНТНЫЙ ЦЕХ ГПХ",
    "20": "КОТЕЛЬНАЯ ГПХ", "22": "ГПХ · ЦЕХ ГРАЖДАНСКИХ ИЗДЕЛИЙ", "23": "СТОЛОВАЯ №1",
}
SIGNS.update(ROOM_SIGNS | DEPARTMENT_SIGNS)
SIGNS["m04"] = "ПЕРВОСТРОИТЕЛЯМ КОТУНИ"
REGISTRIES = {"01": "ors", "05": "nkt", "10": "gik", "16": "kvd", "17": "nkz", "18": "gsr", "19": "gph",
              "st02": "pack", "vdk01": "vdk"}


def stairwell(w, d, story, centered=False):
    # Два марша с разворотом занимают одну и ту же шахту на этажах.
    left = -123 if centered else -w + 78
    right = left + max(132, story * .91)
    landing = right + 56
    front, back = d - 164, d - 14
    if landing >= w - 25 or front <= -d + 104:
        return None
    return left, right, landing, front, back


def build_stairs(box, stair, level, storeys):
    left, right, landing, front, back = stair
    middle = (front + back) / 2
    h, steps, riser = storeys.flight(level)
    half = storeys.rise / 2
    stride = (right - left) / steps
    for step in range(steps):
        x0 = left + step * stride
        top = h + (step + 1) * riser
        box(x0, front, x0 + stride, middle - 2, top - 12, top, "concrete")
        x1 = right - step * stride
        back_top = top + half
        box(x1 - stride, middle + 2, x1, back, back_top - 12, back_top, "concrete")
    box(right, front, landing, back, h + half - 12, h + half, "concrete")
    box(right + 1, front, landing - 1, front + 4, h + half, h + half + 36, "metal")
    box(right + 1, back - 4, landing - 1, back, h + half, h + half + 36, "metal")


def floor_panel(box, x0, y0, x1, y1, low, high, material, patches, ceiling):
    touched = [(max(x0, a), max(y0, b), min(x1, c), min(y1, e), finish)
               for a, b, c, e, finish in patches if a < x1 and c > x0 and b < y1 and e > y0]
    xs = sorted({x0, x1, *(x for a, _, b, _, _ in touched for x in (a, b))})
    ys = sorted({y0, y1, *(y for _, a, _, b, _ in touched for y in (a, b))})
    for left, right in zip(xs, xs[1:]):
        for front, back in zip(ys, ys[1:]):
            finish = next((name for a, b, c, e, name in touched
                           if a <= left and c >= right and b <= front and e >= back), material)
            slab = box(left, front, right, back, low, high, finish)
            if ceiling:
                slab.sides[1].mat = PREFIX + "plaster"


def building_stairs(lot_id, w, d, story):
    if lot_id == "04a":
        return tuple((u - 72, u + 60, u + 116, d - 164, d - 14) for u in (-228, 228))
    stair = stairwell(w, d, story, lot_id in ("05", "10", "16"))
    assert stair is not None, lot_id
    if lot_id == "16":
        left, right, landing, front, back = stair
        # Задняя дверь КВД остаётся на прежней оси. Марш сдвинут влево от прохода.
        return ((left - 110, right - 110, landing - 110, front, back),)
    return (stair,)


def cut_floor(box, stairs, w, d, level, storeys, material, patches):
    _, _, _, front, back = stairs[0]
    h = storeys.floor(level)
    spans = [-w + 8, *(x for left, _, landing, _, _ in stairs for x in (left, landing)), w - 8]
    cuts = [(-w + 8, -d + 8, w - 8, front), (-w + 8, back, w - 8, d - 8),
            *((left, front, right, back) for left, right in zip(spans[::2], spans[1::2]))]
    for x0, y0, x1, y1 in cuts:
        floor_panel(box, x0, y0, x1, y1, storeys.ceiling(level - 1), h, material, patches, True)
    rail = 36
    for left, _, landing, _, _ in stairs:
        box(left, front - 4, landing, front, h, h + rail, "metal")
        box(landing, front, landing + 4, back, h, h + rail, "metal")
        box(left - 4, front + 3, left, (front + back) / 2 - 2, h, h + rail, "metal")


def foundation(center, tangent, w, d, ground):
    normal = np.array([-tangent[1], tangent[0]])
    front = center - normal * (d + 12)
    u, v = np.meshgrid(np.linspace(-w + 6, w - 6, 9), np.linspace(-d + 6, d - 6, 7))
    footprint = center + u[..., None] * tangent + v[..., None] * normal
    heights = np.asarray(ground(footprint[..., 0], footprint[..., 1]))
    return max(ground(*front), heights.max()) + 8, heights.min()


def render_buildings(vmf, world, ground, draft_size):
    for lot in LOTS:
        center, tangent, w, d = building_frame(lot, draft_size, world)
        normal = np.array([-tangent[1], tangent[0]])
        height = ground(*center)
        if not lot.kind:
            mark(vmf, "reserve_" + lot.id, center, height + 12)
            continue
        detail = vmf.create_ent("func_detail")
        front = center - normal * (d + 12)
        floor, lowest_terrain = foundation(center, tangent, w, d, ground)
        base = min(floor - 18, ground(*(center + normal * d)), ground(*(center - normal * d)),
                   ground(*(center + tangent * w)), ground(*(center - tangent * w))) - 12
        mark(vmf, "lot_" + lot.id, front, floor + 12)
        wall, band, roof, story, bays = FACADES[lot.kind]
        art = lot.id in ART_LOTS
        reference = lot.id in REFERENCE_LOTS
        department = DEPARTMENT_PLANS.get(lot.id)
        designed = reference or department is not None
        if lot.id in ("04a", "05"):
            wall, band = "silicate", "frame"
        elif lot.id == "09":
            wall, band, roof = "silicate", "frame", "metal"
        elif lot.id == "17":
            wall, band, roof = "silicate", "paint_clinic", "roof_clinic"
        thickness = 14 if art else 9
        storeys = Storeys(floor, story, 10 if lot.kind in ("civic", "kvd", "utility", "clinic") else 8, lot.floors)
        top = storeys.floor(storeys.count)
        door = 66 if lot.kind == "workshop" else 45
        door_top = 124 if lot.kind == "workshop" else 100

        def point(u, v, h):
            return Vec(*(center + tangent * u + normal * v), floor + h)

        def box(x0, y0, x1, y1, low, high, material, *, owner=detail):
            points = [point(u, v, high) for u, v in ((x0, y0), (x1, y0), (x1, y1), (x0, y1))]
            solid = prism(vmf, points, high - low, material, visible=True)
            owner.solids.append(solid)
            return solid

        def plaque(u, v, z, key, width, height=16):
            left = u - width / 2
            sign = box(left, v - 1.5, left + width, v, z, z + height, "frame").sides[2]
            sx, sy = width / 512, height / 128
            sign.mat = PREFIX + "sign_" + key
            sign.uaxis = UVAxis(*tangent, 0, -(center @ tangent + left) / sx, sx)
            sign.vaxis = UVAxis(0, 0, -1, (floor + z + height) / sy, sy)

        def sliding(u, width, height, *, rear=False, index=1, loading=False):
            angle = np.degrees(np.arctan2(tangent[1], tangent[0]))
            direction = "-90 0 0" if loading else f"0 {angle:g} 0"
            suffix = "" if index == 1 and not rear else f"_r{index}" if rear else f"_{index}"
            leaf = vmf.create_ent("func_door", targetname="kotun_entry_" + lot.id + suffix, speed=128,
                                  wait=4, lip=-3, movedir=direction, spawnflags=1024)
            a, b = (-d + 2, -d + 7) if not rear else (d - 7, d - 2)
            if loading:
                # Подъёмная секция уходит внутрь высокой кровли. Ход ограничен низом перемычки.
                leaf["lip"] = "18"
            box(u - width / 2 + 2, a, u + width / 2 - 2, b, 1.3, height - 2, "door", owner=leaf)
            return leaf

        box(-w, -d, w, d, base - floor, -2, "concrete")
        finish = "tile" if lot.kind in ("clinic", "station", "civic", "canteen") or lot.id == "12" else (
            "wood" if lot.kind in ("pr", "wood") or lot.id.startswith("04") else "concrete"
        )
        patches = floor_patches(lot.id, w, d)
        if reference or lot.id in ("10", "13", "16", "18"):
            finish = "terrazzo"
        elif lot.id == "09":
            finish = "lino"
        floor_panel(box, -w, -d, w, d, -2, 0, finish, patches, False)
        rear = rear_openings(lot, w, story)
        if rear:
            openings_wall(box, w, d, top, wall, rear, rear=True)
        else:
            box(-w, d - thickness, w, d, 0, top, wall)
        box(-w, -d + thickness, -w + thickness, d - thickness, 0, top, wall)
        box(w - thickness, -d + thickness, w, d - thickness, 0, top, wall)
        if art:
            openings = front_openings(lot, w, story)
            openings_wall(box, w, d, top, wall, openings)
            entries = [gap for gap in openings if gap.kind in ("door", "loading")]
            door_top = min(gap.height for gap in entries)
        else:
            box(-w, -d, -door, -d + 9, 0, top, wall)
            box(door, -d, w, -d + 9, 0, top, wall)
            box(-door, -d, door, -d + 9, door_top, top, wall)
            entries = [Opening(0, 0, door * 2, door_top, "door")]
        # Низкий пандус выводит на открытый, освещённый первый этаж.
        for index, gap in enumerate(entries, 1):
            span = gap.width / 2 + (9 if art else 0)
            ramp_distance = {"05": 58, "17": 128}.get(lot.id, 88)
            left, right = gap.x - span, gap.x + span
            ramp_tips = [center - normal * (d + ramp_distance) + tangent * u for u in (left, right)]
            tip_a, tip_b = (min(floor - .5, ground(*tip) + 1) - floor for tip in ramp_tips)
            ramp = [point(left, -d - ramp_distance, tip_a), point(right, -d - ramp_distance, tip_b),
                    point(right, -d, 0), point(left, -d, 0)]
            depth = max(32, floor - lowest_terrain + 24)
            detail.solids.extend([prism(vmf, ramp[:3], depth, "concrete", skirt="concrete"),
                                  prism(vmf, [ramp[0], ramp[2], ramp[3]], depth, "concrete", skirt="concrete")])
            for u in (gap.left - 3, gap.right + 3):
                box(u - 3, -d - 3, u + 3, -d + thickness, 0, gap.height, band)
            if lot.kind != "workshop":
                leaf = sliding(gap.x, gap.width, gap.height, index=index, loading=gap.kind == "loading")
                box(gap.right - 19, -d, gap.right - 9, -d + 2, 39, 43, "metal", owner=leaf)
            if art and gap.kind != "loading":
                canopy = 57 if lot.id != "05" else 43
                trim = "metal" if lot.id == "04a" and index == 2 else band
                box(left - 17, -d - canopy, right + 17, -d + 1, gap.height + 8, gap.height + 15, trim)
                if lot.id == "04a":
                    plaque(gap.x, -d - canopy, gap.height + 8, f"house{index}", 76, 8)
            if art and lot.id in ("05", "09", "10", "13", "16", "17", "23") and gap.kind == "door":
                # Тамбур с боковыми стенками и свободным внутренним выходом.
                for u in (left - 3, right + 3):
                    box(u - 3, -d + thickness, u + 3, -d + 79, 0, gap.height + 5, "plaster")
        for gap in rear:
            if gap.kind != "door":
                glazing(box, gap, d, band, rear=True)
                continue
            sliding(gap.x, gap.width, gap.height, rear=True)
            approach = 126 if lot.id == "17" else 75
            far = center + normal * (d + approach) + tangent * gap.x
            at = min(ground(*far) + 1, floor - .5) - floor
            ramp = [point(gap.left, d, 0), point(gap.right, d, 0),
                    point(gap.right, d + approach, at), point(gap.left, d + approach, at)]
            detail.solids.extend([prism(vmf, ramp[:3], 40, "concrete", skirt="concrete"),
                                  prism(vmf, [ramp[0], ramp[2], ramp[3]], 40, "concrete", skirt="concrete")])
            box(gap.left - 13, d - 2, gap.right + 13, d + 49, 99, 105, "metal")
        stairs = building_stairs(lot.id, w, d, story) if lot.floors > 1 else ()
        stair = stairs[0] if stairs else None
        roof_slab = box(-w - 5, -d - 5, w + 5, d + 5, storeys.ceiling(storeys.count - 1), top, roof)
        roof_slab.sides[1].mat = PREFIX + "plaster"
        roof_angle = ROOF_ANGLE.get(lot.id, 0)
        # Снег входит в материал поверхности. Масштаб вдоль ската определяется его реальной глубиной.
        along = center @ tangent
        across = center @ normal
        phase = sum(lot.id.encode("ascii")) * 37 % 256
        if roof == "maroon" or lot.kind == "wood" or roof_angle:
            overhang = 18 if lot.id == "04a" else 6
            edge = d + overhang
            hip = [point(u, v, top) for u, v in ((-w - 7, -edge), (w + 7, -edge),
                                                (w + 7, edge), (-w - 7, edge))]
            height = (edge if lot.id == "04a" else d) * tan(radians(roof_angle)) if roof_angle else d * .12
            ridge_a, ridge_b = point(-w - 7, 0, top + height), point(w + 7, 0, top + height)
            faces = [(hip, NO_DRAW), ([hip[0], hip[1], ridge_b, ridge_a], PREFIX + roof),
                     ([hip[3], hip[2], ridge_b, ridge_a], PREFIX + roof),
                     ([hip[0], hip[3], ridge_a], PREFIX + wall),
                     ([hip[1], hip[2], ridge_b], PREFIX + wall)]
            solid = convex(vmf, faces)
            detail.solids.append(solid)
            surface = {"04zh": "roof_slope_slate", "04z": "roof_slope_slate"}.get(lot.id, {
                "maroon": "roof_slope_maroon", "roof_clinic": "roof_slope_clinic", "metal": "roof_slope_slate",
            }[roof])
            for side, face in ((-1, solid.sides[1]), (1, solid.sides[2])):
                face.mat = PREFIX + surface
                face.uaxis = UVAxis(*tangent, 0, phase + side * 47 - along / .8, .8)
                face.vaxis = UVAxis(*(-normal * side), 0, 1 + (across * side + edge) * 254 / edge, edge / 254)
            if lot.id == "04a":
                crown = top + height
                box(-w - 9, -5, w + 9, 5, crown - 2, crown + 3, "maroon")
                for side in (-1, 1):
                    eave = side * edge
                    box(-w - 6, eave - 2, w + 6, eave + 2, top - 4, top + 2, "metal")
                    for x in (-w + 18, w - 18):
                        box(x - 2, eave - 2, x + 2, eave + 2, 20, top - 3, "metal")
                for u in (-w * .68, w * .51):
                    box(u - 15, -29, u + 15, -7, crown - 32, crown + 13, "brick")
                    box(u - 18, -32, u + 18, -4, crown + 13, crown + 17, "metal")
            elif lot.angle:
                box(-w - 7, -3, w + 7, 3, top + height - 1, top + height + 2, roof)
                for v in (-edge, edge):
                    box(-w - 6, v - 2, w + 6, v + 2, top - 3, top + 2, "metal")
                    u = (-1 if lot.id == "04zh" else 1) * (w - 18)
                    box(u - 2, v - 2, u + 2, v + 2, 20, top, "metal")
                u = w * (-.55 if lot.id == "04zh" else .43)
                box(u - 10, -13, u + 10, 7, top + height - 6, top + height + 21, wall)
                box(u - 12, -15, u + 12, 9, top + height + 21, top + height + 25, "metal")
        else:
            face = roof_slab.sides[0]
            sx, sy = (w + 5) * 2 / 254, (d + 5) * 2 / 254
            face.mat = PREFIX + "roof_flat_snow"
            face.uaxis = UVAxis(*tangent, 0, 1 + (w + 5 - along) / sx, sx)
            face.vaxis = UVAxis(*(-normal), 0, 1 + (d + 5 + across) / sy, sy)
            if art:
                for v in (-d - 5, d - 1):
                    box(-w - 5, v, w + 5, v + 6, top - 1, top + 14, band)
                for u in (-w - 5, w - 1):
                    box(u, -d + 1, u + 6, d - 1, top - 1, top + 14, band)
        if art:
            for u in (-w + 38, w - 38):
                box(u - 2, -d - 6, u + 2, -d - 1, 4, top - 4, "metal")
            for gap in openings:
                if gap.kind not in ("door", "loading"):
                    glazing(box, gap, d, band)
                    if lot.id == "04a" and gap.z > story and abs(gap.x) > w - 75:
                        u, h = gap.x, gap.z - 10
                        box(u - 34, -d - 37, u + 34, -d, h - 5, h, "concrete")
                        box(u - 33, -d - 36, u + 33, -d - 33, h, h + 26, "blue")
                        box(u - 32, -d - 35, u + 32, -d - 34, h + 26, h + 70, "glass_warm" if u < 0 else "glass")
                        for x in (u - 34, u, u + 32):
                            box(x, -d - 37, x + 2, -d - 31, h + 25, h + 72, "wood" if u < 0 else "metal")
                        for x in (u - 34, u + 31):
                            box(x, -d - 33, x + 3, -d, h, h + 26, "blue")
                            box(x, -d - 33, x + 1, -d - 3, h + 26, h + 69, "glass")
                        box(u - 34, -d - 37, u + 34, -d, h + 72, h + 75, "frame")
            for u in (-w * .61, w * .54):
                box(u - 17, d * .43, u + 17, d * .43 + 29, top, top + 16, "metal")
        for level in range(storeys.count):
            h = storeys.floor(level)
            ceiling = storeys.ceiling(level)
            box(-w - 2, -d - 2, w + 2, -d + 1, h + story - 13, h + story - 7, band)
            if level:
                cut_floor(box, stairs, w, d, level, storeys, finish, patches)
            if level + 1 < storeys.count:
                for shaft in stairs:
                    build_stairs(box, shaft, level, storeys)
                    left, right, landing, front, back = shaft
                    if designed:
                        _, steps, rise = storeys.flight(level)
                        stride = (right - left) / steps
                        half = story / 2
                        for v, up, start in ((front + 7, 1, h), (back - 7, -1, h + half)):
                            ends = (left, right) if up == 1 else (right, left)
                            rail = [point(u, y, start + dz + 36) for u, y, dz in
                                    ((ends[0], v - 2, 0), (ends[1], v - 2, half),
                                     (ends[1], v + 2, half), (ends[0], v + 2, 0))]
                            detail.solids.append(prism(vmf, rail, 3, "metal", visible=True))
                            for step in (1, steps // 2, steps - 1):
                                u = ends[0] + up * (step + .5) * stride
                                bottom = start + (step + 1) * rise
                                box(u - 1.5, v - 1.5, u + 1.5, v + 1.5, bottom, bottom + 32, "metal")
                    vmf.create_ent("light", origin=point((right + landing) / 2, back - 31, h + story + 44),
                                   _light="226 218 192 115", _distance=310)
            mark(vmf, f"floor_{lot.id}_f{level + 1:02d}", center, storeys.world_floor(level))
            span = min((w - 25) / bays, 36)
            for u in np.linspace(-w + span * 1.5, w - span * 1.5, bays) if not art else ():
                if not level and abs(u) < door + span + 9:
                    continue
                box(u - span, -d - 2.2, u + span, -d + .8, h + 40, h + story - 24, band)
                box(u - span + 4, -d - 3.2, u + span - 4, -d - 2, h + 44, h + story - 28, "window")
                box(u - 1.5, -d - 4.3, u + 1.5, -d - 3.1, h + 44, h + story - 28, band)
                box(u - span - 3, -d - 5, u + span + 3, -d + 1, h + 36, h + 40, "concrete")
            if not art:
                # На задней стороне сплошной переплёт в одном элементе вместо двух наложенных рам.
                for u in np.linspace(-w + span * 2, w - span * 2, min(3, max(2, bays // 2))):
                    box(u - span, d - .8, u + span, d + 2.2, h + 43, h + story - 28, "window")
            if d > 148 and lot.id in ("04b", "04v", "04g", "04d"):
                for u, sign in ((-w, -1), (w, 1)):
                    x0, x1 = sorted((u - sign, u + 3 * sign))
                    box(x0, -d * .36, x1, -d * .05, h + 44, h + story - 29, "window")
            # Светильники и обстановка у стен, вне шахты лестницы.
            def lamp(u, v, name, tint):
                box(u - 19, v - 7, u + 19, v + 7, ceiling - 5, ceiling, "fixture")
                placement = point(u, v, ceiling)
                mark(vmf, f"fixture_{lot.id}_f{level + 1:02d}_{name}", (placement.x, placement.y), placement.z)
                lamp = vmf.create_ent("light", origin=point(u, v, ceiling - 10),
                                      _light=tint, _distance=380 if designed else 460, _lightHDR="-1 -1 -1 1")
                if lot.id == "17" and name.startswith("emergency"):
                    lamp["targetname"] = "kotun_light_nkz_emergency"
                elif lot.id in LIGHTS:
                    lamp["targetname"] = "kotun_light_" + LIGHTS[lot.id]
                elif lot.id == "05":
                    group = "corridor" if name.startswith("corridor") else "rooms"
                    lamp["targetname"] = "kotun_light_nkt_" + group
            angle = np.degrees(np.arctan2(tangent[1], tangent[0]))
            if designed:
                phase = "r2" if reference else "r3"
                def partition(axis, at, lo, hi, gates, paint):
                    vertical = axis == "y"

                    def segment(start, end, bottom, top, material, *, owner=detail, offset=0, depth=3):
                        if end <= start or top <= bottom:
                            return
                        a, b = at + offset - depth, at + offset + depth
                        bounds = (a, start, b, end) if vertical else (start, a, end, b)
                        return box(*bounds, h + bottom, h + top, material, owner=owner)

                    def wall(start, end, bottom, top):
                        if department:
                            solid = segment(start, end, bottom, top, paint.replace("paint_", "wall_r3_"))
                            if solid:
                                # Плинтус и крашеный пояс идут одной облицовкой по отметке чистого пола.
                                for side in solid.sides[2:]:
                                    side.vaxis = UVAxis(0, 0, -1, 2 * (floor + h) + 255, .5)
                            return
                        segment(start, end, bottom, min(top, 4), "frame")
                        segment(start, end, max(bottom, 4), min(top, 47), paint)
                        segment(start, end, max(bottom, 47), top, "plaster")

                    cursor = lo
                    clear_top = ceiling - h
                    for location, width, bottom, height, id in sorted(gates):
                        left, right = location - width / 2, location + width / 2
                        assert cursor <= left < right <= hi, (lot.id, id, left, cursor, hi)
                        wall(cursor, left, 0, clear_top)
                        wall(left, right, 0, bottom)
                        wall(left, right, bottom + height, clear_top)
                        if id:
                            motion = angle + (90 if vertical else 0)
                            name = f"kotun_{phase}door_{lot.id}_f{level + 1:02d}_{id}"
                            # Створка движется вдоль поверхности перегородки.
                            leaf = vmf.create_ent("func_door", targetname=name, speed=94, wait=5, lip=-3,
                                                  movedir=f"0 {motion:g} 0", spawnflags=1024)
                            segment(left - 2, left, 0, height, "frame", offset=-4, depth=1)
                            segment(right, right + 2, 0, height, "frame", offset=-4, depth=1)
                            segment(left - 2, right + 2, height, height + 2, "frame", offset=-4, depth=1)
                            segment(left + 1, right - 1, 1, height - 1, "door", owner=leaf, offset=-6, depth=2)
                            segment(right - 12, right - 5, 37, 40, "metal", owner=leaf, offset=-9, depth=1)
                        cursor = right
                    wall(cursor, hi, 0, clear_top)

                def furnish(model, u, v, yaw, id):
                    mounted_prop(vmf, model, point(u, v, h), angle + yaw, lot.id, level, id)

                def sample(id, u, v):
                    p = point(u, v, h + 48)
                    mark(vmf, f"{phase}path_{lot.id}_f{level + 1:02d}_{id}", (p.x, p.y), p.z)

                design = department or (render_home if lot.id == "04a" else render_office)
                design(box, partition, lambda u, v, z, key, width, height=16: plaque(u, v, h + z, key, width, height),
                       furnish, lamp, sample, w, d, h, level)
                continue
            for index, (u, v) in enumerate(((-w * .46, -d * .27), (w * .46, d * .38)), 1):
                lamp(u, v, f"c{index}", "228 220 202 156")
            furnishings = interior_layout(lot.kind, lot.id)
            for slot, (model, x, y, yaw, *tabletop) in enumerate(furnishings, 1):
                u, v = np.clip(w * x, -w + 34, w - 34), np.clip(d * y, -d + 40, d - 40)
                if stair and stair[0] - 25 < u < stair[2] + 25 and stair[3] - 28 < v < stair[4] + 18:
                    raise ValueError(f"{lot.id} · этаж {level + 1} · {model}: установка в лестничной шахте")
                mounted_prop(vmf, model, point(u, v, h), angle + yaw, lot.id, level, f"p{slot:02d}",
                             tabletop=tabletop[0] if tabletop else None)
        if not art:
            box(-door - 8, -d - 31, door + 8, -d + 2, door_top + 9, door_top + 15, band)
        if lot.id in ("10", "16"):
            for side in (-1, 1):
                # Ограждения отнесены к краям, с широким незагороженным входом.
                u0, u1 = sorted((side * (w - 40), side * (w - 203)))
                v = -d - (27 if lot.id == "16" else 23)
                edge = [point(u, v, 0) for u in (u0, u1)]
                z = min(ground(p.x, p.y) for p in edge) - floor
                trim = "frame" if lot.id == "16" else "blue"
                for u in np.linspace(u0, u1, 8):
                    box(u - 1.65, v - 1.65, u + 1.65, v + 1.65, z - 7, z + 42, trim)
                for h in (12, 36):
                    box(u0, v - 1.5, u1, v + 1.5, z + h, z + h + 3, trim)
        if lot.id in SIGNS:
            width, sign_height = SIGN_SIZE.get(lot.id, (246, 26))
            sign_half, sign_low, sign_high = min(w - 18, width / 2), door_top + 19, door_top + 19 + sign_height
            if sign_high + 4 > story:
                # У одноэтажных зданий табличка под карнизом, у остальных — между рядами окон.
                sign_high = min(top - 3, sign_high) if lot.floors == 1 else sign_high
                sign_low = sign_high - 25
            sign_center = -214 if lot.id == "09" else 0
            sign = box(sign_center - sign_half, -d - 4, sign_center + sign_half, -d - 2,
                       sign_low, sign_high, "metal").sides[2]
            sx, sy = 2 * sign_half / 512, (sign_high - sign_low) / 128
            sign.mat = PREFIX + "sign_" + lot.id
            sign.uaxis = UVAxis(*tangent, 0, -(center @ tangent + sign_center - sign_half) / sx, sx)
            sign.vaxis = UVAxis(0, 0, -1, (floor + sign_high) / sy, sy)
        # Перегородки выделяют служебные карманы, оставляя центральный проход сквозным.
        if not art and not designed and lot.kind not in ("pr", "wood") and w > 166:
            cut = min(w * .52, w - 95)
            if stair is None or d * .26 < stair[3] - 20:
                box(-w + 9, d * .26, -cut, d * .26 + 8, 0, min(story - 10, 112), "plaster")
            box(cut, d * .26, w - 9, d * .26 + 8, 0, min(story - 10, 112), "plaster")
        if lot.service:
            terminal = point(min(w * .46, 155), d * .13 if lot.id not in ("22", "23") else -d * .55, 1)
            angle = np.degrees(np.arctan2(-normal[1], -normal[0]))
            mark(vmf, "service_" + lot.service, (terminal.x, terminal.y), terminal.z, angle)
        if lot.id in ("22", "23"):
            marker = "m09" if lot.id == "22" else "m10"
            mark(vmf, "node_" + marker, (front[0], front[1]), floor + 24)
        if lot.id in REGISTRIES:
            terminal = point(-min(w * .54, 220),
                             -d * .47 if lot.id in ("05", "10", "16", "17") else d * .24, 1)
            angle = np.degrees(np.arctan2(-normal[1], -normal[0]))
            mark(vmf, "registry_" + REGISTRIES[lot.id], (terminal.x, terminal.y), terminal.z, angle)
        if lot.id == "19":
            terminal = point(0, d * .58, 1)
            mark(vmf, "service_work", (terminal.x, terminal.y), terminal.z, -90)
        if lot.id == "04e":
            terminal = point(-w * .46, 0, 1)
            mark(vmf, "service_dorm", (terminal.x, terminal.y), terminal.z)
        if lot.id == "20":
            boiler = point(0, d * .36, 24)
            mark(vmf, "winter_boiler", (boiler.x, boiler.y), boiler.z)
            # Высокая труба остаётся ориентиром с центра и восточной дороги.
            box(w - 72, d - 72, w - 13, d - 13, top - 10, top + 444, "brick")
            for h in (top + 315, top + 395):
                box(w - 73, d - 73, w - 12, d - 12, h, h + 14, "plaster")
        if lot.id in ("04e", "17"):
            radiator = point(-w + 30, d * .45, 10)
            mark(vmf, "winter_radiator_" + lot.id, (radiator.x, radiator.y), radiator.z)


def render_landmarks(vmf, world, ground, routes, draft_size):
    detail = vmf.create_ent("func_detail")

    def footpath(a, b, width, material):
        axis = b - a
        side = axis[::-1] * np.array([-1, 1]) / np.linalg.norm(axis) * width
        nodes = np.linspace(a, b, int(np.ceil(np.linalg.norm(axis) / 75)) + 1)
        sections = []
        for start, end in zip(nodes[:-1], nodes[1:]):
            footprint = np.array([start + side, end + side, end - side, start - side])
            heights = ground(*footprint.T) + 2
            edge = [Vec(*xy, z) for xy, z in zip(footprint, heights)]
            for triangle in (edge[:3], (edge[0], edge[2], edge[3])):
                detail.solids.append(prism(vmf, triangle, heights.max() - heights.min() + 16,
                                           material, skirt="concrete"))
            sections.append((start + end) / 2)
        return sections

    # Расчищенные подходы от обоих порогов 4А к дворовой улице.
    for start, finish in HOME_PATHS:
        footpath(np.array(world(*start)), np.array(world(*finish)), 28, "concrete")

    path_x, path_y = world(238, 625)
    connectors = []
    for lot in LOTS:
        if lot.id not in SLOBODA_HOMES:
            continue
        center, tangent, _, d = building_frame(lot, draft_size, world)
        normal = np.array([-tangent[1], tangent[0]])
        start = center - normal * (d + 88)
        end = np.array([start[0], path_y])
        connectors.append(end)
        for index, position in enumerate(footpath(start, end + (0, 23), 25, "snow_compacted"), 1):
            mark(vmf, f"r5walk_{lot.id}_{index}", position, ground(*position) + 4)
        # Скамья и урна стоят сбоку от спуска, оставляя проход от двери широким.
        for model, x, yaw in ((OUTSIDE_BENCH, -113, 42), (DRUM, -158, 16)):
            q = start + (x, -71)
            prop(vmf, model, Vec(*q, ground(*q)), yaw, collision=True)
    finish = connectors[-1] + (58, 0)
    for index, position in enumerate(footpath(np.array([path_x, path_y]), finish, 24, "snow_compacted"), 1):
        mark(vmf, f"r5walk_court_{index}", position, ground(*position) + 4)
    # Северная ограда двора 4А с проходом между секциями.
    for u in (521, 525, 529, 533, 545, 549, 553, 557):
        x, y = world(u, 162)
        z = ground(x, y)
        detail.solids.append(rect(vmf, x - 2, y - 2, x + 2, y + 2, z - 7, z + 42, "blue"))
    for a, b in ((521, 533), (545, 557)):
        x, y = world(a, 162)
        end, _ = world(b, 162)
        z = ground(x, y)
        for h in (12, 35):
            detail.solids.append(rect(vmf, x - 2, y - 2, end + 2, y + 2, z + h, z + h + 4, "blue"))
    for u, v, model in ((532, 174, TREES[0]), (554, 227, TREES[2]), (557, 244, OUTSIDE_BENCH)):
        x, y = world(u, v)
        prop(vmf, model, Vec(x, y, ground(x, y)), 90, collision=True)
    for landmark, _, point in LANDMARKS:
        x, y = world(*point)
        z = ground(x, y)
        mark(vmf, "node_" + landmark, (x, y), z + 24)
        if landmark == "m01":
            for offset in range(0, 241, 16):
                detail.solids.append(rect(vmf, x + offset - 2, y - 2, x + offset + 2, y + 2, z - 10, z + 49, "blue"))
            for h in (13, 43):
                detail.solids.append(rect(vmf, x - 5, y - 2, x + 245, y + 2, z + h, z + h + 4, "blue"))
            # Дворовая ракета опирается на расчищенную площадку.
            rx, ry = x - 22, y - 105
            rz = ground(rx, ry)
            detail.solids.append(rect(vmf, rx - 58, ry - 39, rx + 59, ry + 43, rz - 13, rz + 2, "snow_compacted"))
            ring = [Vec(rx + 15 * cos(i * 6.283 / 8), ry + 15 * sin(i * 6.283 / 8), rz + 57)
                    for i in range(8)]
            detail.solids.append(prism(vmf, ring, 43, "blue", visible=True))
            crown = Vec(rx, ry, rz + 78)
            detail.solids.append(convex(vmf, [(ring, NO_DRAW),
                *(([a, b, crown], PREFIX + "maroon") for a, b in zip(ring, ring[1:] + ring[:1]))]))
            for dx, dy in ((11, 0), (-11, 0), (0, 11), (0, -11)):
                detail.solids.append(rect(vmf, rx + dx - 4, ry + dy - 4, rx + dx + 4, ry + dy + 4,
                                          rz + 1, rz + 17, "metal"))
            mark(vmf, "r4playground", (rx, ry), rz + 3)
        elif landmark == "m02":
            prop(vmf, OUTSIDE_BENCH, Vec(x, y, z + 1), 0, collision=True)
            prop(vmf, DRUM, Vec(x - 70, y + 12, ground(x - 70, y + 12)), 15,
                 scale=.72, tint="152 172 179")
        elif landmark == "m04":
            detail.solids.append(rect(vmf, x - 105, y - 69, x + 103, y + 82, z - 16, z + 3, "concrete"))
            detail.solids.append(rect(vmf, x - 28, y - 28, x + 28, y + 28, z + 3, z + 12, "granite"))
            crown = [Vec(x + a, y + b, z + h) for a, b, h in
                     ((-16, -14, 86), (16, -14, 95), (16, 14, 95), (-16, 14, 86))]
            detail.solids.append(prism(vmf, crown, 83, "granite", visible=True))
            plaque = prism(vmf, [Vec(x + a, y + b, z + 55) for a, b in
                                ((-15, -16), (15, -16), (15, -14), (-15, -14))], 12, "metal", visible=True)
            plaque.sides[2].mat = PREFIX + "sign_m04"
            plaque.sides[2].uaxis = UVAxis(1, 0, 0, -(x - 15) * 512 / 30, 30 / 512)
            plaque.sides[2].vaxis = UVAxis(0, 0, -1, (z + 55) * 128 / 12, 12 / 128)
            detail.solids.append(plaque)
            for dx, dy, yaw in ((-73, 21, 86), (75, -16, -9)):
                prop(vmf, OUTSIDE_BENCH, Vec(x + dx, y + dy, z + 3), yaw, collision=True)
        elif landmark == "m05":
            for offset in (-24, 24):
                detail.solids.append(rect(vmf, x + offset - 6, y - 6, x + offset + 6, y + 6, z - 10, z + 41, "metal"))
            detail.solids.append(rect(vmf, x - 46, y - 9, x + 46, y + 9, z + 32, z + 47, "metal"))
        elif landmark == "m07":
            mark(vmf, "winter_m07", (x, y), z)
            detail.solids.append(rect(vmf, x + 53, y - 24, x + 90, y + 12, z - 7, z + 17, "wall"))
    for i, point in enumerate(((192, 304), (250, 480), (470, 506), (688, 491), (261, 783), (1541, 727)), 1):
        x, y = world(*point)
        p = np.array([x, y])
        lanes = []
        for road, nodes, *_ in routes:
            starts, deltas = nodes[:-1], np.diff(nodes, axis=0)
            fraction = np.clip(np.sum((p - starts) * deltas, axis=1) / np.sum(deltas * deltas, axis=1), 0, 1)
            onto = starts + deltas * fraction[:, None]
            distances = np.linalg.norm(onto - p, axis=1)
            nearest = distances.argmin()
            lanes.append((distances[nearest] - road.width / 2, onto[nearest]))
        clearance, closest = min(lanes, key=lambda lane: lane[0])
        assert clearance > 18, (i, clearance)
        face = closest - p
        yaw = float(np.degrees(np.arctan2(face[1], face[0])))
        offsets = np.array((-15, 15))
        z = float(ground(x + offsets[:, None], y + offsets[None, :]).max()) + 1
        detail.solids.append(rect(vmf, x - 15, y - 15, x + 15, y + 15, z - 22, z, "concrete"))
        mark(vmf, f"winter_lamp_{i}", p, z, yaw)
        zone = f"streetlamp_{i}"
        mark(vmf, f"floor_{zone}_f01", p, z)
        mounted_prop(vmf, LAMPPOST, Vec(x, y, z), yaw, zone, 0, "base")

    # Отдельные дворы вместо равномерной россыпи предметов по улицам.
    for location, model, yaw in (
        ((109, 639), TRUCK, -10), ((136, 657), CRATE, -13), ((141, 658), CRATE, 22),
        ((610, 375), OUTSIDE_BENCH, 90), ((614, 380), DRUM, 15),
        ((555, 613), OUTSIDE_BENCH, -42), ((550, 618), DRUM, -14),
        ((1413, 1185), TRUCK, 0),
        ((1516, 1171), DRUM, 10), ((1508, 1184), CRATE, -5),
        ((1472, 173), CRATE, 20), ((1480, 174), CRATE, -12),
    ):
        x, y = world(*location)
        prop(vmf, model, Vec(x, y, ground(x, y)), yaw, collision=True)

    for index, (location, model, yaw) in enumerate((((1450, 1177), CONTAINER_DARK, -13),
                                                    ((1501, 1175), CONTAINER, 9)), 1):
        x, y = world(*location)
        angle = radians(yaw)
        forward = np.array([cos(angle), sin(angle)])
        side = np.array([-sin(angle), cos(angle)])
        center = np.array([x, y])
        samples = np.array([center + u * forward + v * side
                            for u in np.linspace(-220, 220, 9) for v in np.linspace(-130, 130, 7)])
        heights = ground(*samples.T)
        top = heights.max() + 4
        corners = [Vec(*(center + u * forward + v * side), top)
                   for u, v in ((-220, -130), (220, -130), (220, 130), (-220, 130))]
        detail.solids.append(prism(vmf, corners, top - heights.min() + 12, "concrete", skirt="concrete"))
        mounted_prop(vmf, model, Vec(x, y, top), yaw, "rad_yard", 0, f"pad{index}")


def render_search_sites(vmf, world, ground, water_z):
    detail = vmf.create_ent("func_detail")
    for id, location, yaw in SEARCH_SITES:
        x, y = world(*location)
        offsets = np.array((-36, 0, 36))
        heights = ground(x + offsets[:, None], y + offsets[None, :])
        assert heights.min() > water_z + 48 and np.ptp(heights) < 14, (id, heights)
        top = heights.max() + 2
        material = "wood" if id in ("forest", "river", "ridge") else "concrete"
        detail.solids.append(rect(vmf, x - 36, y - 36, x + 36, y + 36, heights.min() - 12, top, material))
        mark(vmf, "search_" + id, (x, y), top, yaw)
        if id == "ridge":
            for dx, dy, height in ((-59, 20, 32), (57, -22, 23)):
                a, b = x + dx, y + dy
                z = ground(a, b)
                ring = [Vec(a + u, b + v, z + peak) for u, v, peak in
                        ((-15, -12, height - 11), (16, -14, height + 1), (12, 12, height - 3), (-19, 9, height - 11))]
                for facet in (ring[:3], (ring[0], ring[2], ring[3])):
                    detail.solids.append(prism(vmf, facet, height + 7, "granite", visible=True))


def render_forest(vmf, world, ground, routes, draft_size, water_z):
    rng = Random(7833)
    reserves = [atlas_bounds(lot, draft_size) for lot in LOTS]
    lanes = [(path, road.width) for road, path, *_ in routes]
    trail = np.array([world(*point) for point in HILL_TRAIL])
    searches = np.array([world(*point) for _, point, _ in SEARCH_SITES])
    accepted = []

    def plant(u, v, size):
        if any(a - 12 < u < c + 12 and b - 12 < v < d + 12 for a, b, c, d in reserves):
            return
        xy = np.array(world(u, v))
        height = ground(*xy)
        if height < water_z + 66 or segment_distances(*xy, trail) < 121:
            return
        if np.any(np.linalg.norm(searches - xy, axis=1) < 140):
            return
        if any(segment_distances(*xy, path) < width / 2 + 105 for path, width in lanes):
            return
        if any(np.linalg.norm(xy - p) < 162 for p in accepted):
            return
        accepted.append(xy)
        tree = rng.choice(TREES)
        prop(vmf, tree, Vec(*xy, height - 4), rng.uniform(0, 360),
             scale=size / 380, collision=True, tint="194 205 208")

    for cu, cv, count in ((994, 378, 6), (1099, 404, 5), (1189, 278, 7), (1117, 170, 6),
                          (1385, 897, 7), (1284, 908, 5), (1539, 134, 6), (1325, 113, 6),
                          (1840, 365, 6), (34, 960, 7), (1310, 1299, 6), (475, 45, 5)):
        for i in range(count):
            angle = i * 6.283 / count + rng.uniform(-.22, .22)
            radius = rng.uniform(18, 30)
            plant(cu + cos(angle) * radius, cv + sin(angle) * radius, rng.uniform(245, 460))
    for u0, v0, u1, v1, count in ((1200, 14, 1861, 299, 56), (1255, 245, 1580, 520, 29),
                                   (600, 1019, 1870, 1320, 60), (25, 790, 191, 922, 14)):
        for _ in range(count):
            plant(rng.uniform(u0, u1), rng.uniform(v0, v1), rng.uniform(270, 460))


def horizon_relief(vmf, ground, x_limit, y_limit, rivers, water_z):
    """Продолжение кромок карты в масштабе sky_camera."""
    edge = np.array([x_limit, y_limit]) / SKY_SCALE
    offsets = [(np.array(a) / SKY_SCALE, np.array(b), width) for a, b, width in rivers]

    def heights(xy):
        x, y = np.asarray(xy).T
        local = np.array([x, y])
        reach = np.max(np.abs(local / edge[:, None]), axis=0)
        boundary = local * SKY_SCALE
        boundary[0] = np.clip(boundary[0], -x_limit, x_limit)
        boundary[1] = np.clip(boundary[1], -y_limit, y_limit)
        real = ground(*boundary) / SKY_SCALE
        mix = np.clip((reach - 1) / .59, 0, 1)
        mix = mix * mix * (3 - 2 * mix)
        rolling = -5 + 13 * np.sin(x / 175 + y / 313) + 10 * np.cos(x / 227 - y / 190)
        rolling += 34 * np.exp(-((x - 1540) / 370) ** 2 - ((y - 520) / 750) ** 2)
        result = real * (1 - mix) + rolling * mix
        for start, finish, width in offsets:
            delta = finish - start
            q = np.clip((np.asarray(xy) - start) @ delta / (delta @ delta), 0, 1)
            distance = np.linalg.norm(np.asarray(xy) - start - q[:, None] * delta, axis=1)
            bank = np.clip((distance - width * .32) / (width * .67), 0, 1)
            riverbed = water_z / SKY_SCALE - 5.2
            valley = riverbed + (result - riverbed) * bank
            result = np.minimum(result, valley * mix + result * (1 - mix))
        return result - .22 - 1.38 * mix

    def boundaries(half_extent):
        near = half_extent * .977
        inside = np.linspace(-near, near, 7)
        outside = np.linspace(half_extent * 1.22, 1683, 5)
        return np.r_[-outside[::-1], inside, outside]

    xs, ys = (boundaries(size) for size in edge)
    for y0, y1 in zip(ys, ys[1:]):
        for x0, x1 in zip(xs, xs[1:]):
            if max(abs(x0), abs(x1)) < edge[0] and max(abs(y0), abs(y1)) < edge[1]:
                continue
            x, y = np.linspace(x0, x1, 9), np.linspace(y0, y1, 9)
            grid = np.column_stack([axis.ravel() for axis in np.meshgrid(x, y)])
            height = heights(grid).reshape(9, 9)
            displacement(vmf, x + SKY_ORIGIN.x, y, -80, height, "horizon", 3)
    detail = vmf.create_ent("func_detail")
    for start, finish, width in offsets:
        tangent = (finish - start) / np.linalg.norm(finish - start)
        a = start - tangent * 12 + np.array([SKY_ORIGIN.x, 0])
        b = finish + np.array([SKY_ORIGIN.x, 0])
        detail.solids.append(beam(vmf, a, b, water_z / SKY_SCALE - .82, width, .8, "horizon_water"))
    return heights


def render_skybox(vmf, ground, x_limit, y_limit, rivers, water_z, world):
    """Отдельная камера с лесом, кварталами и промышленной окраиной."""
    west, east, south, north = 12780, 16220, -1720, 1720
    for low, high in (
        ((west - 32, south - 32, 238), (east + 32, north + 32, 270)),
        ((west - 32, south - 32, -130), (east + 32, north + 32, -98)),
        ((west - 32, south - 32, -98), (west, north + 32, 238)),
        ((east, south - 32, -98), (east + 32, north + 32, 238)),
        ((west, south - 32, -98), (east, south, 238)),
        ((west, north, -98), (east, north + 32, 238)),
    ):
        vmf.add_brush(vmf.make_prism(Vec(*low), Vec(*high), SKY).solid)
    vmf.create_ent("sky_camera", origin=SKY_ORIGIN, scale=SKY_SCALE, fogenable=1, fogblend=0,
                   fogcolor=FOG_COLOR, fogcolor2=FOG_COLOR, fogstart=FOG_START / SKY_SCALE,
                   fogend=FOG_END / SKY_SCALE, fogmaxdensity=FOG_DENSITY)
    backdrop = horizon_relief(vmf, ground, x_limit, y_limit, rivers, water_z)
    rng = Random(7817)
    silhouette = vmf.create_ent("func_detail")

    def local(xy, z):
        return SKY_ORIGIN + Vec(float(xy[0]), float(xy[1]), float(z))

    def skyline(model, x, y, yaw, scale, *, tint="200 212 215"):
        z = backdrop(np.array([[x, y]]))[0]
        if z <= water_z / SKY_SCALE + .2:
            return
        origin = SKY_ORIGIN + Vec(x, y, z - 1.6)
        entity = prop(vmf, model, origin, yaw, scale=scale / SKY_SCALE, tint=tint)
        entity["targetname"] = "kotun_horizon"

    def house(index, x, y, yaw, width, depth, crown, industry=False):
        center = np.array([x, y])
        base = backdrop(center[None, :])[0]
        if base < water_z / SKY_SCALE + .6:
            return
        direction = np.array([cos(radians(yaw)), sin(radians(yaw))])
        across = np.array([-direction[1], direction[0]])
        ring = [center + direction * u + across * v for u, v in
                ((-width, -depth), (width, -depth), (width, depth), (-width, depth))]
        top = base + crown - 3
        sill = min(backdrop(np.array(ring)).min() - 1, base - 1)
        walls = "horizon_industry" if industry else "horizon_housing"
        corners = [local(p, top) for p in ring]
        silhouette.solids.append(prism(vmf, corners, top - sill, walls, visible=True))
        if industry:
            silhouette.solids.append(prism(vmf, [local(p, top + 3) for p in ring], 3, "horizon_roof", visible=True))
        else:
            a, b = (local(center + i * direction * width, top + 3) for i in (-1, 1))
            silhouette.solids.append(convex(vmf, [(corners, NO_DRAW),
                ([corners[0], corners[1], b, a], PREFIX + "horizon_roof"),
                ([corners[3], corners[2], b, a], PREFIX + "horizon_roof"),
                ([corners[0], corners[3], a], PREFIX + walls),
                ([corners[1], corners[2], b], PREFIX + walls)]))
        roof = local(center, top + 3)
        mark(vmf, f"r4sky_roof_{index}", (roof.x, roof.y), roof.z)
        floor = local(center, base)
        mark(vmf, f"r4sky_base_{index}", (floor.x, floor.y), floor.z)

    # Кварталы высотой 7–10 м после перевода из масштаба 1:16.
    clusters = ((-690, 810, 0), (-355, 930, 0), (90, 753, 90), (414, 920, 180), (660, 1140, 90),
                (-1020, -235, 90), (-1135, 95, 0), (-1040, 453, 90), (-1175, 656, 180))
    for index, (cx, cy, angle) in enumerate(clusters):
        for i, (ox, oy) in enumerate(((-94, -83), (39, -31), (-34, 96), (118, 102))):
            house(f"h{index}_{i}", cx + ox, cy + oy, angle + (i % 2) * 90,
                  rng.uniform(27, 38), rng.uniform(12, 17), rng.uniform(17.5, 25))

    # Площадка у промзоны читается как контейнерный двор с техникой и трубами.
    for index, x in enumerate((-795, -490, -115, 224, 505, 777)):
        y = rng.uniform(-1140, -902)
        house(f"p{index}", x, y, index % 2 * 90, 36, 21, rng.uniform(19, 27), industry=True)
        for j in range(3):
            skyline((CONTAINER, CONTAINER_DARK)[j % 2], x + j * 28 - 28, y + 100 + j * 9, 0,
                    rng.uniform(.8, 1.18), tint="151 174 175")
        skyline(TRUCK, x + 24, y + 122, 85, 1.08)
    industry = vmf.create_ent("func_detail")
    for x, y, height in ((-411, -1060, 43), (360, -1120, 48), (545, -1150, 37)):
        z = backdrop(np.array([[x, y]]))[0]
        cx = SKY_ORIGIN.x + x
        industry.solids.append(rect(vmf, cx - 3, y - 3, cx + 3, y + 3, z - 3, z + height, "horizon_industry"))
        industry.solids.append(rect(vmf, cx - 3.8, y - 3.8, cx + 3.8, y + 3.8,
                                    z + height - 6, z + height, "horizon"))
    for chain in WALLS:
        for end, neighbor in ((chain[0], chain[1]), (chain[-1], chain[-2])):
            if end[0] != 0 and end[1] != 0:
                continue
            start = np.array(world(*end)) / SKY_SCALE
            toward = start - np.array(world(*neighbor)) / SKY_SCALE
            toward /= np.linalg.norm(toward)
            nodes = np.array([start + toward * n for n in (0, 34, 68, 105, 148)])
            for a, b in zip(nodes, nodes[1:]):
                z = min(backdrop(np.array([a, b])))
                industry.solids.append(beam(vmf, a + np.array([SKY_ORIGIN.x, 0]),
                                            b + np.array([SKY_ORIGIN.x, 0]), z - 1, 1.8, 9.2, "horizon_housing"))

    groves = ((1070, -480, 28), (1110, 90, 28), (1100, 700, 32), (1440, -520, 20),
              (1490, 510, 21), (-1000, 825, 19), (-1250, -610, 21), (325, -801, 23))
    for cx, cy, count in groves:
        for i in range(count):
            x = cx + rng.uniform(-129, 129)
            y = cy + rng.uniform(-203, 203)
            skyline(TREES[i % len(TREES)], x, y, rng.uniform(0, 360),
                    rng.uniform(.92, 1.56), tint="170 190 185")
