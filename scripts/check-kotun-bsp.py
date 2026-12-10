#!/usr/bin/env python3
"""Проверяет BSP по данным сборки, включая коллизии и привязки."""
from collections import Counter
from pathlib import Path
from sys import argv
from struct import iter_unpack, unpack_from
import numpy as np
import runpy

from srctools import Vec
from srctools.bsp import BSP, BSP_LUMPS as L, BrushContents as C, VisLeaf
from kotun_layout import LOTS
from kotun_structures import FACADES, building_frame, road_surfaces, stairwell

m = runpy.run_path(str(Path(__file__).with_name('build-kotun-terrain.py')))
routes = m['road_layout']()
x, y, z, blend = m['mesh'](routes)


def ground(a, b):
    return m['sample_mesh'](z, *m['draft'](a, b))


if len(argv) != 2:
    raise SystemExit("Использование: python scripts/check-kotun-bsp.py путь/к/карте.bsp")
bsp = BSP(argv[1])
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
assert counts['entry'] == 42
assert sum(name.startswith('kotun_camera_') for name in ents) == 17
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

for u,v in ((850,320),(531,868),(1405,774),(685,686)):
    assert leaf(Vec(*m['world'](u,v),-270)).contents&C.WATER
stairs = []
stair_points = 0
for lot in LOTS:
    if lot.floors<2:
        continue
    center,tangent,w,d=building_frame(lot,(m['DRAFT_WIDTH'],m['DRAFT_HEIGHT']),m['world'])
    normal=np.array([-tangent[1],tangent[0]])
    story=FACADES[lot.kind][3]
    left,right,landing,front,back=stairwell(w,d,story,lot.id in ('05','10','16'))
    rim_x,rim_y=np.meshgrid(np.linspace(-w+6,w-6,9),np.linspace(-d+6,d-6,7))
    footprint=center+rim_x[...,None]*tangent+rim_y[...,None]*normal
    floor=max(ground(*(center-normal*(d+12))),ground(footprint[...,0],footprint[...,1]).max())+8
    for i in range(lot.floors-1):
        half=story/2
        steps=max(6,int(np.ceil(half/9)))
        stride=(right-left)/steps
        for flight in (0,1):
            v=front+(back-front)*(.75 if flight else .25)
            for s in range(steps):
                u=right-(s+.5)*stride if flight else left+(s+.5)*stride
                h=floor+i*story+flight*half+(s+1)*half/steps
                xy=center+u*tangent+v*normal
                stair_points += 1
                if embedded(Vec(*xy, h + 68)):
                    stairs.append((lot.id, i, flight, s))
        for fraction in (.25,.75):
            xy=center+(right+28)*tangent+(front+(back-front)*fraction)*normal
            stair_points += 1
            if embedded(Vec(*xy, floor + i * story + half + 68)):
                stairs.append((lot.id, i, 'landing', fraction))
print('Лестницы:', stair_points, 'точек, препятствий:', len(stairs), stairs[:30], flush=True)
assert not route_errors and not unsupported and not stairs
