#!/usr/bin/env python3
"""Собирает рельеф, материалы и план Комсомольска-на-Котуне."""
from collections import Counter, deque
import csv
from pathlib import Path
from struct import pack as pack_bytes
from zipfile import ZIP_DEFLATED, ZipFile

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from srctools import Keyvalues, Vec
from srctools.vmf import VMF
from srctools.vtf import ImageFormats, VTF, VTFFlags

from kotun_layout import LANDMARKS, LOTS, ROADS, WALLS, atlas_bounds, stations
from kotun_landscape import HILL_TRAIL, hill_relief, segment_distances
from kotun_structures import (FACADES, FOG_COLOR, FOG_DENSITY, FOG_END, FOG_START, SIGNS, building_frame, displacement, foundation,
                              render_buildings, render_forest, render_landmarks, render_roads, render_search_sites,
                              render_shore_ice, render_skybox, render_wall, road_surfaces)


ROOT = Path(__file__).resolve().parents[1]
NAME = "rp_komsomolsk_kotun"
VMF_PATH = ROOT / "mapsrc" / f"{NAME}.vmf"
MATERIALS = ROOT / "materials" / "wagtail_kotun"
SKY_MATERIALS = ROOT / "materials" / "skybox"
SKY_NAME = "wagtail_kotun"
RIVER_SOUND = "wagtail_kotun/river.wav"
PLAN_PATH = ROOT / "docs" / "media" / "kotun_terrain_plan.png"
CAMERA_PATH = ROOT / "docs" / "kotun-cameras.csv"
ATLAS_PATH = ROOT / "docs" / "kotun-atlas.csv"
DRAFT_WIDTH, DRAFT_HEIGHT = 1888, 1335
X_LIMIT, Y_LIMIT = 12288, 8688
TILES_X, TILES_Y = 24, 16
POWER = 3
CELLS = 2 ** POWER
BASE_Z = -400
WATER_Z = -240
UNITS_PER_METRE = 40
HILL = (1059, 278)
RIDGE = (1010, 827)
JUNCTION = (685, 686)
RIVER = (
    ((1056, 0), (1003, 58), (959, 112), (916, 176), (886, 243), (850, 320),
     (826, 404), (800, 484), (768, 550), (735, 616), JUNCTION),
    (JUNCTION, (646, 746), (592, 811), (531, 868), (468, 903), (385, 934),
     (309, 978), (225, 1023), (142, 1065), (76, 1130), (12, 1179), (0, 1203)),
    (JUNCTION, (750, 660), (840, 648), (925, 644), (1010, 657), (1085, 668),
     (1148, 695), (1210, 734), (1300, 752), (1405, 774), (1493, 793),
     (1595, 826), (1691, 857), (1789, 859), (1888, 862)),
)
SPAWNS = ((181, 237), (167, 243), (153, 249), (139, 255), (125, 261), (111, 267))


def world(u, v):
    return (u / DRAFT_WIDTH * 2 - 1) * X_LIMIT, (1 - v / DRAFT_HEIGHT * 2) * Y_LIMIT


def draft(x, y):
    return (x / X_LIMIT + 1) * DRAFT_WIDTH / 2, (1 - y / Y_LIMIT) * DRAFT_HEIGHT / 2


def smoothstep(low, high, value):
    fraction = np.clip((value - low) / (high - low), 0, 1)
    return fraction * fraction * (3 - 2 * fraction)


def footprint(u, v, center, radii, angle):
    u, v = u - center[0], v - center[1]
    cos, sin = np.cos(np.deg2rad(angle)), np.sin(np.deg2rad(angle))
    distance = np.hypot((u * cos + v * sin) / radii[0], (v * cos - u * sin) / radii[1])
    return 1 - smoothstep(0, 1, distance)


