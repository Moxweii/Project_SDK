#!/usr/bin/env python3
"""Проверяет BSP по данным сборки, включая коллизии и привязки."""
from collections import Counter
from argparse import ArgumentParser
import csv
from io import BytesIO
from itertools import combinations
from pathlib import Path
from struct import iter_unpack, unpack_from
import numpy as np
import re
import runpy
import wave

from srctools import Vec
from srctools.bsp import BSP, BSP_LUMPS as L, BrushContents as C, VisLeaf
from kotun_architecture import SLOBODA_HOMES, front_openings, rear_openings
from kotun_interiors import HOME_PATHS
from kotun_landscape import HILL_TRAIL, segment_distances
from kotun_layout import LOTS, SEARCH_SITES
from kotun_storeys import Storeys
from kotun_structures import (FACADES, FOG_DENSITY, FOG_END, FOG_START, SKY_SCALE, building_frame,
                              building_stairs, foundation, junction_bands, road_surfaces)

m = runpy.run_path(str(Path(__file__).with_name('build-kotun-terrain.py')))
routes = m['road_layout']()
x, y, z, blend = m['mesh'](routes)


def ground(a, b):
    return m['sample_mesh'](z, *m['draft'](a, b))


parser = ArgumentParser(description=__doc__)
parser.add_argument("bsp", type=Path)
parser.add_argument("--reports", type=Path, help="Сохранить реестры моделей и опор в этот каталог")
args = parser.parse_args()
bsp = BSP(args.bsp)
assert bsp.version.value == 20
raw = {k: bsp.lumps[k].data for k in (L.DISPINFO, L.DISP_VERTS, L.DISP_TRIS, L.LIGHTING_HDR,
                                      L.LIGHTING, L.PHYSDISP, L.PHYSCOLLIDE, L.LEAFWATERDATA, L.VISIBILITY)}
assert all(raw.values())
ents = {e['targetname']: e for e in bsp.ents.entities if e['targetname']}
counts = {k: sum(n.startswith('kotun_' + k + '_') for n in ents)
          for k in ('lot', 'reserve', 'bridge', 'gate', 'service', 'registry', 'winter', 'node', 'entry')}
print('counts', counts, flush=True)
assert counts['lot'] == 45 and counts['reserve'] == 1 and counts['bridge'] == 3 and counts['gate'] == 2
assert counts['service'] == 14 and counts['registry'] == 9
assert {'kotun_node_m09', 'kotun_node_m10', 'kotun_service_factoryworks', 'kotun_service_canteen'} <= ents.keys()
assert counts['entry'] == 45
assert sum(name.startswith('kotun_camera_') for name in ents) == 43
assert sum(name.startswith('kotun_r2door_') for name in ents) == 17
assert sum(name.startswith('kotun_r3door_') for name in ents) == 38
assert {"kotun_entry_10_r1", "kotun_entry_16_r1", "kotun_entry_17_r1",
        "kotun_light_nkz", "kotun_light_nkz_emergency"} <= ents.keys()
props = list(bsp.ents.by_class['prop_dynamic_override'])
print('Моделей HL2:', len(props), flush=True)
assert len(props) > 400 and all(e['model'].startswith('models/props_') for e in props)
sky = [e for e in props if e['targetname'] == 'kotun_horizon']
assert len(sky) >= 130 and all(0 < float(e['modelscale']) < .2 for e in sky)
assert all(not e["model"].startswith("models/props_buildings/") for e in sky)
assert all(f.compress_type == 0 for f in bsp.pakfile.infolist()) and bsp.pakfile.testzip() is None
contents = {name.casefold() for name in bsp.pakfile.namelist()}
material_dir = Path(__file__).resolve().parents[1] / "materials"
if not material_dir.is_dir():
    material_dir = material_dir.parent / "garrysmod" / "materials"
paths = [*(material_dir / "wagtail_kotun").iterdir(), *(material_dir / "skybox").glob("wagtail_kotun*")]
assert {"materials/" + path.relative_to(material_dir).as_posix().casefold() for path in paths} <= contents
river_audio = bsp.pakfile.read("sound/" + m["RIVER_SOUND"])
with wave.open(BytesIO(river_audio)) as sound:
    assert sound.getparams()[:4] == (1, 2, 22050, 176400)
