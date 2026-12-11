#!/usr/bin/env python3
"""Проверяет BSP по данным сборки, включая коллизии и привязки."""
from collections import Counter
from argparse import ArgumentParser
import csv
from pathlib import Path
from struct import iter_unpack, unpack_from
import numpy as np
import re
import runpy

from srctools import Vec
from srctools.bsp import BSP, BSP_LUMPS as L, BrushContents as C, VisLeaf
from kotun_interiors import HOME_PATHS
from kotun_layout import LOTS
from kotun_storeys import Storeys
from kotun_structures import FACADES, building_frame, building_stairs, foundation, road_surfaces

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
assert sum(name.startswith('kotun_camera_') for name in ents) == 33
assert sum(name.startswith('kotun_r2door_') for name in ents) == 17
assert sum(name.startswith('kotun_r3door_') for name in ents) == 38
assert {"kotun_entry_10_r1", "kotun_entry_16_r1", "kotun_entry_17_r1",
        "kotun_light_nkz", "kotun_light_nkz_emergency"} <= ents.keys()
props = list(bsp.ents.by_class['prop_dynamic_override'])
print('Моделей HL2:', len(props), flush=True)
assert len(props) > 400 and all(e['model'].startswith('models/props_') for e in props)
sky = [e for e in props if e['targetname'] == 'kotun_horizon']
assert len(sky) >= 200 and all(0 < float(e['modelscale']) < .2 for e in sky)
assert all(f.compress_type == 0 for f in bsp.pakfile.infolist()) and bsp.pakfile.testzip() is None
contents = {name.casefold() for name in bsp.pakfile.namelist()}
material_dir = Path(__file__).resolve().parents[1] / "materials"
if not material_dir.is_dir():
    material_dir = material_dir.parent / "garrysmod" / "materials"
paths = [*(material_dir / "wagtail_kotun").iterdir(), *(material_dir / "skybox").glob("wagtail_kotun*")]
assert {"materials/" + path.relative_to(material_dir).as_posix().casefold() for path in paths} <= contents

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
for e in bsp.ents.entities:
    if e['classname'].startswith('info_player_') or e['targetname'].startswith(
        ('kotun_service_', 'kotun_registry_', 'kotun_winter_', 'kotun_camera_')
    ):
        if embedded(Vec.from_str(e['origin'])+Vec(0,0,2)):
            raise AssertionError(('Маркер внутри препятствия', e['targetname'] or e['origin']))

samples=0
route_errors=[]
unsupported=[]
for (road,xy,offsets,transverse,_,span),(_,_,deck) in zip(routes,road_surfaces(routes,ground)):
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
print('roads', samples,'blocked',len(route_errors),route_errors[:22], 'unsupported', len(unsupported),unsupported[:12],flush=True)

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
