"""Планировки учреждений, завода и столовой по паспортам НИР-78."""
from dataclasses import dataclass

from kotun_interiors import washroom
from kotun_props import BED, BENCH, C17, CABINET, CHAIR, CRATE, LOCKERS, TABLE


DEPARTMENT_SIGNS = {
    "gik_front": "ПРИЁМНАЯ ГИК", "gik_orders": "ПОСТАНОВЛЕНИЯ", "gik_office": "КАНЦЕЛЯРИЯ",
    "gik_comdt": "КОМЕНДАНТ", "gik_records": "СВОДКИ", "gik_chair": "ПРЕДСЕДАТЕЛЬ",
    "gik_council": "ЗАЛ ЗАСЕДАНИЙ", "gik_reports": "ОТЧЁТЫ", "gik_archive": "АРХИВ ГИК",
    "kvd_complaints": "ПРИЁМ ОБРАЩЕНИЙ", "kvd_duty": "ДЕЖУРНАЯ ЧАСТЬ", "kvd_watch": "СВЯЗЬ",
    "kvd_archive": "ДЕЛОПРОИЗВОДСТВО", "kvd_brief": "СОВЕЩАНИЯ", "kvd_head": "КОМИССАР",
    "kvd_planning": "ОТДЕЛ УЧЁТА", "kvd_dispatch": "СВОДКИ МС · БСМС · КПГБ · СЧОП",
    "nkz_reception": "РЕГИСТРАТУРА", "nkz_exam": "ОСМОТР",
    "nkz_dressing": "ПЕРЕВЯЗОЧНАЯ", "nkz_emergency": "НЕОТЛОЖНЫЙ ПРИЁМ",
    "nkz_diagnostics": "ДИАГНОСТИКА", "nkz_ward": "МАЛЫЙ СТАЦИОНАР",
    "nkz_staff": "ПОСТ МЕДПЕРСОНАЛА",
    "factory_intake": "ПРИЁМКА", "factory_tools": "ИНСТРУМЕНТАЛЬНАЯ", "factory_foreman": "МАСТЕР",
    "factory_stock": "ГОТОВАЯ ПРОДУКЦИЯ", "canteen_meals": "РАЗДАЧА", "canteen_wash": "МОЕЧНАЯ",
    "canteen_store": "КЛАДОВАЯ",
    "kpgb_register": "РЕГИСТРАЦИЯ МАТЕРИАЛОВ", "kpgb_office": "РАБОЧИЙ КАБИНЕТ",
    "kpgb_talk": "КОМНАТА БЕСЕД", "kpgb_head": "ПРЕДСЕДАТЕЛЬ",
    "kpgb_review": "РАССМОТРЕНИЕ МАТЕРИАЛОВ", "kpgb_archive": "АРХИВ ДЕЛ",
    "station_box": "КАССА", "station_board": "РАСПИСАНИЕ РЕЙСОВ",
    "station_staff": "ДЕЖУРНЫЙ ПО СТАНЦИИ", "station_hold": "БАГАЖ",
    "gsr_board": "НКТ · НКЗ · ОРС · ГПХ", "gsr_meeting": "ПЕРЕГОВОРНАЯ",
    "gsr_reports": "СВОДКИ ВЕДОМСТВ",
}


@dataclass(frozen=True)
class Room:
    key: str
    left: float
    right: float
    use: str

    @property
    def center(self):
        return (self.left + self.right) / 2


