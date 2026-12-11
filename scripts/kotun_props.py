"""Штатные модели HL2 для городской обстановки и миниатюры горизонта."""

C17 = "models/props_c17/"
FOLIAGE = "models/props_foliage/"
JUNK = "models/props_junk/"
TRAIN = "models/props_trainstation/"
VEHICLES = "models/props_vehicles/"
WASTELAND = "models/props_wasteland/"

TREES = (FOLIAGE + "tree_pine04.mdl", FOLIAGE + "tree_pine05.mdl", FOLIAGE + "tree_deciduous_01a.mdl")
TABLE = C17 + "furnituretable001a.mdl"
CHAIR = C17 + "furniturechair001a.mdl"
BED = C17 + "furniturebed001a.mdl"
BENCH = TRAIN + "bench_indoor001a.mdl"
LOCKERS = C17 + "lockers001a.mdl"
CABINET = WASTELAND + "controlroom_filecabinet001a.mdl"
CRATE = JUNK + "wood_crate001a.mdl"
DRUM = C17 + "oildrum001.mdl"
OUTSIDE_BENCH = C17 + "bench01a.mdl"
LAMPPOST = C17 + "lamppost03a_off.mdl"
TRUCK = VEHICLES + "truck001a.mdl"
CONTAINER = WASTELAND + "cargo_container01.mdl"
CONTAINER_DARK = WASTELAND + "cargo_container01b.mdl"


def prop(vmf, model, origin, yaw=0, *, scale=1, collision=False, skin=0, tint="255 255 255", name=None):
    # Prop_static требует VPK при компиляции. Эти модели разрешаются самим Garry’s Mod.
    entity = vmf.create_ent(
        "prop_dynamic_override", model=model, origin=origin, angles=f"0 {yaw:g} 0",
        modelscale=f"{scale:.4f}", solid=6 if collision else 0, skin=skin,
        rendercolor=tint, disableshadows=1, disablereceiveshadows=1, disablebonefollowers=1,
    )
    if name:
        entity["targetname"] = name
    return entity


def mounted_prop(vmf, model, support, yaw, zone, level, slot, *, tabletop=None):
    # Origin в BSP задаёт опорную отметку. Lua читает реальные габариты смонтированной модели.
    stable_id = f"{zone}_f{level + 1:02d}_{slot}"
    if tabletop:
        name = f"kotun_mount_surface_{stable_id}__{zone}_f{level + 1:02d}_{tabletop}"
    else:
        name = "kotun_mount_floor_" + stable_id
    return prop(vmf, model, support, yaw, collision=tabletop is None, name=name)


# Композиции стоят у стен. Оси лестниц, проёмов и терминалов остаются свободны.
INTERIORS = {
    "office": ((TABLE, -.66, -.03, 0), (CHAIR, -.66, .16, 180), (CABINET, .87, .70, 90),
               (BENCH, .62, -.77, 0), (LOCKERS, .85, -.25, 90)),
    "police": ((TABLE, -.66, -.17, 0), (CHAIR, -.66, .04, 180), (CABINET, .87, .70, 90),
               (BENCH, .62, -.77, 0), (LOCKERS, .85, -.25, 90)),
    "archive": ((TABLE, -.66, -.03, 0), (CHAIR, -.66, .16, 180), (CABINET, .54, .62, 90),
                (BENCH, .35, -.7, 0), (LOCKERS, -.3, .72, 90)),
    "station": ((BENCH, -.66, -.47, 0), (BENCH, .66, -.47, 0), (BENCH, .7, .45, 180),
                (TABLE, .63, .73, 0), (LOCKERS, -.86, .65, 0)),
    "clinic": ((BENCH, .66, -.68, 0), (TABLE, -.66, -.12, 0), (CHAIR, -.66, .08, 180),
               (BED, .73, .58, 90), (CABINET, .86, .77, 0)),
    "home": ((BED, .64, .62, 90), (TABLE, .69, -.24, 0), (CHAIR, .69, -.45, 180),
             (LOCKERS, -.79, -.58, 0), (C17 + "furniturecouch001a.mdl", -.7, .12, 90)),
    "storage": ((CRATE, -.70, -.55, 0), (CRATE, -.76, -.28, 90), (TABLE, .79, -.10, 90),
                (LOCKERS, .80, .72, 0), (DRUM, .77, .44, 0)),
    "shop": ((TABLE, .70, .31, 0), (C17 + "cashregister01a.mdl", .70, .31, 0, "p01"),
             (LOCKERS, .72, .76, 0), (CRATE, -.77, -.50, 0), (C17 + "furniturefridge001a.mdl", -.45, .55, 90)),
}


def interior_layout(kind, lot_id):
    if lot_id == "07":
        return INTERIORS["police"]
    if lot_id == "08":
        return INTERIORS["archive"]
    if lot_id == "11" or lot_id == "14":
        return INTERIORS["shop"]
    if kind in ("pr", "wood") or lot_id.startswith("04"):
        return INTERIORS["home"]
    if kind == "station" or lot_id == "01":
        return INTERIORS["station"]
    if kind == "clinic":
        return INTERIORS["clinic"]
    if kind == "workshop":
        return INTERIORS["storage"]
    return INTERIORS["office"]
