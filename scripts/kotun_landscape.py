"""Контуры берега, высот и зимней дорожной отделки."""
import numpy as np


def hill_relief(u, v, hill, ridge, footprint, smoothstep):
    shapes = (
        ((1019, 352), (83, 106), -28, 48, hill),
        ((1123, 283), (72, 131), 22, 38, hill),
        ((1018, 217), (64, 87), -20, 32, hill),
        ((1120, 353), (53, 117), -43, -39, hill),
        ((1118, 844), (203, 61), 9, 32, ridge),
        ((951, 852), (128, 48), 14, -25, ridge),
    )
    relief = np.zeros(np.broadcast_shapes(np.shape(u), np.shape(v)))
    for center, radii, angle, rise, anchor in shapes:
        distance = np.hypot(u - anchor[0], v - anchor[1])
        relief += rise * footprint(u, v, center, radii, angle) * smoothstep(13, 37, distance)
    return relief


# Углы террасной тропы привязаны к рельефу и обходят вершину по склону.
HILL_TRAIL = ((900, 545), (955, 480), (960, 470), (970, 465), (970, 445), (975, 445),
              (975, 415), (985, 420), (985, 410), (1000, 415), (995, 390), (1005, 395),
              (1005, 340), (1025, 300), (1055, 280), (1059, 278))


def segment_distances(x, y, points):
    """Расстояние от точек сетки до полилинии с заданными координатами XY."""
    best = np.full(np.broadcast_shapes(np.shape(x), np.shape(y)), np.inf)
    for first, last in zip(points, points[1:]):
        v = last - first
        ox, oy = x - first[0], y - first[1]
        t = np.clip((ox * v[0] + oy * v[1]) / (v @ v), 0, 1)
        np.minimum(best, (ox - t * v[0]) ** 2 + (oy - t * v[1]) ** 2, out=best)
    return np.sqrt(best)


def outside_convex(polygon, cutter):
    """Разность двух выпуклых плоских контуров, разбитая на выпуклые куски."""
    for first, last in zip(cutter, np.roll(cutter, -1, axis=0)):
        if len(polygon) < 3:
            return
        axis = last - first
        values = (polygon - first) @ (-axis[1], axis[0])
        if np.all(values >= -1.e-6):
            continue
        if np.all(values <= 1.e-6):
            yield polygon
            return
        outside, inside = [], []
        for i, current in enumerate(polygon):
            j = (i + 1) % len(polygon)
            level, following = values[i], values[j]
            if level <= 1.e-6:
                outside.append(current)
            if level >= -1.e-6:
                inside.append(current)
            if level * following < -1.e-12:
                cross = current + (polygon[j] - current) * (level / (level - following))
                outside.append(cross)
                inside.append(cross)
        if len(outside) >= 3:
            yield np.array(outside)
        polygon = np.array(inside)


def shore_sections(branches, world, ground, water_z, road_segments):
    """Узкие ломаные поля наледи на кромке Z воды, с разрывами у мостов."""
    for branch in branches:
        points = np.array([world(*point) for point in branch])
        for index, (first, last) in enumerate(zip(points, points[1:])):
            if index % 3 == 2:
                continue
            length = np.linalg.norm(last - first)
            tangent = (last - first) / length
            across = np.array([-tangent[1], tangent[0]])
            for side in (-1, 1):
                samples = np.linspace(first * .85 + last * .15, first * .16 + last * .84, 5)
                direction = across * side
                low, high = np.zeros(len(samples)), np.full(len(samples), 875.)
                for _ in range(13):
                    mid = (low + high) / 2
                    z = ground(*(samples + mid[:, None] * direction).T)
                    dry = z > water_z + 1
                    high, low = np.where(dry, mid, high), np.where(dry, low, mid)
                points_at_edge = samples + high[:, None] * direction
                if np.any(high >= 872):
                    continue
                avoid = min(np.min(segment_distances(*points_at_edge.T, path)) - width / 2
                            for path, width in road_segments)
                if avoid < 120:
                    continue
                inner = points_at_edge - np.array([5, 23, 38, 21, 4])[:, None] * direction
                outer = points_at_edge + np.array([4, 9, 12, 8, 3])[:, None] * direction
                yield inner, outer