def river_distance(x, y):
    distance_sq = np.full(np.broadcast_shapes(np.shape(x), np.shape(y)), np.inf)
    for branch in RIVER:
        for first, last in zip(branch, branch[1:]):
            ax, ay = world(*first)
            bx, by = world(*last)
            dx, dy = bx - ax, by - ay
            fraction = np.clip(((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy), 0, 1)
            np.minimum(distance_sq, (x - ax - dx * fraction) ** 2 + (y - ay - dy * fraction) ** 2,
                       out=distance_sq)
    return np.sqrt(distance_sq)


def terrain(x, y):
    u, v = draft(x, y)
    # Городская терраса полого спускается с севера. К востоку переходят поля и лес.
    north = np.clip(1 - v / 690, 0, 1)
    city = 1 - smoothstep(535, 870, u + v * 0.19)
    ground = -69 + 110 * north + 45 * city
    ground += (1 - 0.65 * city) * (12 * np.sin(x / 870 + y / 1460) + 10 * np.cos(x / 308 - y / 420))
    ground += 65 * footprint(u, v, (1570, 157), (433, 227), -12)
    ground += 115 * footprint(u, v, (1500, 1201), (471, 207), -9)
    ground += 80 * footprint(u, v, (1065, 1240), (483, 202), -15)
    ground += 891 * footprint(u, v, HILL, (268, 151), -74)
    ground += 76 * footprint(u, v, (1004, 420), (129, 83), -42)
    ground += 209 * footprint(u, v, (1102, 844), (528, 128), 9)
    ground += 163 * footprint(u, v, RIDGE, (288, 81), 10)
    ground += 114 * footprint(u, v, (1364, 882), (159, 72), 5)
    ground += 115 * footprint(u, v, (789, 802), (133, 63), 9)
    ground += hill_relief(u, v, HILL, RIDGE, footprint, smoothstep)

    distance = river_distance(x, y)
    join_x, join_y = world(*JUNCTION)
    fan = 1 - smoothstep(0, 1000, np.hypot(x - join_x, y - join_y))
    # Каждая ветвь плавно выходит к общей отметке уреза. У слияния русло шире.
    water_edge = 350 + 174 * fan + 78 * smoothstep(0, 3600, join_y - y)
    water_edge += 36 * np.sin(x / 1710 + y / 2270) ** 2
    bed = WATER_Z - 112 + 112 * smoothstep(0, water_edge, distance)
    bank = WATER_Z + (ground - WATER_Z) * smoothstep(water_edge, water_edge + 650, distance)
    return np.where(distance <= water_edge, bed, bank), distance


def road_layout():
    result = []
    junctions = {point for point, count in Counter(point for road in ROADS for point in road.points).items() if count > 1}
    for road in ROADS:
        xy, offsets, transverse = stations(road, world, junctions)
        height = terrain(xy[:, 0], xy[:, 1])[0] + 8
        span = None
        if road.bridge:
            wet = np.flatnonzero(height < WATER_Z + 20)
            assert wet.size >= 3, road.bridge
            first = max(1, wet[0] - 1)
            last = min(len(xy) - 2, wet[-1] + 1)
            assert height[first] > WATER_Z and height[last] > WATER_Z, road.bridge
            deck = max(height[first], height[last], WATER_Z + 94)
            before = np.maximum(offsets[first] - offsets, 0)
            after = np.maximum(offsets - offsets[last], 0)
            height = np.maximum(height, deck - (before + after) * .11)
            span = (first, last)
        result.append((road, xy, offsets, transverse, height, span))
    return result


def grade(x, y, z, routes):
    """Плавно стыкуем дороги с террасами, сохраняя подводное русло."""
    for road, xy, _, _, height, span in routes:
        best = np.full(z.shape, np.inf)
        profile = np.zeros_like(z)
        apron = road.width / 2 + 192
        for i, (a, b) in enumerate(zip(xy, xy[1:])):
            if span and span[0] <= i < span[1]:
                continue
            crop = (x > min(a[0], b[0]) - apron) & (x < max(a[0], b[0]) + apron)
            crop = crop & (y > min(a[1], b[1]) - apron) & (y < max(a[1], b[1]) + apron)
            if not np.any(crop):
                continue
            delta = b - a
            ox = np.broadcast_to(x, z.shape)[crop] - a[0]
            oy = np.broadcast_to(y, z.shape)[crop] - a[1]
            t = np.clip((ox * delta[0] + oy * delta[1]) / (delta @ delta), 0, 1)
            distance = np.hypot(ox - t * delta[0], oy - t * delta[1])
            close = distance < best[crop]
            sampled = height[i] + t * (height[i + 1] - height[i])
            profile[crop] = np.where(close, sampled, profile[crop])
            best[crop] = np.minimum(best[crop], distance)
        weight = (1 - smoothstep(road.width / 2, apron, best)) * (z > WATER_Z)
        shoulder_drop = 5 if road.urban else 18
        z = z + weight * (np.maximum(profile - shoulder_drop, WATER_Z + 3) - z)
    return z


def mesh(routes):
    x = np.linspace(-X_LIMIT, X_LIMIT, TILES_X * CELLS + 1)
    y = np.linspace(-Y_LIMIT, Y_LIMIT, TILES_Y * CELLS + 1)
    z, distance = terrain(x[None, :], y[:, None])
    z = grade(x[None, :], y[:, None], z, routes)
    slope_y, slope_x = np.gradient(z, y, x)
    slope = np.hypot(slope_x, slope_y)
    shore = (1 - smoothstep(120, 450, distance)) * smoothstep(WATER_Z - 15, WATER_Z + 45, z)
    rubble = 0.7 * smoothstep(0.10, 0.57, slope)
    rubble += 0.34 * shore
    track = segment_distances(x[None, :], y[:, None], np.array([world(*point) for point in HILL_TRAIL]))
    rubble = np.maximum(rubble, .62 * (1 - smoothstep(19, 85, track)))
    return x, y, np.round(z, 3), np.round(np.clip(rubble, 0, 1) * 255)


def build_vmf(x, y, z, blend, routes):
    vmf = VMF()
    vmf.spawn["skyname"] = SKY_NAME
    vmf.spawn["maxpropscreenwidth"] = -1
    vmf.spawn["detailvbsp"] = "detail.vbsp"
    vmf.spawn["detailmaterial"] = "detail/detailsprites"
    vmf.spawn["comment"] = "Project Wagtail / Kotun / city v0.8 R6"

    # Displacement не герметизирует карту. Геометрия неба закрывает её со всех сторон.
    for low, high in (
        ((-X_LIMIT - 64, -Y_LIMIT - 64, 2304), (X_LIMIT + 64, Y_LIMIT + 64, 2368)),
        ((-X_LIMIT - 64, -Y_LIMIT - 64, -528), (X_LIMIT + 64, Y_LIMIT + 64, -464)),
        ((-X_LIMIT - 64, -Y_LIMIT - 64, -464), (-X_LIMIT, Y_LIMIT + 64, 2304)),
        ((X_LIMIT, -Y_LIMIT - 64, -464), (X_LIMIT + 64, Y_LIMIT + 64, 2304)),
        ((-X_LIMIT, -Y_LIMIT - 64, -464), (X_LIMIT, -Y_LIMIT, 2304)),
        ((-X_LIMIT, Y_LIMIT, -464), (X_LIMIT, Y_LIMIT + 64, 2304)),
    ):
        vmf.add_brush(vmf.make_prism(Vec(*low), Vec(*high), "tools/toolsskybox").solid)

    for row in range(TILES_Y):
        for column in range(TILES_X):
            i, j = row * CELLS, column * CELLS
            sx, sy = slice(j, j + CELLS + 1), slice(i, i + CELLS + 1)
            displacement(vmf, x[sx], y[sy], BASE_Z, z[sy, sx], "terrain", POWER, blend[sy, sx])

    # Объёмы воды заходят под берега, но не занимают грунт за пределами долины.
    stride = CELLS // 2
    for row in range(0, len(y) - 1, stride):
        wet_columns = [
            column for column in range(0, len(x) - 1, stride)
            if np.any(z[row:row + stride + 1, column:column + stride + 1] < WATER_Z)
        ]
        if not wet_columns:
            continue
        cuts = np.flatnonzero(np.diff(wet_columns) > stride) + 1
        for run in np.split(np.array(wet_columns), cuts):
            low = Vec(x[run[0]], y[row], -464)
            high = Vec(x[run[-1] + stride], y[row + stride], WATER_Z)
            water = vmf.make_prism(low, high)
            water.top.mat = "nature/water_canals03"
            water.top.lightmap = 128
            vmf.add_brush(water.solid)

    def ground(px, py):
        return sample_mesh(z, *draft(px, py))

    road_results = list(render_roads(vmf, routes, ground))
    render_shore_ice(vmf, RIVER, world, ground, WATER_Z, routes, X_LIMIT, Y_LIMIT)
    render_wall(vmf, world, ground)
    render_buildings(vmf, world, ground, (DRAFT_WIDTH, DRAFT_HEIGHT))
    render_landmarks(vmf, world, ground, routes, (DRAFT_WIDTH, DRAFT_HEIGHT))
    render_search_sites(vmf, world, ground, WATER_Z)
    render_forest(vmf, world, ground, routes, (DRAFT_WIDTH, DRAFT_HEIGHT), WATER_Z)
    render_cameras(vmf, ground, routes)
    outgoing_rivers = ((world(*RIVER[0][0]), (449, 1688), 49),
                       (world(*RIVER[1][-1]), (-1686, -983), 55),
                       (world(*RIVER[2][-1]), (1686, -262), 52))
    render_skybox(vmf, ground, X_LIMIT, Y_LIMIT, outgoing_rivers, WATER_Z, world)

    for index, point in enumerate(((850, 320), (531, 868), (1405, 774)), 1):
        vmf.create_ent("ambient_generic", targetname=f"kotun_river_sound_{index}",
                       origin=Vec(*world(*point), WATER_Z + 36), message=RIVER_SOUND,
                       health=3, radius=880, spawnflags=0)
    vmf.create_ent("light_environment", origin="256 2048 1400", angles="0 210 0", pitch=-38,
                   _light="219 220 214 178", _ambient="177 191 207 144",
                   _lightHDR="-1 -1 -1 1", _ambientHDR="-1 -1 -1 1")
    vmf.create_ent("env_fog_controller", origin="256 2048 1450", spawnflags=1, fogenable=1,
                   fogblend=0, fogcolor=FOG_COLOR, fogcolor2=FOG_COLOR, fogstart=FOG_START,
                   fogend=FOG_END, fogmaxdensity=FOG_DENSITY, farz=-1)

    for index, point in enumerate(SPAWNS):
        px, py = world(*point)
        height = sample_mesh(z, *point)
        vmf.create_ent("info_player_start" if index == 0 else "info_player_deathmatch",
                       origin=Vec(round(px), round(py), round(float(height) + 20)), angles="0 25 0")
    for marker, point in (("kotun_hill_210", HILL), ("kotun_ridge_132_2", RIDGE)):
        px, py = world(*point)
        vmf.create_ent("info_target", targetname=marker, origin=Vec(px, py, sample_mesh(z, *point) + 8))

    with VMF_PATH.open("w", encoding="utf-8", newline="\n") as output:
        vmf.export(output, inc_version=False)
    return road_results


def render_cameras(vmf, ground, routes):
    outline = {lot.id: building_frame(lot, (DRAFT_WIDTH, DRAFT_HEIGHT), world) for lot in LOTS}
    kinds = {lot.id: lot.kind for lot in LOTS}

    def at(u, v, h=64):
        x, y = world(u, v)
        return Vec(x, y, ground(x, y) + h)

    def facade(lot_id, *, across=0, approach=340, height=64):
        center, tangent, w, d = outline[lot_id]
        normal = np.array([-tangent[1], tangent[0]])
        x, y = center + tangent * across - normal * (d + approach)
        u, v = center - normal * d
        return Vec(x, y, ground(x, y) + height), Vec(u, v, ground(u, v) + 108)

    def room(lot_id, level, u, v, look_u, look_v):
        center, tangent, w, d = outline[lot_id]
        normal = np.array([-tangent[1], tangent[0]])
        z, _ = foundation(center, tangent, w, d, ground)
        floor = z + FACADES[kinds[lot_id]][3] * level
        return (Vec(*(center + tangent * u + normal * v), floor + 62),
                Vec(*(center + tangent * look_u + normal * look_v), floor + 57))

    crossing, deck = next((route, surface[2]) for route, surface in zip(routes, road_surfaces(routes, ground))
                          if route[0].bridge == "B01")
    _, points, _, _, _, (first, last) = crossing
    crossing_view = Vec(*points[(first + last) // 2], deck[first] + 63)
    cameras = [
        ("K01", "Биржа труда", *facade("05", across=154, approach=165)),
        ("K02", "Двор ПР-92", at(556, 223), at(511, 196, 89)),
        ("K03", "Исполком ГИК", *facade("10", across=168, approach=473)),
        ("K04", "Комиссариат КВД", *facade("16", across=142, approach=463)),
        ("K05", "Панорама города", at(716, 434, 730), at(304, 255, 108)),
        ("K06", "Край карты и дальний город", at(81, 117, 184), at(22, 43, 96)),
        ("K07", "Река и Восточный мост", at(709, 541, 150), at(793, 554, 118)),
        ("K08", "У стены", at(688, 427), at(726, 477, 101)),
        ("K09", "Автовокзал в сумерках", *facade("13", across=210)),
        ("K10", "Высота 210", at(*HILL), at(753, 518, 150)),
        ("K11", "Лагерь стаи из леса", at(1471, 136), at(1340, 98, 64)),
        ("K12", "Радиохим издалека", at(975, 1061), at(1011, 1267, 118)),
        ("K13", "Завод малых изделий", *facade("22", across=205, approach=224)),
        ("K14", "Обеденный зал", *facade("23", across=0, approach=-170)),
        ("K15", "Подход к столовой в сумерках", *facade("23", across=360, approach=295)),
        ("K16", "АД-92 · ГИК", *facade("10", across=-220, approach=424)),
        ("K16б", "АД-92 · КВД", *facade("16", across=-220, approach=424)),
        ("K01a", "Биржа · три окна выдачи", *room("05", 0, -690, -110, -947, 22)),
        ("K01b", "Биржа · коридор второго этажа", *room("05", 1, 200, -61, -433, -20)),
        ("K01c", "Биржа · вход в архив", *room("05", 1, 422, -87, 433, 119)),
        ("K02a", "Дом 4А · тамбур и почтовые ящики", *room("04a", 0, -270, -114, -314, -211)),
        ("K02b", "Дом 4А · выход с лестницы", *room("04a", 1, -353, 187, -247, 151)),
        ("K02c", "Дом 4А · кухня", *room("04a", 1, -467, -149, -545, -195)),
        ("K03a", "ГИК · приёмная", *room("10", 0, -730, -70, -733, 139)),
        ("K03b", "ГИК · вход в зал заседаний", *room("10", 1, -663, -66, -660, 157)),
        ("K04a", "КВД · дежурная часть", *room("16", 0, -487, -74, -486, 186)),
        ("K17a", "НКЗ · путь от входа к стационару", *room("17", 0, 0, -218, 0, 130)),
        ("K17b", "НКЗ · палата", *room("17", 1, 453, -60, 453, 165)),
        ("K13a", "Завод · производственный зал", *room("22", 0, -428, -139, -131, 109)),
        ("K14a", "Столовая · обеденный зал", *room("23", 0, 74, -66, -302, 81)),
        ("K04b", "КПГБ · кабинет регистрации", *room("09", 0, -315, -59, -332, 114)),
        ("K09a", "Автовокзал · касса и зал", *room("13", 0, 45, -283, 327, -269)),
        ("K18a", "ГСР · зал ведомств", *room("18", 0, -34, -222, 188, -93)),
        ("R4A", "Двор ПР-92", at(544, 226), at(505, 207, 89)),
        ("R4B", "Улица от биржи труда", at(455, 474), at(265, 490, 73)),
        ("R4C", "Восточный мост · высота 210", crossing_view, at(*HILL, 31)),
        ("R4D", "Лесной подход к Стае", at(1517, 222), at(1378, 166, 68)),
        ("R4E", "Хозяйственный подъезд к заводу", at(755, 73), at(754, 113, 93)),
        ("R4F", "У столовой", at(139, 662), at(79, 592, 67)),
        ("R5A", "Слобода · подходы к трём домам", at(409, 635), at(407, 567, 141)),
        ("R5B", "Слободская · северный фасад общежитий", at(444, 488), at(466, 570, 106)),
        ("R6A", "Двор ПР-92 · ящик у подхода", at(540, 213), at(550, 203, 30)),
        ("R6B", "Подход к Восточному мосту · сумка", at(860, 565), at(868, 557, 19)),
    ]
    with CAMERA_PATH.open("w", encoding="utf-8", newline="") as file:
        rows = csv.writer(file, lineterminator="\n")
        rows.writerow(("Кадр", "Место", "X", "Y", "Z", "Наклон", "Азимут", "Крен"))
        for id, title, pos, target in cameras:
            ang = (target - pos).to_angle()
            name = id.lower().replace("б", "b")
            vmf.create_ent("info_target", targetname="kotun_camera_" + name, origin=pos, angles=ang)
            rows.writerow((id, title, *[round(value, 2) for value in (*pos, *ang)]))


def export_atlas():
    with ATLAS_PATH.open("w", encoding="utf-8", newline="") as file:
        rows = csv.writer(file, lineterminator="\n")
        rows.writerow(("ID", "Назначение", "X₀ схемы", "Y₀ схемы", "X₁ схемы", "Y₁ схемы",
                       "X центра, HU", "Y центра, HU", "Ширина фасада, HU", "Глубина, HU",
                       "Азимут фасада", "Этажи", "Статус"))
        for lot in LOTS:
            center, tangent, w, d = building_frame(lot, (DRAFT_WIDTH, DRAFT_HEIGHT), world)
            yaw = np.degrees(np.arctan2(-tangent[0], tangent[1])) % 360
            rows.writerow((lot.id, lot.name, *lot.bounds, *[round(x, 1) for x in center],
                           round(2 * w, 1), round(2 * d, 1), round(yaw, 1), lot.floors,
                           "Корпус" if lot.kind else "Резерв"))


def sample_mesh(z, u, v):
    """Интерполяция сетки displacement для привязок и плана рельефа."""
    j = np.clip(np.asarray(u) / DRAFT_WIDTH * (z.shape[1] - 1), 0, z.shape[1] - 1)
    i = np.clip((1 - np.asarray(v) / DRAFT_HEIGHT) * (z.shape[0] - 1), 0, z.shape[0] - 1)
    col = np.minimum(j.astype(int), z.shape[1] - 2)
    row = np.minimum(i.astype(int), z.shape[0] - 2)
    east, north = j - col, i - row
    bottom = z[row, col] * (1 - east) + z[row, col + 1] * east
    top = z[row + 1, col] * (1 - east) + z[row + 1, col + 1] * east
    return bottom * (1 - north) + top * north


def build_materials():
    MATERIALS.mkdir(parents=True, exist_ok=True)
    (MATERIALS / "terrain.vmt").write_text(
        '"WorldVertexTransition"\n{\n'
        '\t"$basetexture" "wagtail_kotun/snow"\n'
        '\t"$basetexture2" "wagtail_kotun/stone"\n'
        '\t"$surfaceprop" "dirt"\n\t"$surfaceprop2" "dirt"\n}\n',
        encoding="ascii",
    )
    rng = np.random.default_rng(210132)
    size = 256
    noise = rng.normal(0, 0.16, (size, size))
    # Целочисленные частоты дают бесшовную текстуру без случайного края.
    u, v = np.meshgrid(np.arange(size) * np.pi * 2 / size, np.arange(size) * np.pi * 2 / size)
    for frequency, count in ((2, 15), (5, 20), (12, 23), (28, 29)):
        for _ in range(count):
            du, dv = rng.integers(-frequency, frequency + 1, size=2)
            noise += np.cos(du * u + dv * v + rng.uniform(0, np.pi * 2)) / count
    surfaces = {
        "snow": ((202, 211, 217), 24), "stone": ((124, 129, 126), 42),
        "asphalt": ((77, 82, 82), 23), "gravel": ((131, 128, 118), 34),
        "concrete": ((143, 149, 147), 29), "wall": ((130, 137, 132), 35),
        "plaster": ((184, 183, 166), 22), "brick": ((153, 94, 77), 25),
        "metal": ((84, 97, 101), 24), "maroon": ((113, 66, 64), 21),
        "wood": ((107, 86, 70), 28), "window": ((52, 70, 80), 12),
        "blue": ((86, 131, 133), 21), "horizon": ((145, 161, 166), 18),
        "horizon_water": ((92, 116, 128), 12), "horizon_industry": ((115, 130, 137), 15),
        "horizon_housing": ((149, 158, 157), 11), "horizon_roof": ((101, 114, 122), 14),
        "tile": ((159, 164, 151), 10), "fixture": ((220, 228, 199), 5), "door": ((90, 112, 111), 16),
        "silicate": ((181, 178, 161), 20), "frame": ((77, 89, 87), 12),
        "glass": ((132, 156, 162), 8), "glass_warm": ((200, 178, 143), 7),
        "safety": ((176, 143, 59), 13),
        "paint_office": ((126, 145, 131), 11), "paint_home": ((89, 113, 108), 12),
        "paint_kitchen": ((157, 145, 116), 10), "enamel": ((197, 200, 190), 7),
        "terrazzo": ((141, 147, 142), 53), "lino": ((127, 118, 100), 23),
        "paint_clinic": ((128, 155, 160), 11), "paint_kvd": ((103, 113, 120), 13),
        "roof_clinic": ((55, 74, 91), 17),
        "wall_r3_office": ((126, 145, 131), 11), "wall_r3_home": ((89, 113, 108), 12),
        "wall_r3_clinic": ((128, 155, 160), 11), "wall_r3_kvd": ((103, 113, 120), 13),
        "road_slush": ((72, 78, 80), 22), "road_packed": ((164, 170, 169), 32),
        "road_joint": ((79, 84, 85), 22), "road_bridge": ((108, 116, 120), 20),
        "ice_edge": ((171, 196, 209), 25), "snow_compacted": ((159, 169, 171), 29),
        "roof_flat_snow": ((84, 95, 101), 20), "roof_slope_maroon": ((105, 62, 67), 16),
        "roof_slope_slate": ((102, 110, 108), 19), "roof_slope_clinic": ((60, 82, 98), 14),
        "granite": ((90, 101, 104), 50),
    }
    row, col = np.indices(noise.shape)
    for name, (tint, strength) in surfaces.items():
        texture = np.array(tint) + noise[:, :, None] * strength
        if name in ("brick", "silicate"):
            mortar = (row % 16 < 2) | ((col + (row // 16 % 2) * 32) % 64 < 2)
            texture[mortar] = (157, 150, 136) if name == "brick" else (160, 157, 142)
        elif name in ("metal", "maroon", "wood", "roof_clinic"):
            seams = (col % 64) < 2
            texture[seams] *= .76
        elif name == "wall":
            texture[(col % 128) < 3] *= .77
        elif name == "tile":
            texture[(row % 64 < 2) | (col % 64 < 2)] *= .72
        elif name == "terrazzo":
            chips = rng.random(noise.shape)
            texture[chips < .085] += 33
            texture[chips > .93] -= 29
        elif name.startswith("wall_r3_"):
            texture[:161] = np.array((203, 202, 189)) + noise[:161, :, None] * 13
            texture[247:] = np.array((77, 89, 87)) + noise[247:, :, None] * 8
        elif name in ("road_slush", "road_packed", "road_bridge"):
            cross = (col - 127.5) / 127.5
            edge = smoothstep(.58, .98, abs(cross) + .21 * noise)
            grooves = np.exp(-((abs(cross) - .37) / .084) ** 2) + .64 * np.exp(-((abs(cross) - .16) / .067) ** 2)
            slush = np.array((140, 147, 147) if name != "road_packed" else (196, 202, 205))
            texture = texture * (1 - edge[:, :, None]) + slush * edge[:, :, None]
            texture -= (grooves * (1 - edge))[:, :, None] * (16 if name != "road_bridge" else 8)
        elif name == "ice_edge":
            pattern = noise + .15 * np.sin(u * 29 + v * 3)
            texture[np.abs(pattern + .12) < .024] += 18
        elif name.startswith(("roof_flat_", "roof_slope_")):
            drift = .11 * np.sin(2 * u + .5) + .06 * np.sin(5 * u - 2 * v) + .24 * noise
            if name == "roof_flat_snow":
                # На плоской крыше снег лежит ломаной полосой вдоль парапетов.
                rim = np.maximum(abs(u / np.pi - 1), abs(v / np.pi - 1))
                snow = smoothstep(.70, .83, rim + drift)
                texture[(row % 64 < 2) | ((col + (row // 64 % 2) * 32) % 64 < 2)] *= .88
            else:
                # По горизонтали рисунок повторяется, по скату идёт от карниза к коньку.
                snow = 1 - smoothstep(.15, .26, v / (2 * np.pi) + drift)
                texture[col % 64 < 2] *= .73
                texture[col % 64 == 2] += 9
            frost = np.array((210, 221, 226)) + 25 * noise[:, :, None]
            texture = texture * (1 - snow[:, :, None]) + frost * snow[:, :, None]
        pixels = np.full((size, size, 4), 255, dtype=np.uint8)
        pixels[:, :, :3] = np.clip(texture, 0, 255)
        flags = VTFFlags.ANISOTROPIC
        if name.startswith("wall_r3_"):
            flags |= VTFFlags.CLAMP_T
        elif name in ("road_slush", "road_packed", "road_bridge"):
            flags |= VTFFlags.CLAMP_S
        elif name == "roof_flat_snow":
            flags |= VTFFlags.CLAMP_S | VTFFlags.CLAMP_T
        elif name.startswith("roof_slope_"):
            flags |= VTFFlags.CLAMP_T
        vtf = VTF(size, size, version=(7, 2), fmt=ImageFormats.DXT1, flags=flags)
        vtf.get().copy_from(pixels.tobytes())
        with (MATERIALS / f"{name}.vtf").open("wb") as file:
            vtf.save(file)
        if name in ("snow", "stone"):
            continue
        shader = "UnlitGeneric" if name.startswith("horizon") else "LightmappedGeneric"
        glass = name in ("glass", "glass_warm")
        surface = "glass" if glass else "metal" if name in ("metal", "maroon", "frame") else "wood" if name == "wood" else "concrete"
        surface = {"road_packed": "snow", "snow_compacted": "snow", "ice_edge": "ice"}.get(name, surface)
        transparency = '\t"$translucent" "1"\n\t"%compileTranslucent" "1"\n\t"$alpha" "0.38"\n\t"$nocull" "1"\n' if glass else ""
        (MATERIALS / f"{name}.vmt").write_text(
            f'"{shader}"\n{{\n\t"$basetexture" "wagtail_kotun/{name}"\n'
            f'\t"$surfaceprop" "{surface}"\n{transparency}}}\n',
            encoding="ascii",
        )
    bold = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
    for lot, wording in SIGNS.items():
        sign = Image.new("RGBA", (512, 128), "#27322f")
        pen = ImageDraw.Draw(sign)
        pen.rectangle((6, 6, 505, 121), outline="#beb69f", width=4)
        font_size = 43
        font = ImageFont.truetype(bold, font_size)
        while pen.textlength(wording, font=font) > 465:
            font_size -= 2
            font = ImageFont.truetype(bold, font_size)
        pen.text((256, 63), wording, font=font, fill="#e1dec9", anchor="mm")
        vtf = VTF(512, 128, version=(7, 2), fmt=ImageFormats.DXT1,
                  flags=VTFFlags.ANISOTROPIC | VTFFlags.CLAMP_S | VTFFlags.CLAMP_T)
        vtf.get().copy_from(sign.tobytes())
        name = f"sign_{lot}"
        with (MATERIALS / f"{name}.vtf").open("wb") as file:
            vtf.save(file)
        (MATERIALS / f"{name}.vmt").write_text(
            f'"LightmappedGeneric"\n{{\n\t"$basetexture" "wagtail_kotun/{name}"\n}}\n', encoding="ascii",
        )


def build_sky_materials():
    """Мягкое пасмурное небо с непрерывным градиентом на рёбрах куба."""
    SKY_MATERIALS.mkdir(parents=True, exist_ok=True)
    size = 512
    u, v = np.meshgrid(np.linspace(-1, 1, size), np.linspace(1, -1, size))
    radius = np.sqrt(1 + u * u + v * v)
    horizon = np.array([163, 177, 186])
    rng = np.random.default_rng(108)
    for face in ("ft", "lf", "bk", "rt", "up", "dn"):
        height = (1 if face == "up" else -1 if face == "dn" else v) / radius
        upper = smoothstep(0, .98, height)
        lower = smoothstep(0, .37, -height)
        rgb = horizon + (np.array([91, 110, 125]) - horizon) * upper[:, :, None]
        rgb += (np.array([109, 124, 133]) - horizon) * lower[:, :, None]
        cloud = np.zeros_like(u)
        for _ in range(16):
            wave = rng.uniform(-12, 12, 2)
            cloud += np.sin(wave[0] * u + wave[1] * v + rng.uniform(0, 6.28))
        fade = (1 - u * u) * (1 - v * v) * smoothstep(-.2, .4, height)
        rgb += (cloud * fade * 2.75)[:, :, None]
        if face not in ("up", "dn"):
            # Пояс леса остаётся видимым и при выключенном 3D-заднике.
            rim = 1 - u * u
            ridges = .010 + rim * (.013 + .008 * np.sin(12 * u) + .003 * np.sin(111 * u))
            grove = (1 - smoothstep(ridges - .005, ridges + .006, height)) * smoothstep(-.17, -.045, height)
            rgb -= grove[:, :, None] * np.array([19, 16, 14])
        pixels = np.full((size, size, 4), 255, dtype=np.uint8)
        pixels[:, :, :3] = np.clip(rgb, 0, 255)
        vtf = VTF(size, size, version=(7, 2), fmt=ImageFormats.BGR888,
                  flags=VTFFlags.CLAMP_S | VTFFlags.CLAMP_T)
        vtf.get().copy_from(pixels.tobytes())
        name = f"{SKY_NAME}{face}"
        with (SKY_MATERIALS / f"{name}.vtf").open("wb") as file:
            vtf.save(file)
        (SKY_MATERIALS / f"{name}.vmt").write_text(
            f'"UnlitGeneric"\n{{\n\t"$basetexture" "skybox/{name}"\n'
            '\t"$ignorez" "1"\n\t"$nofog" "1"\n}\n', encoding="ascii",
        )


def build_river_sound():
    """Тихий зацикленный шум течения, монофонический для позиционного звука Source."""
    rate, duration = 22050, 8
    count = rate * duration
    rng = np.random.default_rng(132210)
    frequencies = np.fft.rfftfreq(count, 1 / rate)
    band = (1 - np.exp(-(frequencies / 165) ** 2)) / (1 + (frequencies / 920) ** 2)
    current = np.fft.irfft(np.fft.rfft(rng.normal(size=count)) * band, n=count)
    time = np.arange(count) / rate
    current *= .8 + .11 * np.sin(2 * np.pi * 3 * time / duration) + .07 * np.cos(2 * np.pi * 7 * time / duration)
    samples = np.rint(current / np.max(abs(current)) * 10400).astype("<i2").tobytes()
    pcm = pack_bytes("<HHIIHH", 1, 1, rate, rate * 2, 2, 16)
    cue = pack_bytes("<III4sIII", 1, 1, 0, b"data", 0, 0, 0)
    chunks = b"".join(name + pack_bytes("<I", len(body)) + body for name, body in
                      ((b"fmt ", pcm), (b"cue ", cue), (b"data", samples)))
    path = ROOT / "sound" / RIVER_SOUND
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(b"RIFF" + pack_bytes("<I", len(chunks) + 4) + b"WAVE" + chunks)


def build_plan(z, routes):
    width, height = 1360, 962
    u, v = np.meshgrid(np.linspace(0, DRAFT_WIDTH, width), np.linspace(0, DRAFT_HEIGHT, height))
    heights = sample_mesh(z, u, v)
    metres = heights / UNITS_PER_METRE
    sy, sx = np.gradient(heights, (Y_LIMIT * 2) / height, (X_LIMIT * 2) / width)
    shadow = np.clip((0.69 + sx * 0.77 + sy * 0.53) / np.sqrt(1 + sx * sx + sy * sy), 0.1, 1)
    upland = smoothstep(-1, 22, metres)
    land_low, land_high = np.array([161, 174, 170]), np.array([224, 225, 209])
    rgb = land_low + (land_high - land_low) * upland[:, :, None]
    rgb *= (0.73 + 0.42 * shadow)[:, :, None]
    water = heights < WATER_Z
    wet = smoothstep(0, 3, (WATER_Z - heights) / UNITS_PER_METRE)
    water_rgb = np.array([94, 139, 151]) + np.array([-39, -57, -61]) * wet[:, :, None]
    rgb[water] = water_rgb[water]
    for interval, opacity in ((2, 0.16), (10, 0.36)):
        contours = np.floor(metres / interval)
        edge = np.zeros_like(water)
        edge[1:, :] = contours[1:, :] != contours[:-1, :]
        edge[:, 1:] |= contours[:, 1:] != contours[:, :-1]
        rgb[edge & ~water] *= 1 - opacity

    margin, top = 36, 110
    paper = Image.new("RGB", (width + margin * 2, top + height + 80), "#182322")
    image = Image.fromarray(np.uint8(np.clip(rgb, 0, 255)))
    paper.paste(image, (margin, top))
    draw = ImageDraw.Draw(paper)
    fonts = Path("/usr/share/fonts/truetype/dejavu")
    title = ImageFont.truetype(str(fonts / "DejaVuSans-Bold.ttf"), 32)
    medium = ImageFont.truetype(str(fonts / "DejaVuSans-Bold.ttf"), 16)
    small = ImageFont.truetype(str(fonts / "DejaVuSans.ttf"), 15)
    ink, sand, faint = "#eee9d9", "#d9c292", "#a9b5b1"
    draw.text((margin, 24), "КОМСОМОЛЬСК-НА-КОТУНЕ", font=title, fill=ink)
    draw.text((margin, 72), "ГОРОДСКИЕ КВАРТАЛЫ И ОКРАИНЫ", font=small, fill=faint)
    draw.text((width + margin, 70), "614 × 434 м   /   v0.8 R6", font=medium, fill=sand, anchor="ra")
    draw.rectangle((margin - 1, top - 1, width + margin, top + height), outline="#6d7972")

    def canvas(u, v):
        return margin + u * width / DRAFT_WIDTH, top + v * height / DRAFT_HEIGHT

    for road in ROADS:
        draw.line([canvas(*point) for point in road.points], fill="#e1d6b8" if road.urban else "#b8a88a",
                  width=max(2, round(road.width * width / (2 * X_LIMIT))), joint="curve")
    draw.line([canvas(*point) for point in HILL_TRAIL], fill="#d0a852", width=2, joint="curve")
    for chain in WALLS:
        draw.line([canvas(*point) for point in chain], fill="#484c4b", width=5, joint="curve")
    for lot in LOTS:
        x0, y0, x1, y1 = atlas_bounds(lot, (DRAFT_WIDTH, DRAFT_HEIGHT))
        if lot.kind:
            center, tangent, w, d = building_frame(lot, (DRAFT_WIDTH, DRAFT_HEIGHT), world)
            normal = np.array([-tangent[1], tangent[0]])
            corners = [canvas(*draft(*(center + tangent * u + normal * v)))
                       for u, v in ((-w, -d), (w, -d), (w, d), (-w, d))]
        else:
            corners = [canvas(*point) for point in ((x0, y0), (x1, y0), (x1, y1), (x0, y1))]
        draw.polygon(corners, fill="#7b6460" if lot.kind else None, outline="#4a4741", width=2)
        lot_label = lot.id.upper()
        if lot.id.startswith("04"):
            suffix = {"a": "А", "b": "Б", "v": "В", "g": "Г", "d": "Д", "e": "Е", "zh": "Ж", "z": "З"}
            lot_label = "04" + suffix[lot.id[2:]]
        if len(lot_label) <= 3:
            label_at = canvas(*draft(*center)) if lot.kind else canvas((x0 + x1) / 2, (y0 + y1) / 2)
            draw.text(label_at, lot_label,
                      font=small, fill="#f1e4d1" if lot.kind else "#2b312f", anchor="mm")
    for road, xy, _, _, _, span in routes:
        if span:
            a, b = span
            draw.line([canvas(*draft(*p)) for p in xy[a:b+1]], fill="#9c664d", width=6)
            tag = canvas(*draft(*xy[(a + b) // 2]))
            draw.text((tag[0] + 8, tag[1] - 14), road.bridge, font=medium, fill="#4a2d21")
    map_labels = (
        ((252, 749), "Южные ворота", None),
        (HILL, "Высота 210", "Северный склон"),
        ((1381, 184), "Лагерь стаи", None),
        (RIDGE, "Гряда 132,2", None),
        ((1500, 370), "Подход к ВДК", None),
        ((1212, 1087), "Южная промзона", None),
        ((343, 1131), "Юго-западная площадка", None),
        ((828, 565), "Речная долина", None),
    )
    for (px, py), label, detail in map_labels:
        tx = margin + px * width / DRAFT_WIDTH
        ty = top + py * height / DRAFT_HEIGHT
        left, upper, right, bottom = draw.textbbox((tx, ty), label, font=medium, anchor="mm")
        if detail:
            bottom += 19
        draw.rounded_rectangle((left - 10, upper - 6, right + 10, bottom + 7), radius=3, fill="#223331")
        draw.text((tx, ty), label, font=medium, fill=ink, anchor="mm")
        if detail:
            draw.text((tx, ty + 20), detail, font=small, fill=faint, anchor="mm")

    right = margin + width - 27
    draw.polygon(((right, top + 44), (right + 9, top + 70), (right, top + 63), (right - 9, top + 70)),
                 fill="#243331")
    draw.text((right, top + 33), "С", font=medium, fill="#243331", anchor="mm")
    footer = top + height + 38
    draw.text((margin, footer), "Заливка — здания · контур — резерв · Б01–Б03 — мосты", font=small,
              fill=faint, anchor="lm")
    ruler = 100 * UNITS_PER_METRE * width / (2 * X_LIMIT)
    x0 = margin + width - ruler
    draw.line((x0, footer, x0 + ruler, footer), fill=sand, width=2)
    for fraction, label in ((0, "0"), (0.5, "50"), (1, "100 м")):
        pos = x0 + ruler * fraction
        draw.line((pos, footer - 6, pos, footer + 6), fill=sand, width=2)
        draw.text((pos, footer + 12), label, font=small, fill=ink, anchor="mt")
    PLAN_PATH.parent.mkdir(parents=True, exist_ok=True)
    paper.save(PLAN_PATH, optimize=True)


def validate(x, y, z, blend, road_results):
    with VMF_PATH.open(encoding="utf-8") as file:
        parsed = VMF.parse(Keyvalues.parse(file, str(VMF_PATH)))
    tiles = [side for solid in parsed.brushes for side in solid.sides
             if side.disp_power and side.mat == "wagtail_kotun/terrain"]
    assert len(tiles) == TILES_X * TILES_Y
    edges = {}
    for tile in tiles:
        assert tile.disp_power == POWER
        j = int(np.searchsorted(x, tile.disp_pos.x))
        i = int(np.searchsorted(y, tile.disp_pos.y))
        assert tile.disp_pos == Vec(x[j], y[i], BASE_Z)
        assert any(p.z == BASE_Z for p in tile.planes)
        for dy in range(CELLS + 1):
            for dx in range(CELLS + 1):
                key = (i + dy, j + dx)
                vert = tile[dx, dy]
                point = (round(vert.distance + BASE_Z, 3), vert.alpha)
                assert vert.normal == Vec(0, 0, 1)
                assert point == (z[key], blend[key])
                if dy in (0, CELLS) or dx in (0, CELLS):
                    assert edges.setdefault(key, point) == point
    assert len(parsed.by_class["info_player_start"]) == 1
    assert len(parsed.by_class["info_player_deathmatch"]) == len(SPAWNS) - 1
    for px, py in SPAWNS:
        assert sample_mesh(z, px, py) > WATER_Z + 200
    assert 840 <= sample_mesh(z, *HILL) <= 930
    assert 230 <= sample_mesh(z, *RIDGE) <= 315
    names = {entity["targetname"] for entity in parsed.entities}
    assert len(parsed.by_class["sky_camera"]) == 1
    assert len([name for name in names if name.startswith(("kotun_lot_", "kotun_reserve_"))]) == len(LOTS)
    for road, offsets, deck in road_results:
        if road.bridge:
            assert f"kotun_bridge_{road.bridge.lower()}" in names
        # Отдельные пороги для улиц и внешних подъездов с естественным откосом.
        pitch = np.max(abs(np.diff(deck) / np.diff(offsets)))
        assert pitch < .36, (road.name, float(pitch))

    # Проверяем соединение всех трёх выходов реки по сетке готового рельефа.
    dry = sample_mesh(z, np.linspace(0, DRAFT_WIDTH, 473)[None, :],
                      np.linspace(0, DRAFT_HEIGHT, 335)[:, None]) >= WATER_Z
    queue = deque([(0, 264)])
    visited = set(queue)
    assert not dry[0, 264]
    while queue:
        row, col = queue.popleft()
        for next_row, next_col in ((row - 1, col), (row + 1, col), (row, col - 1), (row, col + 1)):
            pair = (next_row, next_col)
            if (0 <= next_row < dry.shape[0] and 0 <= next_col < dry.shape[1]
                    and pair not in visited and not dry[pair]):
                visited.add(pair)
                queue.append(pair)
    assert (301, 0) in visited and (216, dry.shape[1] - 1) in visited
    assert len(visited) == np.count_nonzero(~dry), "Обнаружена изолированная впадина с водой"

    for path in MATERIALS.glob("*.vtf"):
        with path.open("rb") as file:
            texture = VTF.read(file)
            expected = (512, 128) if path.stem.startswith("sign_") else (256, 256)
            assert (texture.width, texture.height) == expected
    print(f"{len(tiles)} участков · {len(ROADS)} дорог · 3 моста · {len(LOTS)} контуров атласа")
    print(f"Рельеф от {z.min()/40:.1f} до {z.max()/40:.1f} м, гряда {sample_mesh(z, *RIDGE)/40:.1f} м")


def pack():
    archive = ROOT / "downloads" / f"{NAME}-v08-r6-source.zip"
    archive.parent.mkdir(parents=True, exist_ok=True)
    with ZipFile(archive, "w", ZIP_DEFLATED) as output:
        output.write(VMF_PATH, f"mapsrc/{VMF_PATH.name}")
        for path in sorted([*MATERIALS.iterdir(), *SKY_MATERIALS.glob(SKY_NAME + "*")]):
            output.write(path, f"garrysmod/{path.relative_to(ROOT)}")
        sound_path = Path("sound") / RIVER_SOUND
        output.write(ROOT / sound_path, f"garrysmod/{sound_path}")
        output.write(PLAN_PATH, PLAN_PATH.relative_to(ROOT))
        for path in (CAMERA_PATH, ATLAS_PATH, *sorted((ROOT / "docs").glob("kotun-v08-r6*"))):
            output.write(path, path.relative_to(ROOT))
        autorun = Path("lua/autorun/server/sv_wagtail_kotun_mounts.lua")
        source = ROOT / autorun
        if not source.is_file():
            source = ROOT / "garrysmod" / autorun
        output.write(source, f"garrysmod/{autorun}")
        for script in ("build-kotun-terrain.py", "kotun_layout.py", "kotun_structures.py",
                       "kotun_props.py", "kotun_architecture.py", "kotun_storeys.py", "kotun_interiors.py",
                       "kotun_departments.py", "kotun_landscape.py", "check-kotun-bsp.py"):
            output.write(ROOT / "scripts" / script, f"scripts/{script}")
    print(archive.relative_to(ROOT))


if __name__ == "__main__":
    routes = road_layout()
    grid = mesh(routes)
    deck = build_vmf(*grid, routes)
    build_materials()
    build_sky_materials()
    build_river_sound()
    build_plan(grid[2], routes)
    validate(*grid, deck)
    export_atlas()
    pack()
