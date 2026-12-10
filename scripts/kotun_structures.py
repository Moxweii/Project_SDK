"""Геометрия инфраструктуры, первых зданий и отдельного горизонта."""
from math import cos, radians, sin
from random import Random

import numpy as np
from srctools import Vec
from srctools.vmf import Side, Solid, UVAxis

from kotun_layout import LANDMARKS, LOTS, WALLS, atlas_bounds

PREFIX = "wagtail_kotun/"
SKY = "tools/toolsskybox"
NO_DRAW = "tools/toolsnodraw"
SKY_ORIGIN = Vec(14500, 0, 0)
SKY_SCALE = 16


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
        scale = .16 if mat == PREFIX + "brick" else 1
        sides.append(Side(vmf, [a, b, c], mat=mat, lightmap=32,
                          uaxis=UVAxis(*u, scale=scale), vaxis=UVAxis(*v, scale=scale)))
    return Solid(vmf, sides=sides)


def prism(vmf, top, depth, material, visible=False):
    bottom = [point - Vec(0, 0, depth) for point in top]
    side_mat = PREFIX + material if visible else NO_DRAW
    faces = [(top, PREFIX + material), (bottom, side_mat)]
    for i, current in enumerate(top):
        j = (i + 1) % len(top)
        faces.append(([current, bottom[i], bottom[j], top[j]], side_mat))
    return convex(vmf, faces)


def mark(vmf, name, xy, z, angle=0):
    return vmf.create_ent("info_target", targetname="kotun_" + name,
                          origin=Vec(*xy, z), angles=f"0 {angle:g} 0")


def rect(vmf, x0, y0, x1, y1, low, high, material):
    return vmf.make_prism(Vec(x0, y0, low), Vec(x1, y1, high), PREFIX + material).solid


def road_surfaces(routes, ground):
    surfaces = []
    junctions = {}
    for road, xy, offsets, transverse, height, span in routes:
        left = xy + transverse * road.width / 2
        right = xy - transverse * road.width / 2
        # Учитываем реальную сетку рельефа и поперечник, чтобы не было снежных ступеней на настиле.
        rise = np.maximum(ground(left[:, 0], left[:, 1]), ground(right[:, 0], right[:, 1])) + 2
        middle = (left + right) / 2
        rise = np.maximum(rise, ground(middle[:, 0], middle[:, 1]) + 2)
        deck = np.maximum(height, rise)
        surfaces.append((left, right, deck))
        for i, point in enumerate(xy):
            junctions.setdefault(tuple(np.round(point, 2)), []).append((deck, i))
    for _ in range(3):
        for connections in junctions.values():
            if len(connections) > 1:
                level = max(deck[i] for deck, i in connections)
                for deck, i in connections:
                    deck[i] = level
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
    return surfaces


def render_roads(vmf, routes, ground):
    for (road, xy, offsets, _, _, span), (left, right, deck) in zip(routes, road_surfaces(routes, ground)):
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
            pavement = "concrete" if is_bridge else "asphalt" if road.urban else "gravel"
            depth = 22 if is_bridge else 32
            normal = (b - a).cross(c - a).norm()
            if abs(normal.dot(d - a)) < .01:
                detail.solids.append(prism(vmf, [a, b, c, d], depth, pavement))
            else:
                detail.solids.extend([prism(vmf, [a, b, c], depth, pavement),
                                      prism(vmf, [a, c, d], depth, pavement)])
        yield road, offsets, deck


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
                low = round(min(ground(*a), ground(*b)) / 4) * 4 - 14
                detail.solids.append(beam(vmf, a, b, low, 14, 142, "wall"))
        point = np.array(world(*chain[-1]))
        low = ground(*point) - 12
        detail.solids.append(rect(vmf, point[0] - 12, point[1] - 12, point[0] + 12, point[1] + 12,
                                  low, low + 151, "concrete"))
    for name, point in (("gate_e", (704, 517)), ("gate_s", (241, 764))):
        xy = world(*point)
        mark(vmf, name, xy, ground(*xy) + 26)