assert river_audio[36:44] == b"cue \x1c\x00\x00\x00"
roof_faces = Counter(face.texinfo.mat for face in bsp.faces if face.texinfo)
assert roof_faces["wagtail_kotun/roof_snow"] == 0
assert all(roof_faces[f"wagtail_kotun/roof_{suffix}"] > 0 for suffix in
           ("flat_snow", "slope_maroon", "slope_slate", "slope_clinic"))

coords=list(iter_unpack('<5f',raw[L.DISP_VERTS]))
tiles = 0
for face in bsp.faces:
    key = face._dispinfo_ind
    if key < 0:
        continue
    sx,sy,sz,start,_,power=unpack_from('<3f3i',raw[L.DISPINFO],key*176)
    assert power == 3
    if sz != -400:
        continue
    tiles += 1
    corners=[edge.a for edge in face.edges]
    corner=corners.index(Vec(sx,sy,sz))
    dc=(corners[(corner-1)%4]-corners[corner])/8
    dr=(corners[(corner+1)%4]-corners[corner])/8
    for dy in range(9):
        for dx in range(9):
            pt=corners[corner]+dy*dr+dx*dc
            i,j=np.searchsorted(y,pt.y),np.searchsorted(x,pt.x)
            nx,ny,nz,dist,a=coords[start+dy*9+dx]
            assert nx==ny==0 and abs(nz-1)<.000001 and abs(pt.z+dist*nz-z[i,j])<.001 and a==blend[i,j]
assert tiles == 384

leaf_raw = bsp.lumps[L.LEAFS].data
tree = bsp.bmodels[bsp.ents.spawn].node


def leaf(p):
    node=tree
    while not isinstance(node,VisLeaf):
        node=node.child_neg if node.plane.normal.dot(p) > node.plane.dist else node.child_pos
    return node

def brush_inside(point, brush):
    return all(side.plane.normal.dot(point) <= side.plane.dist + .01 for side in brush.sides)


def embedded(point, water=True):
    area = leaf(point)
    contents = C.SOLID | C.WATER if water else C.SOLID
    return bool(area.contents & contents) or any(
        brush.contents & C.SOLID and brush_inside(point, brush) for brush in area.brushes
    )


area = leaf(Vec.from_str(next(e for e in bsp.ents.entities if e['classname']=='sky_camera')['origin']))
leaf_indices = {id(v): i for i,v in enumerate(bsp.visleafs)}
def actual_area(v):
    packed = unpack_from('<H', leaf_raw, leaf_indices[id(v)] * bsp.lump_layout['LEAF'].size + 6)[0]
    return packed & 511
world_area, sky_area = actual_area(leaf(Vec(-4500,32,500))), actual_area(area)
print('World area', world_area, 'sky area', sky_area, area.contents, Counter(actual_area(leaf(Vec.from_str(e['origin']))) for e in sky), flush=True)
assert sky_area != world_area and all(actual_area(leaf(Vec.from_str(e['origin'])))==sky_area for e in sky)
camera, = bsp.ents.by_class["sky_camera"]
fog, = bsp.ents.by_class["env_fog_controller"]
assert float(camera["scale"]) == SKY_SCALE
for key, wanted in (("fogstart", FOG_START), ("fogend", FOG_END), ("fogmaxdensity", FOG_DENSITY)):
    assert abs(float(fog[key]) - wanted) < .02
    ratio = SKY_SCALE if key != "fogmaxdensity" else 1
    assert abs(float(camera[key]) * ratio - wanted) < .02
silhouettes = []
for name, roof in ents.items():
    if not name.startswith("kotun_r4sky_roof_"):
        continue
    p = Vec.from_str(roof["origin"])
    base = Vec.from_str(ents[name.replace("_roof_", "_base_")]["origin"])
    assert actual_area(leaf(p + Vec(0, 0, 1))) == sky_area
    assert embedded(p - Vec(0, 0, .8), False)
    assert not embedded(p + Vec(0, 0, .8), False)
    silhouettes.append((p.z - base.z) * SKY_SCALE / m["UNITS_PER_METRE"])
