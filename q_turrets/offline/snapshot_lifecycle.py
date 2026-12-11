"""OFFLINE state-machine transcription of selected rev5 JASS paths.

No Warcraft natives, events, timers, generation IDs, native damage, real
RemoveUnit/DestroyTimer semantics or CPU/op-limit simulation. A `call` is an
attempted UnitDamageTarget, NOT a measured EVENT_UNIT_DAMAGED. `after_call`
is a deliberately synchronous *test hook*, not a real damage listener.
Explicit symbolic parent keys model isolation, not GetHandleId allocation.
Unlike flame_model.py this records shared snapshot slots and JASS abort
counters. An out-of-contract budget=0 exposes current JASS behaviour; it is
NOT a proposed or approved gameplay configuration.
"""
from dataclasses import dataclass, field
from flame_model import Unit, aim_vector, cone_contains, PRIMARY_MAX_RANGE

BASE = 78140
GUARD = 78115


@dataclass
class State:
    parent: str
    owner: int = 1
    pos: tuple = (0.0, 0.0)
    alive: bool = True
    owner_removed: bool = False
    expiry_active: bool = True
    pulse_active: bool = True
    hero_slot: bool = True
    corpse_timer: bool = False


@dataclass
class Trace:
    saved: int = 0
    calls: list = field(default_factory=list)
    skipped: int = 0
    aborted: bool = False
    budget_reached: bool = False
    early_return: bool = False


class Harness:
    def __init__(self):
        self.table = {}  # (symbolic parent, child) -> reference/value

    def release(self, s, budget=64):
        """Normal return of Release assumed. Does NOT prove timer destruction."""
        s.pulse_active = False
        for i in range(budget):
            self.table.pop((s.parent, BASE + i), None)
        if s.expiry_active:
            s.expiry_active = False
            s.hero_slot = False
        # JASS Release does not clear GUARD; the outer pulse removes it.

    def retire(self, s, budget=64):
        had_expiry = s.expiry_active
        self.release(s, budget)
        if had_expiry:  # JASS RemoveUnit is inside if t!=null
            s.alive = False

    def death(self, s, budget=64):
        s.alive = False
        if s.expiry_active:
            self.release(s, budget)
            s.corpse_timer = True

    @staticmethod
    def valid(u, s):
        return (u is not None and u.type_id != '' and not u.dead
                and u.hp > .405 and u.owner != s.owner)

    def pulse(self, s, primary, candidates, budget=64, after_call=None,
              after_snapshot=None):
        r = Trace()
        if not s.alive or s.owner_removed or not self.valid(primary, s):
            r.early_return = True
            return r
        tx, ty = s.pos  # origin/aim snapshot, NOT current turret position
        if (primary.x-tx)**2 + (primary.y-ty)**2 > PRIMARY_MAX_RANGE**2:
            r.early_return = True
            return r
        aim = aim_vector(s.pos, primary, 0.0)
        # JASS saves primary BEFORE testing the loop budget (also budget=0).
        self.table[s.parent, BASE] = primary
        r.saved = 1
        seen = set()  # supplied candidates stand in for a native group
        for u in candidates:
            if r.saved >= budget:
                break
            if id(u) in seen:
                continue
            seen.add(id(u))
            if u is not primary and self.valid(u, s) and cone_contains(tx, ty, *aim, u):
                self.table[s.parent, BASE+r.saved] = u
                r.saved += 1
        r.budget_reached = r.saved >= budget
        if after_snapshot:
            after_snapshot(self, s, r)
        self.table[s.parent, GUARD] = True
        for i in range(r.saved):
            u = self.table.pop((s.parent, BASE+i), None)
            if not s.alive:
                r.aborted = True
                break
            # JASS does not recheck owner hero validity after damage callbacks.
            if not self.valid(u, s):
                r.skipped += 1
                continue
            inside = ((u.x-tx)**2+(u.y-ty)**2 <= PRIMARY_MAX_RANGE**2
                      if i == 0 else cone_contains(tx, ty, *aim, u))
            if not inside:
                r.skipped += 1
                continue
            r.calls.append(u.uid)
            if after_call:
                after_call(self, s, u, i, r)
        if r.aborted:
            for i in range(budget):  # rev5; rev4 erroneously started at saved
                self.table.pop((s.parent, BASE+i), None)
        self.table.pop((s.parent, GUARD), None)
        return r
