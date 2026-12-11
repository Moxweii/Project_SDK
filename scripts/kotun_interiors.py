"""Планы и отделка двух эталонных зданий НИР-78."""
from dataclasses import dataclass

from kotun_props import BED, BENCH, C17, CABINET, CHAIR, CRATE, LOCKERS, TABLE


REFERENCE_LOTS = {"05", "04a"}
HOME_PATHS = (((515.1, 179.4), (541.85, 179.4)),
              ((515.1, 214.4), (541.85, 214.4)),
              ((544, 177.25), (544, 251.9)))
ROOM_SIGNS = {
    "nkt_jobs": "ВЫДАЧА НАПРАВЛЕНИЙ", "nkt_shift": "ГРАФИК СМЕН", "nkt_inspect": "ИНСПЕКТОР",
    "nkt_help": "ПРИЁМНАЯ", "nkt_talk": "СОБЕСЕДОВАНИЯ", "wc": "САНУЗЕЛ",
    "nkt_head": "НАЧАЛЬНИК", "nkt_staff": "ОТДЕЛ КАДРОВ", "nkt_archive": "АРХИВ",
    "nkt_records": "УЧЁТ СМЕН", "house1": "ПЕРВЫЙ · ПОДЪЕЗД 1", "house2": "ПОДЪЕЗД 2",
    "houses_board": "ОБЪЯВЛЕНИЯ", "house_hold": "СЛУЖЕБНОЕ ПОМЕЩЕНИЕ",
}


@dataclass(frozen=True)
class Room:
    id: str
    left: float
    right: float
    use: str

    @property
    def center(self):
        return (self.left + self.right) / 2


def office_rooms(w, level):
    # У глухого западного торца остаётся закрытая полоса, где контуры №05 и №07 сближаются.
    left = -w + 152
    if level == 0:
        return (Room("nkt_jobs", left, -728, "counter"),
                Room("nkt_inspect", -728, -350, "desk"), Room("wc", -350, -182, "wash"),
                Room("nkt_help", 182, 683, "desk"), Room("nkt_talk", 683, w - 14, "meeting"))
    return (Room("nkt_head", left, -650, "desk"), Room("nkt_staff", -650, -182, "staff"),
            Room("nkt_archive", 182, 683, "archive"), Room("nkt_records", 683, w - 14, "staff"))


def floor_patches(lot_id, w, d):
    if lot_id == "05":
        return ((-w + 14, -d + 14, w - 14, -93, "lino"),
                (-w + 14, 26, -182, d - 14, "lino"), (182, 26, w - 14, d - 14, "lino"))
    if lot_id == "04a":
        a = -w + 14
        return ((a, -d + 14, a + 196, -113, "lino"),
                (a, -110, a + 84, 49, "tile"), (a, 55, a + 196, d - 14, "wood"))
    return ()


def render_office(box, partition, label, furnish, lamp, sample, w, d, z, level):
    partition("y", -w + 148, -d + 14, d - 14, (), "paint_office")
    for room in office_rooms(w, level):
        u, tail = room.center, d - 50
        access = (u, "room_" + room.id)
        if room.use == "counter":
            # Три окна с общей прилавочной линией и отдельным входом сотрудников.
            windows = [(room.left + 32 + i * 53, 42, 37, 47, None) for i in range(3)]
            gates = (*windows, (room.right - 37, 44, 0, 87, access[1]))
            box(room.left + 14, 16, room.right - 64, 40, z + 36, z + 40, "wood")
            for i, window in enumerate(windows, 1):
                furnish(CHAIR, window[0], 64, 90, f"counter_chair{i}")
            furnish(CABINET, room.left + 73, tail, 180, "directions_cabinet")
            label(u - 40, 17, 97, "nkt_jobs", 159)
            sample("directions", room.right - 37, -33)
        else:
            gates = ((u, 44, 0, 87, access[1]),)
            sign_width = 56 if room.use == "wash" else 107
            label(u + 28 + sign_width / 2, 17, 74, room.id, sign_width)
            sample(room.id + "_hall", u, -32)
            sample(room.id + "_door", u, 23)
            sample(room.id + "_room", u, 61)
            if room.use == "wash":
                washroom(box, room.left + 30, tail, z)
            elif room.use == "archive":
                for i, v in enumerate((58, 122, 184), 1):
                    furnish(CABINET, room.left + 43, v, 90, f"archive_case{i}")
                    furnish(CABINET, room.right - 53, v, 90, f"archive_right{i}")
                furnish(TABLE, u + 70, tail, 0, "archive_desk")
                furnish(CHAIR, u + 70, tail - 50, 180, "archive_chair")
            else:
                # Перед дверью и между рабочими местами оставлена центральная полоса.
                for i, x in enumerate((u + 88,) if room.use == "desk" else (u - 81, u + 81), 1):
                    furnish(TABLE, x, tail, 0, f"{room.id}_desk{i}")
                    furnish(CHAIR, x, tail - 49, 180, f"{room.id}_chair{i}")
                furnish(LOCKERS, room.left + 42, 116, 90, room.id + "_files")
                if room.use in ("desk", "meeting"):
                    furnish(BENCH, room.right - 42, 90, 90, room.id + "_bench")
        partition("x", 20, room.left, room.right, gates, "paint_office")
        if room.left != -w + 152:
            partition("y", room.left + 3, 26, d - 14, (), "paint_office")
        if room.right in (-182, w - 14):
            partition("y", room.right - 3, 26, d - 14, (), "paint_office")
        lamp(u, 107, "workroom_" + room.id, "232 222 202 174")
    for i, u in enumerate((-w * .72, -w * .30, w * .30, w * .72), 1):
        lamp(u, -63, f"corridor{i}", "221 224 220 166")
        sample(f"corridor{i}", u, -38)
    if level == 0:
        for i, u in enumerate((-w + 208, -w + 315, -w + 421), 1):
            furnish(BENCH, u, -d + 46, 0, f"waiting_bench{i}")
        label(193, -d + 70, 72, "nkt_shift", 109)
        box(138, -d + 70, 248, -d + 73, z + 43, z + 94, "wood")
        for u in (144, 238):
            box(u, -d + 70, u + 4, -d + 75, z, z + 44, "wood")
        sample("vestibule", 0, -d + 48)


