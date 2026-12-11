"""Deterministic OFFLINE model of the agent-2 flame turret pulse.

It mirrors the geometry and event accounting of TV_TurretFlamePulse in
drafts/turret_draft.j. It does NOT model the Warcraft III engine: no collision
size, no armor application, no timers/threads, no op-limit, no handle reuse,
no damage-event side effects (shields, procs, killing blows). Results are
offline observations, not in-game measurements.
"""
from dataclasses import dataclass
import math

RANGE = 450.0
RANGE2 = RANGE * RANGE
CONE_COS2 = 0.75            # dot^2 >= 0.75 * dist2 * len2  ->  +/-30 degrees
MIN_HP = 0.405
CENTER2 = 0.01
CORRELATION = 2.0           # seconds an attack target stays the aim direction


@dataclass
class Unit:
    uid: str
    x: float
    y: float
    owner: int
    hp: float = 10000.0
    dead: bool = False
    type_id: str = "tvDT"


@dataclass(frozen=True)
class DamageEvent:
    source: str
    target: str
    raw: float
    time: float
    kind: str               # "pulse" (scripted) or "native" (engine attack)


def flame_raw(rank: int, agility: int) -> float:
    return 55.0 + 5.0 * (rank - 1) + 0.10 * agility


def cone_contains(tx, ty, dx, dy, len2, u) -> bool:
    x, y = u.x - tx, u.y - ty
    dist2 = x * x + y * y
    dot = x * dx + y * dy
    return dist2 <= RANGE2 and (
        dist2 < CENTER2 or (dot > 0.0 and dot * dot >= CONE_COS2 * dist2 * len2)
    )


def aim_vector(turret, primary, facing_deg):
    dx, dy = primary.x - turret[0], primary.y - turret[1]
    len2 = dx * dx + dy * dy
    if len2 < CENTER2:
        a = math.radians(facing_deg)
        return math.cos(a), math.sin(a), 1.0
    return dx, dy, len2


class FlameTurret:
    """One flame turret instance; each pulse() returns its damage events."""

    def __init__(self, x, y, owner, rank, agility, facing_deg=0.0):
        self.pos = (x, y)
        self.owner = owner
        self.rank = rank
        self.agility = agility
        self.facing = facing_deg
        self.alive = True
        self.hero_alive = True
        self.pulse_count = 0

    @property
    def raw(self):
        return flame_raw(self.rank, self.agility)

    def _valid_primary(self, primary, time, last_attack_time):
        return (
            primary is not None
            and not primary.dead
            and primary.hp > MIN_HP
            and primary.type_id != ""
            and (time - last_attack_time) <= CORRELATION
        )

    def pulse(self, units, primary, time, last_attack_time):
        """Exactly one event per valid target. Primary is hit even beyond RANGE."""
        self.pulse_count += 1
        if not self.alive or not self.hero_alive:
            return []
        if not self._valid_primary(primary, time, last_attack_time):
            return []
        dx, dy, len2 = aim_vector(self.pos, primary, self.facing)
        events = [DamageEvent("turret", primary.uid, self.raw, time, "pulse")]
        seen = {primary.uid}
        for u in units:
            if u.uid in seen:                 # a group holds each unit once
                continue
            seen.add(u.uid)
            if u.owner == self.owner or u.dead or u.hp <= MIN_HP:
                continue
            if cone_contains(self.pos[0], self.pos[1], dx, dy, len2, u):
                events.append(DamageEvent("turret", u.uid, self.raw, time, "pulse"))
        return events

    def legacy_pulse(self, units, primary, time):
        """The pre-patch behaviour, kept only to demonstrate the reported bug:
        native attack (base 1) + scripted (raw - 1) on the primary = 2 events.
        """
        if not self._valid_primary(primary, time, time):
            return []
        dx, dy, len2 = aim_vector(self.pos, primary, self.facing)
        events = [
            DamageEvent("turret", primary.uid, 1.0, time, "native"),
            DamageEvent("turret", primary.uid, self.raw - 1.0, time, "pulse"),
        ]
        seen = {primary.uid}
        for u in units:
            if u.uid in seen or u.owner == self.owner or u.dead or u.hp <= MIN_HP:
                continue
            seen.add(u.uid)
            if cone_contains(self.pos[0], self.pos[1], dx, dy, len2, u):
                events.append(DamageEvent("turret", u.uid, self.raw, time, "pulse"))
        return events


def after_armor(raw, armor, attack_type_multiplier=1.0):
    """Separate step: Warcraft III armor reduction, NOT part of the event count."""
    reduction = (armor * 0.06) / (1.0 + armor * 0.06) if armor >= 0 else 0.0
    return raw * attack_type_multiplier * (1.0 - reduction)
