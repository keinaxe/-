"""Bounded scheduler *model*, no WC3 implementation; not a source of game guarantees.

Input lists are supplied snapshots (unbounded external cost); no enumeration,
collision, map integration, JASS semantics or automatic deadline policy.
"""
from collections import deque
from dataclasses import dataclass, field

@dataclass
class Job:
    pulse: int
    targets: list                 # external immutable snapshot, pre-existing
    deadline: int
    cursor: int = 0
    state: str = 'collect'
    items: deque = field(default_factory=deque)

@dataclass
class Field:
    id: int
    max_items: int
    jobs: deque = field(default_factory=deque)
    canceled: bool = False
    outcomes: list = field(default_factory=list)
    max_jobs: int = 3

    def submit(self, pulse, external_snapshot, deadline):
        # No copy/dedup: membership and uniqueness belong to external producer.
        if self.canceled or len(self.jobs) >= self.max_jobs:
            return False
        if any(j.pulse == pulse for j in self.jobs):
            return False
        self.jobs.append(Job(pulse, external_snapshot, deadline))
        return True

    def cancel(self):
        self.canceled = True  # cleanup is incremental, not clear()

    def one(self, now, live, callback):
        if not self.jobs: return 'idle'
        j = self.jobs[0]
        # This model explicitly chooses expire/cancel by draining without acting.
        # It is a hypothetical policy, not an approved change to gameplay.
        if self.canceled or now > j.deadline:
            j.state = 'cleanup'
        if j.state == 'cleanup':
            if j.items:
                j.items.popleft()
                return 'cleanup_item'
            self.jobs.popleft()  # releases an externally owned snapshot reference
            return 'cleanup_job'
        if j.state == 'collect':
            if j.cursor == len(j.targets):
                j.state = 'apply'
                return 'collection_end'
            if len(j.items) >= self.max_items:
                self.outcomes.append(('overflow', j.pulse))
                j.state = 'cleanup'
                return 'overflow'
            target = j.targets[j.cursor]
            j.cursor += 1
            j.items.append(target)
            return 'collect_item'
        if j.items:
            target = j.items.popleft()   # claim before external side effect
            if target not in live:
                self.outcomes.append(('stale_target', j.pulse, target))
                return 'stale_target'
            try:
                callback(self.id, j.pulse, target)
            except Exception:
                self.outcomes.append(('unknown', j.pulse, target))
                j.state = 'cleanup'       # fail-stop: no retry
                return 'unknown'
            self.outcomes.append(('returned', j.pulse, target))
            return 'apply_item'
        j.state = 'cleanup'
        return 'apply_end'

class Scheduler:
    def __init__(self, max_fields, quota):
        self.max_fields = max_fields; self.quota = quota
        self.fields = []; self.next = 0; self.busy = False

    def add(self, f):
        if len(self.fields) >= self.max_fields or any(x.id == f.id for x in self.fields):
            return False
        self.fields.append(f); return True

    def tick(self, now, live, callback):
        if self.busy: return []
        self.busy = True; trace = []
        try:
            # The fixed field array remains allocated; idle slots also cost a step.
            for _ in range(self.quota if self.fields else 0):
                f = self.fields[self.next]
                self.next = (self.next + 1) % len(self.fields)
                trace.append((f.id, f.one(now, live, callback)))
        finally:
            self.busy = False
        return trace