def washroom(box, u, v, z):
    # Керамика и окрашенные трубы собраны из геометрии, вход остаётся свободным.
    box(u - 10, v - 10, u + 10, v + 10, z, z + 15, "enamel")
    box(u - 13, v - 13, u + 13, v + 12, z + 15, z + 20, "enamel")
    box(u - 13, v + 6, u + 13, v + 15, z + 20, z + 32, "enamel")
    box(u + 25, v - 8, u + 48, v + 12, z + 31, z + 37, "enamel")
    box(u + 34, v + 2, u + 39, v + 6, z, z + 31, "enamel")


def render_home(box, partition, label, furnish, lamp, sample, w, d, z, level):
    a = -w + 14
    # Две секции. Квартира в первой секции доступна на каждом этаже.
    partition("y", 0, -d + 14, d - 14, (), "paint_home")
    apartment = a + 196
    partition("y", apartment, -d + 14, d - 14, ((-57, 44, 0, 87, "apartment"),), "paint_home")
    partition("x", -113, a, apartment, ((a + 151, 44, 0, 87, "kitchen"),), "paint_kitchen")
    partition("x", 52, a, apartment, ((a + 151, 44, 0, 87, "bedroom"),), "paint_home")
    partition("y", a + 84, -110, 49, ((-25, 44, 0, 87, "bathroom"),), "paint_home")
    # Соседние жилые помещения зарезервированы за сплошной отделанной перегородкой.
    partition("y", w - 154, -d + 14, d - 14, (), "paint_home")
    label(w - 199, 34, 72, "house_hold", 88)
    box(w - 246, 34, w - 152, 37, z + 69, z + 91, "wood")
    washroom(box, a + 15, 20, z)
    box(a + 102, -101, a + 145, -94, z + 47, z + 51, "wood")
    for i in range(3):
        u = a + 109 + i * 13
        box(u, -100, u + 2, -92, z + 47, z + 49, "metal")
    furnish(C17 + "furniturestove001a.mdl", a + 40, -d + 42, 0, "kitchen_stove")
    furnish(C17 + "furniturefridge001a.mdl", a + 36, -143, 180, "kitchen_fridge")
    furnish(TABLE, a + 137, -d + 55, 180, "kitchen_table")
    furnish(CHAIR, a + 141, -d + 99, 0, "kitchen_chair")
    furnish(BED, a + 42, 141, 90, "bed")
    furnish(C17 + "furnituredresser001a.mdl", a + 147, d - 48, 0, "dresser")
    furnish(TABLE, a + 143, 112, 90, "room_table")
    furnish(CHAIR, a + 142, 156, 0, "room_chair")
    furnish(C17 + "radiator01a.mdl", a + 62, d - 23, 0, "radiator")
    for i, (x, y, name) in enumerate(((a + 60, -d + 83, "kitchen"), (a + 40, -37, "bath"),
                                    (a + 133, 116, "bedroom"), (a + 151, -42, "hall"),
                                    (-228, -42, "entry1"), (228, -42, "entry2")), 1):
        lamp(x, y, name, "240 202 161 173" if i <= 4 else "226 211 183 167")
    if level == 0:
        for i in range(6):
            u = -343 + (i % 3) * 21
            h = z + 45 + (i // 3) * 18
            box(u, -d + 19, u + 18, -d + 29, h, h + 14, "blue")
            box(u + 3, -d + 29, u + 15, -d + 30, h + 8, h + 10, "metal")
        # Отдельная доска лицом к площадке, на продольной стенке тамбура.
        label(-134, -d + 95, 71, "houses_board", 83)
        box(-180, -d + 95, -88, -d + 99, z + 48, z + 91, "wood")
        for u in (-173, -99):
            box(u, -d + 96, u + 4, -d + 100, z, z + 49, "wood")
    for name, u, v in (("landing", -345, 178), ("approach", -347, -57), ("door", apartment, -57),
                       ("hall", a + 151, -57), ("kitchen", a + 151, -113),
                       ("bedroom", a + 151, 52), ("bathroom", a + 84, -25),
                       ("second_entry", 228, -d + 61)):
        sample(name, u, v)
