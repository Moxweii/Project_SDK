"""Отметки чистых полов, плиты и одинаковые подступенки Котуни."""
from dataclasses import dataclass
from math import ceil


@dataclass(frozen=True)
class Storeys:
    ground_floor: float
    rise: int
    slab: int
    count: int

    def floor(self, level):
        return level * self.rise

    def ceiling(self, level):
        return self.floor(level + 1) - self.slab

    def world_floor(self, level):
        return self.ground_floor + self.floor(level)

    def flight(self, level):
        steps = ceil(self.rise / 14)
        riser = self.rise / (2 * steps)
        return self.floor(level), steps, riser