def building_frame(lot, draft_size, world):
    x0, y0, x1, y1 = atlas_bounds(lot, draft_size)
    x, y = world((x0 + x1) / 2, (y0 + y1) / 2)
    a, b = world(x0, y0)
    ex, ey = x - a - 7, b - y - 7
    if lot.angle:
        return np.array([x, y]), np.array([cos(radians(lot.angle)), -sin(radians(lot.angle))]), ex * 1.1, ey * .42
    if lot.facade in ("W", "E"):
        return np.array([x, y]), np.array([0, 1 if lot.facade == "E" else -1]), ey, ex
    return np.array([x, y]), np.array([1 if lot.facade == "S" else -1, 0]), ex, ey


FACADES = {
    # Стены, окантовка, крыша, высота этажа в HU, число оконных осей.
    "civic": ("plaster", "concrete", "metal", 134, 11),
    "kvd": ("brick", "plaster", "metal", 132, 11),
    "gsr": ("brick", "plaster", "maroon", 130, 5),
    "clinic": ("plaster", "blue", "metal", 130, 7),
    "pr": ("plaster", "blue", "maroon", 115, 6),
    "brick": ("brick", "concrete", "maroon", 118, 7),
    "station": ("plaster", "blue", "metal", 155, 6),
    "utility": ("plaster", "concrete", "metal", 126, 6),
    "workshop": ("brick", "concrete", "metal", 224, 6),
    "wood": ("wood", "metal", "maroon", 145, 4),
}
SIGNS = {
    "01": "РАСПРЕДЕЛИТЕЛЬ ОРС", "05": "БИРЖА ТРУДА", "09": "КПГБ",
    "10": "ИСПОЛКОМ ГИК", "11": "СОВХОЗМАГ", "13": "АВТОВОКЗАЛ",
    "16": "КОМИССАРИАТ КВД", "17": "ПОЛИКЛИНИКА НКЗ",
    "18": "ГРАЖДАНСКИЙ СОЮЗ РАБОЧИХ", "19": "РЕМОНТНЫЙ ЦЕХ ГПХ",
    "20": "КОТЕЛЬНАЯ ГПХ",
}
REGISTRIES = {"01": "ors", "05": "nkt", "10": "gik", "16": "kvd", "17": "nkz", "18": "gsr", "19": "gph",
              "st02": "pack", "vdk01": "vdk"}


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
        floor = max(ground(*front), height) + 10
        base = min(floor - 18, ground(*(center + normal * d)), ground(*(center - normal * d)),
                   ground(*(center + tangent * w)), ground(*(center - tangent * w))) - 12
        mark(vmf, "lot_" + lot.id, front, floor + 12)
        wall, band, roof, story, bays = FACADES[lot.kind]
        top = lot.floors * story
        door = 66 if lot.kind == "workshop" else 45
        door_top = 124 if lot.kind == "workshop" else 100

        def point(u, v, h):
            return Vec(*(center + tangent * u + normal * v), floor + h)

        def box(x0, y0, x1, y1, low, high, material):
            points = [point(u, v, high) for u, v in ((x0, y0), (x1, y0), (x1, y1), (x0, y1))]
            solid = prism(vmf, points, high - low, material, visible=True)
            detail.solids.append(solid)
            return solid

        box(-w, -d, w, d, base - floor, 0, "concrete")
        box(-w, d - 9, w, d, 0, top, wall)
        box(-w, -d + 9, -w + 9, d - 9, 0, top, wall)
        box(w - 9, -d + 9, w, d - 9, 0, top, wall)
        box(-w, -d, -door, -d + 9, 0, top, wall)
        box(door, -d, w, -d + 9, 0, top, wall)
        box(-door, -d, door, -d + 9, door_top, top, wall)
        # Низкий пандус выводит на открытый, освещённый первый этаж.
        ramp_ground = min(ground(*(center - normal * (d + 80))), floor - 1)
        ramp = [point(-door, -d - 80, ramp_ground - floor), point(door, -d - 80, ramp_ground - floor),
                point(door, -d, 0), point(-door, -d, 0)]
        detail.solids.extend([prism(vmf, ramp[:3], 32, "concrete"), prism(vmf, [ramp[0], ramp[2], ramp[3]], 32, "concrete")])
        box(-w - 5, -d - 5, w + 5, d + 5, top - 8, top, roof)
        if roof == "maroon" or lot.kind in ("kvd", "wood"):
            hip = [point(-w - 7, -d - 6, top), point(w + 7, -d - 6, top),
                   point(w + 7, d + 6, top), point(-w - 7, d + 6, top)]
            ridge_a, ridge_b = point(-w - 7, 0, top + d * .12), point(w + 7, 0, top + d * .12)
            faces = [(hip, NO_DRAW), ([hip[0], hip[1], ridge_b, ridge_a], PREFIX + roof),
                     ([hip[3], hip[2], ridge_b, ridge_a], PREFIX + roof),
                     ([hip[0], hip[3], ridge_a], PREFIX + wall),
                     ([hip[1], hip[2], ridge_b], PREFIX + wall)]
            detail.solids.append(convex(vmf, faces))
        for level in range(lot.floors):
            h = level * story
            box(-w - 2, -d - 2, w + 2, -d + 1, h + story - 13, h + story - 7, band)
            if level:
                box(-w + 8, -d + 8, w - 8, d - 8, h - 9, h, "concrete")
            span = min((w - 25) / bays, 36)
            for u in np.linspace(-w + span * 1.5, w - span * 1.5, bays):
                if not level and abs(u) < door + span + 9:
                    continue
                box(u - span, -d - 3, u + span, -d - 1, h + 40, h + story - 24, band)
                box(u - span + 4, -d - 4, u + span - 4, -d - 3, h + 44, h + story - 28, "window")
                box(u - 1.5, -d - 5, u + 1.5, -d - 4, h + 44, h + story - 28, band)
        box(-door - 8, -d - 31, door + 8, -d + 2, door_top + 9, door_top + 15, band)
        if lot.id in SIGNS:
            sign_half, sign_low, sign_high = min(w - 18, 123), door_top + 19, door_top + 45
            if sign_high + 4 > story:
                # У одноэтажных зданий табличка под карнизом, у остальных — между рядами окон.
                sign_high = min(top - 3, sign_high) if lot.floors == 1 else sign_high
                sign_low = sign_high - 25
            sign = box(-sign_half, -d - 4, sign_half, -d - 2, sign_low, sign_high, "metal").sides[2]
            sx, sy = 2 * sign_half / 512, (sign_high - sign_low) / 128
            sign.mat = PREFIX + "sign_" + lot.id
            sign.uaxis = UVAxis(*tangent, 0, -(center @ tangent - sign_half) / sx, sx)
            sign.vaxis = UVAxis(0, 0, -1, (floor + sign_high) / sy, sy)
        # Перегородки выделяют служебные карманы, оставляя центральный проход сквозным.
        if lot.kind not in ("pr", "wood"):
            cut = min(w * .52, w - 95)
            box(-w + 9, d * .26, -cut, d * .26 + 8, 0, min(story - 10, 112), "plaster")
            box(cut, d * .26, w - 9, d * .26 + 8, 0, min(story - 10, 112), "plaster")
        for u in (-w * .42, w * .42):
            vmf.create_ent("light", origin=point(u, 0, story - 38),
                           _light="226 218 196 168", _distance=460,
                           _lightHDR="-1 -1 -1 1")
        if lot.service:
            terminal = point(min(w * .46, 155), d * .13, 1)
            angle = np.degrees(np.arctan2(-normal[1], -normal[0]))
            mark(vmf, "service_" + lot.service, (terminal.x, terminal.y), terminal.z, angle)
        if lot.id in REGISTRIES:
            terminal = point(-min(w * .54, 220), d * .24, 1)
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