assert len(silhouettes) >= 32 and 6.9 <= min(silhouettes) <= max(silhouettes) <= 11
ice = [e for name, e in ents.items() if name.startswith("kotun_r4ice_")]
assert len(ice) >= 12 and all(e["classname"] == "func_brush" and e["solidity"] == "1" for e in ice)
assert sum(name.startswith("kotun_r4pier_") for name in ents) == 5
for name, pier in ents.items():
    if name.startswith("kotun_r4pier_"):
        assert embedded(Vec.from_str(pier["origin"]), False)
print("Задник:", len(silhouettes), "корпусов", round(min(silhouettes), 2), "–", round(max(silhouettes), 2),
      "м. Фрагменты наледи:", len(ice), flush=True)
for e in bsp.ents.entities:
    if e['classname'].startswith('info_player_') or e['targetname'].startswith(
        ('kotun_service_', 'kotun_registry_', 'kotun_winter_', 'kotun_camera_', 'kotun_river_sound_')
    ):
        if embedded(Vec.from_str(e['origin'])+Vec(0,0,2)):
            raise AssertionError(('Маркер внутри препятствия', e['targetname'] or e['origin']))

searches = {name.removeprefix("kotun_search_"): entity for name, entity in ents.items()
            if name.startswith("kotun_search_")}
assert len(searches) == 11 and searches.keys() == {id for id, _, _ in SEARCH_SITES}
for id, location, yaw in SEARCH_SITES:
    marker = Vec.from_str(searches[id]["origin"])
    assert np.allclose((marker.x, marker.y), m["world"](*location), atol=.02, rtol=0)
    assert float(searches[id]["angles"].split()[1]) == yaw
    assert min(float(segment_distances(marker.x, marker.y, xy)) - road.width / 2
               for road, xy, *_ in routes) >= 112
    for dx in (-30, 0, 30):
        for dy in (-30, 0, 30):
            assert embedded(marker + Vec(dx, dy, -.35), False), id
            assert not embedded(marker + Vec(dx, dy, 3)), id
            assert not embedded(marker + Vec(dx, dy, 64)), id
print("Обыскиваемые объекты:", len(searches), "опор вне проезжей части", flush=True)

samples=0
route_errors=[]
unsupported=[]
surface = road_surfaces(routes, ground)


def overlap(first, second):
    """Проверяем пересечение внутренних областей двух выпуклых контуров."""
    if np.any(first.min(axis=0) >= second.max(axis=0)) or np.any(second.min(axis=0) >= first.max(axis=0)):
        return False
    edges = np.concatenate((np.roll(first, -1, axis=0) - first, np.roll(second, -1, axis=0) - second))
    normals = edges[:, ::-1] * (-1, 1)
    normals /= np.linalg.norm(normals, axis=1)[:, None]
    a, b = first @ normals.T, second @ normals.T
    return bool(np.all(np.minimum(a.max(axis=0), b.max(axis=0)) - np.maximum(a.min(axis=0), b.min(axis=0)) > .1))


footprints = []
for lot in LOTS:
    if lot.kind:
        center, tangent, w, d = building_frame(lot, (m["DRAFT_WIDTH"], m["DRAFT_HEIGHT"]), m["world"])
        normal = np.array([-tangent[1], tangent[0]])
        footprints.append((lot.id, np.array([center + tangent * u + normal * v
                            for u, v in ((-w, -d), (w, -d), (w, d), (-w, d))])))
assert len(footprints) == 45
for (first_id, first), (second_id, second) in combinations(footprints, 2):
    assert not overlap(first, second), ("Сопряжение фундаментов", first_id, second_id)
urban_edges = []
for (road, *_), (left, right, deck) in zip(routes, surface):
    polygons = np.array(list(zip(left[:-1], right[:-1], right[1:], left[1:])))
    for lot_id, polygon in footprints:
        assert not any(overlap(polygon, section) for section in polygons), ("Здание на дороге", lot_id, road.name)
    if road.urban:
        urban_edges.extend(deck - ground(*left.T))
        urban_edges.extend(deck - ground(*right.T))
