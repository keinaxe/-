"""Deterministic OFFLINE model of the agent-2 flame turret pulse (rev3).

Mirrors TV_TurretFlamePulse in drafts/turret_draft.j. It does NOT model the
Warcraft III engine: no collision size, no armor application, no timers/threads,
no op-limit, no handle reuse, no real damage-event side effects (shields,
procs, killing blows). GroupEnumUnitsInRange is modelled as a Python list, so
this model CANNOT reproduce the engine's unbounded native enumeration cost or
its handle-reuse behaviour after RemoveUnit. Results are offline observations,
not in-game measurements.

EVERY constant below is PRELIMINARY and NOT approved by the owner:
    PRIMARY_MAX_RANGE = 450.0   aligned to the tfXX range reported by the main
                                agent's local QA builder; must be confirmed
                                against the final object data
    CONE_RANGE        = 450.0   preliminary design cone radius
    ATTACK_FRESHNESS  = 1.00    equals the 1.00 s tick -> PHASE DEPENDENCE
    MAX_TARGETS       = 64      snapshot budget (slot 0 reserved for primary)
"""
from dataclasses import dataclass
import math

CONE_RANGE = 450.0
CONE_RANGE2 = CONE_RANGE * CONE_RANGE
CONE_COS2 = 0.75            # dot^2 >= 0.75 * dist2 * len2  ->  +/-30 degrees
MIN_HP = 0.405
CENTER2 = 0.01
CORRELATION = 2.0           # legacy correlation window still stored in JASS
PRIMARY_MAX_RANGE = 450.0   # PRELIMINARY, was 700 in rev2 (object data mismatch)
ATTACK_FRESHNESS = 1.0      # PRELIMINARY, equals the timer tick
MAX_TARGETS = 64            # PRELIMINARY, slot 0 is the primary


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


def cone_contains(tx, ty, dx, dy, len2, u, cone_range=CONE_RANGE) -> bool:
    x, y = u.x - tx, u.y - ty
    dist2 = x * x + y * y
    dot = x * dx + y * dy
    return dist2 <= cone_range * cone_range and (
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
    """One flame turret instance; each pulse() returns its damage events.

    pulse() exposes the rev3 counters: last_saved (snapshot slots),
    last_calls (attempted UnitDamageTarget calls), last_skipped,
    last_budget_reached, last_aborted. NONE of them is a measured
    EVENT_UNIT_DAMAGED count.
    """

    def __init__(self, x, y, owner, rank, agility, facing_deg=0.0):
        self.pos = (x, y)
        self.owner = owner
        self.rank = rank
        self.agility = agility
        self.facing = facing_deg
        self.alive = True
        # PRELIMINARY, NOT APPROVED: a DEAD owner hero does not stop the pulse;
        # only a removed/null owner handle does. Needs owner decision + game test.
        self.owner_removed = False
        self.hero_dead = False
        self.pulse_count = 0
        self.last_saved = 0
        self.last_calls = 0
        self.last_skipped = 0
        self.last_budget_reached = False
        self.last_aborted = False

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
        if (time - last_attack_time) > ATTACK_FRESHNESS:
            return False
        dx, dy = primary.x - self.pos[0], primary.y - self.pos[1]
        if dx * dx + dy * dy > PRIMARY_MAX_RANGE ** 2:
            return False
        return True

    def _snapshot(self, units, primary, time, last_attack_time):
        """Return (aim, list_of_valid_units, budget_reached). NO damage here."""
        if not self._valid_primary(primary, time, last_attack_time):
            return None, [], False
        dx, dy, len2 = aim_vector(self.pos, primary, self.facing)
        targets = [primary]
        seen = {primary.uid}
        budget_reached = False
        for idx, u in enumerate(units):
            if len(targets) >= MAX_TARGETS:
                # rev3: STOP enumerating. NOTE: the real JASS still had
                # GroupEnumUnitsInRange collect every unit before this loop.
                budget_reached = True
                break
            if u.uid in seen:
                continue
            seen.add(u.uid)
            if u.owner == self.owner or u.dead or u.hp <= MIN_HP:
                continue
            if cone_contains(self.pos[0], self.pos[1], dx, dy, len2, u):
                targets.append(u)
        return (dx, dy, len2), targets, budget_reached

    @staticmethod
    def _still_valid(u, turret, index, aim):
        """rev3 revalidation immediately before each damage call."""
        if turret is None or not turret.alive or turret.owner_removed:
            return False
        if u is None or u.dead or u.hp <= MIN_HP or u.type_id == "":
            return False
        if u.owner == turret.owner:
            return False
        dx, dy, len2 = aim
        x, y = u.x - turret.pos[0], u.y - turret.pos[1]
        dist2 = x * x + y * y
        if index == 0:                     # primary: range only, no cone angle
            return dist2 <= PRIMARY_MAX_RANGE ** 2
        return cone_contains(turret.pos[0], turret.pos[1], dx, dy, len2, u)

    def pulse(self, units, primary, time, last_attack_time, on_damage=None):
        """Exactly one scripted event per still-valid target.

        on_damage(turret, target, index) is called BEFORE each damage attempt
        and may mutate later saved targets or the turret, imitating a damage
        callback. It cannot reproduce JASS handle reuse after RemoveUnit.
        """
        self.pulse_count += 1
        aim, targets, budget_reached = self._snapshot(
            units, primary, time, last_attack_time)
        self.last_saved = len(targets)
        self.last_calls = 0
        self.last_skipped = 0
        self.last_budget_reached = budget_reached
        self.last_aborted = False
        if not targets:
            return []
        events = []
        for index, u in enumerate(targets):
            if on_damage is not None:
                on_damage(self, u, index)
            if not self.alive or self.owner_removed:
                self.last_aborted = True
                self.last_skipped += len(targets) - index
                break
            if not self._still_valid(u, self, index, aim):
                self.last_skipped += 1
                continue
            events.append(DamageEvent("turret", u.uid, self.raw, time, "pulse"))
            self.last_calls += 1
        return events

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