def render_landmarks(vmf, world, ground):
    detail = vmf.create_ent("func_detail")
    for landmark, _, point in LANDMARKS:
        x, y = world(*point)
        z = ground(x, y)
        mark(vmf, "node_" + landmark, (x, y), z + 24)
        if landmark == "m01":
            for offset in range(0, 241, 16):
                detail.solids.append(rect(vmf, x + offset - 2, y - 2, x + offset + 2, y + 2, z - 10, z + 49, "blue"))
            for h in (13, 43):
                detail.solids.append(rect(vmf, x - 5, y - 2, x + 245, y + 2, z + h, z + h + 4, "blue"))
        elif landmark == "m02":
            for offset in (-29, 29):
                detail.solids.append(rect(vmf, x + offset - 2, y - 11, x + offset + 2, y + 12, z - 7, z + 30, "metal"))
            detail.solids.append(rect(vmf, x - 37, y - 10, x + 37, y + 10, z + 16, z + 21, "wood"))
            detail.solids.append(rect(vmf, x - 37, y + 8, x + 37, y + 12, z + 26, z + 34, "blue"))
        elif landmark == "m04":
            detail.solids.append(rect(vmf, x - 37, y - 37, x + 37, y + 37, z - 10, z + 8, "concrete"))
            detail.solids.append(rect(vmf, x - 16, y - 16, x + 16, y + 16, z + 8, z + 97, "wall"))
        elif landmark == "m05":
            for offset in (-24, 24):
                detail.solids.append(rect(vmf, x + offset - 6, y - 6, x + offset + 6, y + 6, z - 10, z + 41, "metal"))
            detail.solids.append(rect(vmf, x - 46, y - 9, x + 46, y + 9, z + 32, z + 47, "metal"))
        elif landmark == "m07":
            mark(vmf, "winter_m07", (x, y), z)
            detail.solids.append(rect(vmf, x + 53, y - 24, x + 90, y + 12, z - 7, z + 17, "wall"))
    for i, point in enumerate(((192, 304), (250, 480), (470, 506), (688, 491), (274, 781), (1541, 727)), 1):
        x, y = world(*point)
        mark(vmf, f"winter_lamp_{i}", (x, y), ground(x, y))