assert np.percentile(urban_edges, 90) < 10
print("Контуры:", len(footprints), "зданий и", len(routes), "дорог без пересечений. Медиана кромки:",
      round(float(np.median(urban_edges)), 1), "HU", flush=True)

paths = [Vec.from_str(e["origin"]) for name, e in ents.items() if name.startswith("kotun_r5walk_")]
assert len(paths) >= 55
for point in paths:
    assert embedded(point - Vec(0, 0, 5), False) and not embedded(point + Vec(0, 0, 64), False), point
for i in range(1, 7):
    anchor = Vec.from_str(ents[f"kotun_winter_lamp_{i}"]["origin"])
    model = ents[f"kotun_mount_floor_streetlamp_{i}_f01_base"]
    assert Vec.from_str(model["origin"]) == anchor
    assert embedded(anchor - Vec(0, 0, .35), False) and not embedded(anchor + Vec(0, 0, 2), False)
print("Подходы Слободы:", len(paths), "точек. Опоры фонарей: 6", flush=True)
window_probes = 0
for lot in LOTS:
    if lot.id not in SLOBODA_HOMES:
        continue
    center, tangent, w, d = building_frame(lot, (m["DRAFT_WIDTH"], m["DRAFT_HEIGHT"]), m["world"])
    normal = np.array([-tangent[1], tangent[0]])
    floor, _ = foundation(center, tangent, w, d, ground)
    story = FACADES[lot.kind][3]
    for side, openings in ((-1, front_openings(lot, w, story)), (1, rear_openings(lot, w, story))):
        for opening in openings:
            if opening.kind == "door":
                continue
            sample = center + normal * side * (d - 2) + tangent * (opening.x + 10)
            assert not embedded(Vec(*sample, floor + opening.z + opening.height / 2), False), (lot.id, opening)
            window_probes += 1
print("Оконные проёмы Слободы:", window_probes, flush=True)
emitters = [e for e in bsp.ents.by_class["ambient_generic"] if e["message"] == m["RIVER_SOUND"]]
assert len(emitters) == 3 and all(e["spawnflags"] == "0" and float(e["radius"]) == 880 for e in emitters)

bands = list(junction_bands(routes))
join_errors = [np.ptp(np.concatenate([surface[route_id][2][indices] for route_id, indices in points]))
               for points in bands]
assert len(bands) == 15 and max(join_errors) <= 1
bridge_probes = 0
for (road,xy,offsets,transverse,_,span),(_,_,deck) in zip(routes,surface):
    assert np.max(abs(np.diff(deck)/np.diff(offsets)))<=.171
    if span: assert np.ptp(deck[span[0]:span[1]+1])<.02
    for i,(a,b) in enumerate(zip(xy,xy[1:])):
        for t in (0,.25,.5,.75):
            for lateral in (-26,0,26):
                mid_xy=a*(1-t)+b*t+lateral*(transverse[i]*(1-t)+transverse[i+1]*t)
                h=(1-t)*deck[i]+t*deck[i+1]
                if embedded(Vec(*mid_xy,h+30)):
                    route_errors.append((road.name,tuple(round(float(a),1) for a in m['draft'](*mid_xy)),round(h,1)))
                if not span or not span[0]<=i<span[1]:
                    terrain=ground(*mid_xy)
                    if terrain < h - 4:
                        test=max(terrain-5,h-23)
                        if not embedded(Vec(*mid_xy,test),False):
                            unsupported.append((road.name, tuple(round(float(a),1) for a in m['draft'](*mid_xy))))
                samples+=1
            if span and span[0] - 1 <= i <= span[1]:
                for lateral in (-57, -29, 0, 29, 57):
                    mid_xy = a * (1 - t) + b * t + lateral * (transverse[i] * (1 - t) + transverse[i + 1] * t)
                    h = (1 - t) * deck[i] + t * deck[i + 1]
                    bridge_probes += 1
                    if not embedded(Vec(*mid_xy, h - 1.5), False) or any(
                        embedded(Vec(*mid_xy, h + level), False) for level in (4, 28, 57, 91)
                    ):
                        route_errors.append((road.name, "габарит", i, lateral))
