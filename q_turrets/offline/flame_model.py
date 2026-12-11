"""Deterministic OFFLINE model of the agent-2 flame turret pulse (rev2).

Mirrors TV_TurretFlamePulse in drafts/turret_draft.j. It does NOT model the
Warcraft III engine: no collision size, no armor application, no timers/threads,
no op-limit, no handle reuse, no damage-event side effects (shields, procs,
killing blows), no callback-driven unit removal. Results are offline
observations, not in-game measurements.

PRELIMINARY constants (need owner approval, see SEMANTICS.md):
    PRIMARY_MAX_RANGE = 700.0   must match the turret's real attack range
    ATTACK_FRESHNESS  = 1.00    an attack must have happened within 1 s
    MAX_TARGETS       = 64      snapshot budget per pulse
"""
from dataclasses import dataclass
import math

RANGE = 450.0
RANGE2 = RANGE * RANGE
CONE_COS2 = 0.75            # dot^2 >= 0.75 * dist2 * len2  ->  +/-30 degrees
MIN_HP = 0.405
CENTER2 = 0.01
CORRELATION = 2.0           # legacy correlation window still stored in JASS
PRIMARY_MAX_RANGE = 700.0   # PRELIMINARY
ATTACK_FRESHNESS = 1.0      # PRELIMINARY
MAX_TARGETS = 64            # PRELIMINARY snapshot budget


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
        # CONTRACT (aligned with JASS rev2): a DEAD owner hero does NOT stop the
        # pulse; only a removed/null owner handle does. Death/removal must still
        # be verified in-game.
        self.owner_removed = False
        self.hero_dead = False
        self.pulse_count = 0

    @property
    def raw(self):
        return flame_raw(self.rank, self.agility)

    def _valid_primary(self, primary, time, last_attack_time):
        if primary is None or self.owner_removed or not self.alive:
            return False
        if primary.dead or primary.hp <= MIN_HP or primary.type_id == "":
            return False
        if primary.owner == self.owner:            # must still be hostile
            return False
        if (time - last_attack_time) > CORRELATION:
            return False
        if (time - last_attack_time) > ATTACK_FRESHNESS:   # rev2 freshness
            return False
        dx, dy = primary.x - self.pos[0], primary.y - self.pos[1]
        if dx * dx + dy * dy > PRIMARY_MAX_RANGE ** 2:
            return False
        return True

    def _snapshot(self, units, primary, time, last_attack_time):
        """Return (aim, list_of_valid_units). NO damage is dealt here."""
        if not self._valid_primary(primary, time, last_attack_time):
            return None, []
        dx, dy, len2 = aim_vector(self.pos, primary, self.facing)
        targets = [primary]
        seen = {primary.uid}
        for u in units:
            if len(targets) >= MAX_TARGETS:
                break
            if u.uid in seen:                     # a group holds each unit once
                continue
            seen.add(u.uid)
            if u.owner == self.owner or u.dead or u.hp <= MIN_HP:
                continue
            if cone_contains(self.pos[0], self.pos[1], dx, dy, len2, u):
                targets.append(u)
        return (dx, dy, len2), targets

    def pulse(self, units, primary, time, last_attack_time):
        """Exactly one event per valid target. Primary is hit even beyond RANGE."""
        self.pulse_count += 1
        aim, targets = self._snapshot(units, primary, time, last_attack_time)
        if not targets:
            return []
        # Damage phase: iterate the snapshot, not a live group.
        return [DamageEvent("turret", u.uid, self.raw, time, "pulse")
                for u in targets]

    def legacy_pulse(self, units, primary, time):
        """Pre-patch behaviour, kept only to demonstrate the reported bug:
        native attack (base 1) + scripted (raw - 1) on the primary = 2 events.
        """
        if primary is None or primary.dead or primary.hp <= MIN_HP:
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