def cone(vmf, center, radius, height, material, count=6):
    bottom = [center + Vec(cos(radians(i * 360 / count)) * radius,
                           sin(radians(i * 360 / count)) * radius, 0) for i in range(count)]
    apex = center + Vec(0, 0, height)
    faces = [(bottom, PREFIX + material)]
    faces += [([bottom[i - 1], bottom[i], apex], PREFIX + material) for i in range(count)]
    return convex(vmf, faces)


def fir(vmf, detail, x, y, z, size):
    detail.solids.append(rect(vmf, x - size * .022, y - size * .022,
                              x + size * .022, y + size * .022, z - size * .06, z + size * .52, "wood"))
    detail.solids.append(cone(vmf, Vec(x, y, z + size * .32), size * .18, size * .60, "pine"))
    detail.solids.append(cone(vmf, Vec(x, y, z + size * .56), size * .127, size * .45, "pine_snow"))


def render_forest(vmf, world, ground, routes, draft_size, water_z):
    detail = vmf.create_ent("func_detail")
    rng = Random(7833)
    road_points = np.concatenate([route[1] for route in routes])
    reserves = [atlas_bounds(lot, draft_size) for lot in LOTS]
    accepted = []
    for u0, v0, u1, v1, count in ((1200, 14, 1861, 299, 56), (1255, 245, 1580, 520, 29),
                                   (600, 1019, 1870, 1320, 60), (25, 790, 191, 922, 14)):
        for _ in range(count):
            u, v = rng.uniform(u0, u1), rng.uniform(v0, v1)
            if any(a - 12 < u < c + 12 and b - 12 < v < d + 12 for a, b, c, d in reserves):
                continue
            xy = np.array(world(u, v))
            height = ground(*xy)
            if height < water_z + 80 or np.min(np.linalg.norm(road_points - xy, axis=1)) < 265:
                continue
            size = rng.uniform(270, 460)
            if any(np.linalg.norm(xy - p) < 198 for p in accepted):
                continue
            accepted.append(xy)
            fir(vmf, detail, *xy, height - 5, size)