print('roads', samples,'blocked',len(route_errors),route_errors[:22], 'unsupported', len(unsupported),unsupported[:12],flush=True)
print("Узлы дорог:", len(bands), "максимальный перепад", max(join_errors),
      "HU. Проезд по мостам:", bridge_probes, "точек", flush=True)
trail_peak = 0
for first, last in zip(HILL_TRAIL, HILL_TRAIL[1:]):
    line = np.linspace(m["world"](*first), m["world"](*last), 40)
    heights = ground(*line.T)
    slope = np.max(abs(np.diff(heights)) / np.linalg.norm(np.diff(line, axis=0), axis=1))
    trail_peak = max(trail_peak, slope)
assert trail_peak <= .3
print("Максимальный продольный уклон тропы:", round(float(trail_peak) * 100, 1), "%", flush=True)

interior_errors = []
paths = [entity for name, entity in ents.items() if name.startswith("kotun_r2path_")]
assert len(paths) >= 45
for entity in paths:
    center = Vec.from_str(entity["origin"])
    if any(embedded(center + Vec(0, 0, dz), False) for dz in (-47, -28, 0, 23, 36)):
        interior_errors.append(entity["targetname"])
print("Контрольные точки помещений R2:", len(paths), "препятствия:", interior_errors, flush=True)

departments = {}
for name, entity in ents.items():
    if not name.startswith("kotun_r3path_"):
        continue
    lot = name.split("_")[2]
    center = Vec.from_str(entity["origin"])
    departments[lot] = departments.get(lot, 0) + 1
    if any(embedded(center + Vec(0, 0, dz), False) for dz in (-47, -28, 0, 23, 36)):
        interior_errors.append(name)
assert set(departments) == {"09", "10", "13", "16", "17", "18", "22", "23"}
print("Контрольные точки R3 по корпусам:", departments, "препятствия:", interior_errors, flush=True)

clinic = next(lot for lot in LOTS if lot.id == "17")
center, tangent, w, d = building_frame(clinic, (m["DRAFT_WIDTH"], m["DRAFT_HEIGHT"]), m["world"])
normal = np.array([-tangent[1], tangent[0]])
floor, _ = foundation(center, tangent, w, d, ground)
clinic_points = 0
for v in np.linspace(-d + 24, d - 25, 27):
    for u in (-42, 0, 42):
        x, y = center + u * tangent + v * normal
        clinic_points += 1
        if not embedded(Vec(x, y, floor - .35), False) or any(
            embedded(Vec(x, y, floor + dz), False) for dz in (3, 32, 58, 84)
        ):
            interior_errors.append(("17", round(v), u))
print("Ось прохода НКЗ:", clinic_points, "точек, препятствия:", interior_errors, flush=True)
yard_errors = []
yard_points = 0
for first, last in HOME_PATHS:
    for u, v in np.linspace(first, last, 16):
        x, y = m["world"](u, v)
        height = ground(x, y)
        yard_points += 1
        if not embedded(Vec(x, y, height + .3), False) or embedded(Vec(x, y, height + 72), False):
            yard_errors.append((u, v))
print("Подходы 4А:", yard_points, "точек, ошибки:", yard_errors, flush=True)

for u,v in ((850,320),(531,868),(1405,774),(685,686)):
    assert leaf(Vec(*m['world'](u,v),-270)).contents&C.WATER

mounted = [e for e in props if e["targetname"].startswith("kotun_mount_")]
assert mounted and len({e["targetname"] for e in mounted}) == len(mounted)
placement_rows = []
mount_errors = []
for entity in mounted:
    name = entity["targetname"]
    name_parts = name.split("_", 3)
    mount, key = name_parts[2], name_parts[3]
    zone, level = re.match(r"(.+?)_f([0-9]{2})_", key).groups()
    point = Vec.from_str(entity["origin"])
    if mount == "surface":
        upstream = key.split("__", 1)[1]
        assert "kotun_mount_floor_" + upstream in ents, name
        expected = "Модель столешницы"
    else:
        expected = point.z
        if zone != "rad_yard":
            floor_marker = Vec.from_str(ents[f"kotun_floor_{zone}_f{level}"]["origin"])
            assert abs(floor_marker.z - point.z) < .02, name
        if not embedded(point - Vec(0, 0, .35), False) or embedded(point + Vec(0, 0, .35), False):
            mount_errors.append((name, point))
    placement_rows.append((name, entity["model"], zone, level, mount, point.x, point.y, expected,
                           "UNTESTED", "scripts/kotun_structures.py"))