def public_rooms(lot, w, level):
    wall = w - 14
    if lot == "10":
        if not level:
            return (Room("gik_front", -wall, -527, "desk"), Room("gik_office", -527, -185, "files"),
                    Room("gik_comdt", 184, 580, "desk"), Room("gik_records", 580, wall, "files"))
        return (Room("gik_council", -wall, -185, "assembly"), Room("gik_chair", 184, 475, "desk"),
                Room("gik_reports", 475, 727, "desk"), Room("gik_archive", 727, wall, "files"))
    if not level:
        return (Room("kvd_complaints", -wall, -692, "desk"), Room("kvd_duty", -692, -280, "dispatch"),
                Room("kvd_watch", 158, 565, "dispatch"), Room("kvd_archive", 565, wall, "files"))
    return (Room("kvd_brief", -wall, -548, "meeting"), Room("kvd_planning", -548, -280, "files"),
            Room("kvd_head", 158, 550, "desk"), Room("kvd_archive", 550, wall, "files"))


def counter(box, left, right, v, z, *, finish="wood"):
    box(left, v - 13, right, v + 13, z, z + 36, finish)
    box(left - 2, v - 15, right + 2, v + 15, z + 36, z + 40, "terrazzo")


def meeting(furnish, u, v, id, seats):
    for column in range(seats // 4):
        x = u + (column - (seats // 4 - 1) / 2) * 112
        furnish(TABLE, x, v, 0, f"{id}_table{column}")
        for i, (dx, dy, yaw) in enumerate(((-23, -42, 90), (23, -42, 90),
                                          (-23, 42, -90), (23, 42, -90)), 1):
            furnish(CHAIR, x + dx, v + dy, yaw, f"{id}_seat{column}_{i}")


def side_rooms(box, partition, label, furnish, lamp, sample, rooms, v, d, z, paint, tint):
    borders = {edge for room in rooms for edge in (room.left, room.right)}
    for edge in sorted(borders):
        partition("y", edge, v + 3, d - 14, (), paint)
    for room in rooms:
        u = room.center
        width = 64 if room.use in ("examination", "ward") else 48
        opening = u - 103 if room.use == "assembly" else u
        partition("x", v, room.left, room.right, ((opening, width, 0, 90, room.key),), paint)
        sign_u = min(room.right - 54, opening + width / 2 + 57)
        label(sign_u, v - 3, 73, room.key, 100)
        lamp(u, v + 104, room.key, tint)
        for suffix, depth in (("approach", v - 45), ("door", v), ("inside", v + 38)):
            sample(room.key + "_" + suffix, opening, depth)

        if room.use in ("assembly", "meeting"):
            meeting(furnish, u + 20, v + 157, room.key, 12 if room.use == "assembly" else 8)
        elif room.use == "dispatch":
            counter(box, u - 72, u + 72, d - 96, z, finish="frame")
            furnish(CHAIR, u - 41, d - 53, -90, room.key + "_chair1")
            furnish(CHAIR, u + 41, d - 53, -90, room.key + "_chair2")
            furnish(LOCKERS, room.left + 42, d - 60, 90, room.key + "_files")
        elif room.use == "files":
            for index in range(3):
                furnish(CABINET, room.left + 38, v + 70 + 57 * index, 90, f"{room.key}_case{index}")
            furnish(TABLE, u + 46, d - 62, 0, room.key + "_table")
            furnish(CHAIR, u + 43, d - 108, 90, room.key + "_chair")
        elif room.use == "ward":
            for index, depth in enumerate((v + 89, d - 91), 1):
                for side, sign in enumerate((-1, 1), 1):
                    furnish(BED, u + sign * (room.right - room.left) * .32, depth,
                            90, f"{room.key}_bed{index}_{side}")
            furnish(CABINET, u - 52, d - 31, 0, room.key + "_linen")
        elif room.use == "examination":
            furnish(BED, room.right - 58, d - 105, 90, room.key + "_bed")
            furnish(CABINET, room.left + 36, d - 67, 90, room.key + "_cabinet")
            # Умывальник на стойке оставляет центральный проезд свободным.
            basin = room.left + 57
            box(basin - 9, v + 126, basin + 9, v + 143, z, z + 34, "enamel")
            box(basin - 18, v + 119, basin + 18, v + 149, z + 34, z + 40, "enamel")
        elif room.use == "wash":
            washroom(box, room.left + 39, d - 39, z)
        else:
            furnish(TABLE, u + 54, d - 63, 0, room.key + "_table")
            furnish(CHAIR, u + 54, d - 108, 90, room.key + "_chair")
            furnish(BENCH, room.left + 54, v + 82, 90, room.key + "_bench")


def administration(lot, box, partition, label, furnish, lamp, sample, w, d, z, level):
    cold = lot == "16"
    paint = "paint_kvd" if cold else "paint_office"
    tint = "211 222 230 172" if cold else "237 219 191 174"
    groups = public_rooms(lot, w, level)
    side_rooms(box, partition, label, furnish, lamp, sample, groups, 27, d, z, paint, tint)
    for index, x in enumerate((-w * .68, -w * .36, 0, w * .36, w * .68), 1):
        lamp(x, -47, f"hall{index}", tint)
        sample(f"hall{index}", x, -47)
    if level:
        sample("stairs_exit", -257 if cold else -157, d - 51)
        return
    plaque = "kvd_dispatch" if cold else "gik_orders"
    u = -338 if cold else -384
    label(u, -d + 133, 67, plaque, 160)
    box(u - 86, -d + 133, u + 86, -d + 138, z + 49, z + 95, "frame" if cold else "wood")
    for x in (u - 74, u + 74):
        box(x, -d + 135, x + 5, -d + 141, z, z + 51, "frame")
    for i, x in enumerate((-w + 117, w - 117), 1):
        furnish(BENCH, x, -d + 52, 0, f"waiting{i}")
    sample("vestibule", 0, -d + 45)
    sample("rear_service", 0 if cold else 126, d - 29)


def clinic(box, partition, label, furnish, lamp, sample, w, d, z, level):
    wall = w - 14
    if not level:
        rooms = (Room("nkz_exam", -344, -73, "examination"),
                 Room("nkz_dressing", 76, 351, "examination"),
                 Room("nkz_emergency", 351, wall, "examination"))
    else:
        rooms = (Room("nkz_staff", -344, -69, "desk"),
                 Room("nkz_diagnostics", 76, 296, "examination"),
                 Room("nkz_ward", 296, wall, "ward"))
    side_rooms(box, partition, label, furnish, lamp, sample, rooms, 30, d, z,
               "paint_clinic", "225 237 232 184")
    for i, u in enumerate((-w * .76, -w * .36, 0, w * .36, w * .76), 1):
        lamp(u, -62, f"hall{i}", "223 234 230 181")
        sample(f"hall{i}", u, -48)
    # Центральная линия от главного входа к служебному выходу остаётся свободной.
    for i, v in enumerate((-d + 78, -d + 151, -d + 224, -d + 297, 0, 80, 175, 270, d - 34), 1):
        sample(f"stretcher{i}", 0, v)
    if level:
        furnish(LOCKERS, -w + 49, -105, 90, "medical_stock")
        return
    counter(box, -344, -162, -d + 124, z, finish="paint_clinic")
    furnish(CHAIR, -275, -d + 82, 90, "reception_chair")
    label(-250, -d + 108, 40, "nkz_reception", 148, 14)
    for index, u in enumerate((237, 358, 479), 1):
        furnish(BENCH, u, -d + 68, 0, f"waiting{index}")
    for index, at in enumerate((-d + 70, d - 86), 1):
        lamp(0, at, f"emergency{index}", "123 177 169 91")


def factory(box, partition, label, furnish, lamp, sample, w, d, z, level):
    wall = w - 14
    side_rooms(box, partition, label, furnish, lamp, sample,
               (Room("factory_tools", 165, 383, "files"), Room("factory_foreman", 383, wall, "desk")),
               29, d, z, "paint_office", "232 222 199 188")
    for i, u in enumerate((-340, -125, 63), 1):
        box(u - 37, 91, u + 37, 142, z, z + 34, "metal")
        box(u - 35, 91, u + 35, 140, z + 34, z + 39, "wood")
        box(u - 25, 117, u + 10, 140, z + 39, z + 58, "paint_office")
        lamp(u, 66, f"bench{i}", "230 232 217 238")
    for i, u in enumerate((-w + 71, -w + 141, -w + 211), 1):
        furnish(CRATE, u, d - 48, 0, f"finished_crate{i}")
    label(-w + 160, d - 15, 70, "factory_stock", 170)
    for i, u in enumerate((-w + 112, -273, 0, 291, w - 95), 1):
        lamp(u, -111, f"hall{i}", "223 227 215 204")
        sample(f"aisle{i}", u, -82)
    for v in (-125, -23):
        box(-w + 30, v, w - 32, v + 3, z, z + .24, "safety")
    sample("loading", -w + 85, -d + 66)
    sample("worker_entry", w - 85, -d + 55)
    sample("delivery", 0, d - 28)
    counter(box, -w + 32, -w + 158, 25, z, finish="frame")
    label(-w + 95, 10, 41, "factory_intake", 94, 13)


def canteen(box, partition, label, furnish, lamp, sample, w, d, z, level):
    wall = w - 14
    partition("y", 223, -d + 14, d - 14,
              ((-76, 108, 39, 57, None), (64, 56, 0, 89, "canteen_kitchen")), "paint_home")
    for id, at in (("canteen_wash", 62), ("canteen_store", 146)):
        partition("x", at, 226, wall, ((351, 54, 0, 88, id),), "paint_clinic")
    label(351, 59, 92, "canteen_wash", 104)
    label(351, 143, 92, "canteen_store", 104)
    box(211, -134, 244, -18, z + 37, z + 41, "enamel")
    label(142, -d + 134, 78, "canteen_meals", 102)
    box(88, -d + 134, 196, -d + 138, z + 59, z + 99, "paint_home")
    for x in (95, 184):
        box(x, -d + 135, x + 4, -d + 142, z, z + 62, "wood")
    for col, u in enumerate((-w * .74, -w * .34), 1):
        for row, v in enumerate((-d * .55, d * .48), 1):
            id = f"hall{col}{row}"
            furnish(TABLE, u, v, 0, id + "_table")
            for i, (dx, dy, yaw) in enumerate(((-57, 0, 0), (57, 0, 180), (0, -47, 90), (0, 47, -90)), 1):
                furnish(CHAIR, u + dx, v + dy, yaw, f"{id}_seat{i}")
            lamp(u, v, id, "243 198 139 185")
    for i, (u, v, id) in enumerate(((w - 53, -d + 57, "stove"), (w - 56, 126, "fridge"),
                                    (w - 62, d - 39, "provisions")), 1):
        furnish((C17 + "furniturestove001a.mdl", C17 + "furniturefridge001a.mdl", CRATE)[i - 1], u, v, 90, id)
    furnish(TABLE, 350, -88, 0, "preparation")
    furnish(TABLE, w - 47, 107, 90, "dishes")
    box(415, 79, 467, 101, z + 30, z + 38, "enamel")
    box(435, 87, 445, 96, z, z + 30, "metal")
    for i, v in enumerate((-163, -41, 103, 189), 1):
        lamp(348, v, f"staff{i}", "222 228 218 188")
    for i, (u, v) in enumerate(((0, -d + 58), (0, -52), (0, 64), (0, 177),
                                (181, -64), (223, 64), (275, 84), (351, 62), (351, 146)), 1):
        sample(f"circulation{i}", u, v)


def notice_board(box, label, u, v, z, id, width, material):
    left = u - width / 2
    box(left - 4, v, left + width + 4, v + 4, z + 52, z + 102, material)
    for x in (left + 6, left + width - 10):
        box(x, v + 2, x + 5, v + 8, z, z + 54, material)
    label(u, v, 80, id, width)


def committee(box, partition, label, furnish, lamp, sample, w, d, z, level):
    wall = w - 14
    layouts = ((Room("kpgb_register", -496, -168, "desk"), Room("kpgb_office", -168, 188, "desk"),
                Room("kpgb_talk", 188, 553, "meeting"), Room("wc", 553, wall, "wash")),
               (Room("kpgb_head", -496, -168, "desk"), Room("kpgb_review", -168, 311, "meeting"),
                Room("kpgb_archive", 311, wall, "files")))
    side_rooms(box, partition, label, furnish, lamp, sample, layouts[level], 15, d, z,
               "paint_kvd", "217 225 229 166")
    for index, u in enumerate((-w + 95, -w * .42, 0, w * .42, w - 92), 1):
        lamp(u, -63, f"hall{index}", "216 224 227 165")
        sample(f"hall{index}", u, -45)
    if not level:
        furnish(BENCH, -w + 155, -d + 40, 0, "visitor_bench")
        furnish(LOCKERS, 497, -d + 45, 0, "intake_lockers")
        sample("vestibule", -214, -d + 54)


def station(box, partition, label, furnish, lamp, sample, w, d, z, level):
    wall = w - 14
    side_rooms(box, partition, label, furnish, lamp, sample,
               (Room("station_staff", -wall, -403, "desk"), Room("station_hold", 395, wall, "files")),
               112, d, z, "paint_office", "238 223 200 203")
    counter(box, 243, 470, -d + 141, z)
    label(354, -d + 156, 40, "station_box", 116)
    furnish(CHAIR, 322, -d + 96, 90, "ticket_chair")
    notice_board(box, label, -493, -d + 166, z, "station_board", 157, "wood")
    for col, u in enumerate((-319, -169), 1):
        for row, v in enumerate((-113, 48, 204), 1):
            furnish(BENCH, u, v, 90, f"waiting{col}_{row}")
    for i, (u, v) in enumerate(((0, -235), (-259, -109), (-222, 164), (220, -136), (217, 183), (0, 318)), 1):
        lamp(u, v, f"hall{i}", "237 226 198 205")
    for i, v in enumerate((-d + 58, -198, -38, 118, 258, d - 27), 1):
        sample(f"platforms{i}", 0, v)
    sample("tickets", 354, -d + 190)


def workers_union(box, partition, label, furnish, lamp, sample, w, d, z, level):
    if level:
        side_rooms(box, partition, label, furnish, lamp, sample,
                   (Room("gsr_meeting", 20, w - 14, "meeting"),),
                   58, d, z, "paint_office", "237 220 189 185")
        furnish(TABLE, 170, -216, 0, "reports_desk")
        furnish(CHAIR, 169, -171, -90, "reports_chair")
        furnish(CABINET, 246, -106, 90, "reports_cabinet")
    else:
        side_rooms(box, partition, label, furnish, lamp, sample,
                   (Room("gsr_reports", 19, w - 14, "files"),),
                   168, d, z, "paint_office", "234 218 188 185")
        counter(box, 113, 273, -d + 122, z)
        furnish(CHAIR, 195, -d + 80, 90, "requests_chair")
        notice_board(box, label, -176, -d + 135, z, "gsr_board", 142, "wood")
        for index, (u, v) in enumerate(((130, -120), (249, -120), (130, 52), (249, 52)), 1):
            furnish(TABLE, u, v, 0, f"service_{index}")
            furnish(CHAIR, u, v - 46, 90, f"service_chair{index}")
    for i, v in enumerate((-d + 82, -147, 11, 124), 1):
        lamp(0, v, f"public{i}", "230 215 188 182")
        sample(f"public{i}", 0, v)


DEPARTMENT_PLANS = {
    "09": committee,
    "10": lambda *args: administration("10", *args),
    "16": lambda *args: administration("16", *args),
    "17": clinic,
    "13": station,
    "18": workers_union,
    "22": factory,
    "23": canteen,
}