def render_skybox(vmf):
    """Отдельный герметичный объём. Игровая оболочка остаётся самостоятельной."""
    # Размер миниатюры 3360 × 3440 HU, центр восточнее игрового объёма.
    west, east = 12780, 16220
    south, north = -1720, 1720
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
                   fogcolor="140 156 168", fogcolor2="140 156 168", fogstart=120,
                   fogend=1400, fogmaxdensity=.89)
    detail = vmf.create_ent("func_detail")

    def backdrop(x, y, w, d, z, h, material):
        detail.solids.append(rect(vmf, SKY_ORIGIN.x + x - w / 2, y - d / 2,
                                  SKY_ORIGIN.x + x + w / 2, y + d / 2, z, z + h, material))

    backdrop(0, 0, 3436, 3436, -52, 19, "horizon")
    rng = Random(7817)
    for count, axis, offset in ((16, "north", 695), (13, "west", -927), (12, "south", -837)):
        for i in range(count):
            across = (i - count / 2) * 112 + rng.uniform(-20, 20)
            along = offset + rng.uniform(-45, 70)
            x, y = (across, along) if axis != "west" else (along, across)
            width, depth = rng.uniform(28, 65), rng.uniform(22, 39)
            h = rng.uniform(25, 54) if axis == "south" else rng.uniform(18, 30)
            backdrop(x, y, width, depth, -33, h, "horizon_industry" if axis == "south" else "horizon_building")
            backdrop(x, y, width + 5, depth + 5, h - 33, 5, "horizon_roof")
    for x, y, height in ((-390, -977, 103), (380, -995, 88), (330, 874, 63)):
        detail.solids.append(cone(vmf, Vec(SKY_ORIGIN.x + x, y, -33), 13, height, "horizon_industry"))
        backdrop(x, y, 14, 14, -33, int(height * .76), "horizon_industry")
    for a, b in ((782, 1550), (955, 1620)):
        for _ in range(50):
            x, y = rng.uniform(a, b), rng.uniform(-1580, 1580)
            if abs(y + 250) < 120 and rng.random() < .9:
                continue
            size = rng.uniform(30, 66)
            detail.solids.append(cone(vmf, Vec(SKY_ORIGIN.x + x, y, -33), size * .30, size, "horizon_trees"))
    for x, y, width, depth, h in ((1330, 1100, 735, 690, 106), (1430, -708, 545, 710, 81),
                                   (-1290, -990, 755, 854, 58), (140, 1380, 949, 591, 92)):
        center = Vec(SKY_ORIGIN.x + x, y, -33)
        ring = [center + Vec(width * cos(radians(i * 45)) / 2, depth * sin(radians(i * 45)) / 2, 0)
                for i in range(8)]
        peak = center + Vec(width * .13, -depth * .11, h)
        detail.solids.append(convex(vmf, [(ring, PREFIX + "horizon")] +
                                     [([ring[i - 1], ring[i], peak], PREFIX + "horizon") for i in range(8)]))
    # В миниатюре продолжения воды располагаются под кромкой основной карты.
    for a, b, width in (((91, 537), (390, 1680), 47), ((-765, -435), (-1680, -1060), 57),
                        ((762, -157), (1690, -205), 51)):
        detail.solids.append(beam(vmf, np.array([SKY_ORIGIN.x + a[0], a[1]]),
                                  np.array([SKY_ORIGIN.x + b[0], b[1]]), -34, width, 19, "horizon_water"))