print("Опоры моделей:", len(placement_rows), "ошибок:", mount_errors, flush=True)

for name, entity in ents.items():
    if name.startswith("kotun_fixture_"):
        point = Vec.from_str(entity["origin"])
        if not embedded(point + Vec(0, 0, .35), False) or embedded(point - Vec(0, 0, 6), False):
            mount_errors.append((name, point))
        zone, level, _ = name.removeprefix("kotun_fixture_").split("_", 2)
        placement_rows.append((name, "wagtail_kotun/fixture", zone, level[1:], "ceiling",
                               point.x, point.y, point.z, "PASS (геометрия BSP)", "scripts/kotun_structures.py"))

if args.reports:
    args.reports.mkdir(parents=True, exist_ok=True)
    with (args.reports / "kotun-placement.csv").open("w", encoding="utf-8", newline="") as file:
        rows = csv.writer(file, lineterminator="\n")
        rows.writerow(("ID", "Модель", "Здание или двор", "Этаж", "Опора", "X", "Y",
                       "Ожидаемая Z в HU", "Проверка модели в игре", "Источник"))
        rows.writerows(sorted(placement_rows))
    with (args.reports / "kotun-assets.csv").open("w", encoding="utf-8", newline="") as file:
        rows = csv.writer(file, lineterminator="\n")
        rows.writerow(("Модель", "Класс", "Окраска", "Масштаб", "Solid", "Количество", "Габариты и pivot"))
        manifest = Counter((e["model"], e["classname"], e["skin"], e["modelscale"], e["solid"]) for e in props)
        for descriptor, quantity in sorted(manifest.items()):
            rows.writerow((*descriptor, quantity, "По смонтированной MDL при запуске"))

assert Storeys(0, 120, 8, 2).flight(0)[1] == 9
assert Storeys(0, 120, 8, 2).ceiling(0) == 112
stairs = []
stair_points = 0
for lot in LOTS:
    if lot.floors<2:
        continue
    center,tangent,w,d=building_frame(lot,(m['DRAFT_WIDTH'],m['DRAFT_HEIGHT']),m['world'])
    normal=np.array([-tangent[1],tangent[0]])
    story=FACADES[lot.kind][3]
    floor, _ = foundation(center, tangent, w, d, ground)
    storeys = Storeys(floor, story, 8, lot.floors)
    for shaft, (left, right, landing, front, back) in enumerate(building_stairs(lot.id, w, d, story), 1):
        for i in range(lot.floors - 1):
            base, steps, riser = storeys.flight(i)
            half = story / 2
            stride = (right - left) / steps
            assert 6 <= riser <= 8 and stride >= 11
            for flight in (0, 1):
                v = front + (back - front) * (.75 if flight else .25)
                for s in range(steps):
                    u = right - (s + .5) * stride if flight else left + (s + .5) * stride
                    h = floor + base + flight * half + (s + 1) * riser
                    for lateral in (-16, 0, 16):
                        xy = center + u * tangent + (v + lateral) * normal
                        stair_points += 1
                        if not embedded(Vec(*xy, h - .35), False) or any(
                            embedded(Vec(*xy, h + clearance)) for clearance in (.35, 18, 36, 54, 72, 88)
                        ):
                            stairs.append((lot.id, shaft, i, flight, s, lateral))
            for fraction in (.25, .75):
                xy = center + (right + 28) * tangent + (front + (back - front) * fraction) * normal
                stair_points += 1
                if embedded(Vec(*xy, floor + base + half + 88)):
                    stairs.append((lot.id, shaft, i, 'landing', fraction))
print('Лестницы:', stair_points, 'точек, препятствий:', len(stairs), stairs[:30], flush=True)
assert not any((route_errors, unsupported, stairs, mount_errors, interior_errors, yard_errors)), mount_errors
