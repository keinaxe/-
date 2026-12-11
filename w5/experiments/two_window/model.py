"""Offline two-window negative-observation model; never controls the game."""
from __future__ import annotations
from dataclasses import dataclass, field
from enum import Enum
import math
import struct
from typing import Mapping

def finite_number(value: object) -> bool:
    if not isinstance(value, (float, int)) or isinstance(value, bool): return False
    try: return math.isfinite(value)
    except OverflowError: return False

class Phase(Enum):
    IDLE='IDLE'; SETUP='SETUP'; WINDOW1='WINDOW1'; GAP='GAP'; WINDOW2='WINDOW2'
    PASS='PASS'; FAIL='FAIL'; INCOMPLETE='INCOMPLETE'; ABORTED='ABORTED'

TERMINAL = {Phase.PASS, Phase.FAIL, Phase.INCOMPLETE, Phase.ABORTED}
ROLES = ('hero', 'enemy', 'ally')

@dataclass(frozen=True)
class Ref:
    """Opaque identity + generation; model cannot prove actual ownership."""
    identity: str
    generation: int

def valid_ref(ref: object) -> bool:
    return (isinstance(ref, Ref) and isinstance(ref.identity, str) and bool(ref.identity)
            and isinstance(ref.generation, int) and not isinstance(ref.generation, bool)
            and ref.generation >= 0)

@dataclass(frozen=True)
class Sample:
    ref: Ref
    hp: float
    valid: bool = True

@dataclass
class Window:
    before: dict[str, float] = field(default_factory=dict)
    after: dict[str, float] = field(default_factory=dict)
    before_samples: dict[str, Sample] = field(default_factory=dict)
    after_samples: dict[str, Sample] = field(default_factory=dict)
    events: dict[str, int] = field(default_factory=lambda: dict.fromkeys(ROLES, 0))
    changed: dict[str, bool] = field(default_factory=dict)
    started_at: float | None = None
    ended_at: float | None = None

class Controller:
    """External observations are inputs; no native calls, game refs, or cleanup."""
    def __init__(self, duration: float = 3.0, log_cap: int = 16, max_gap: float = 0.25):
        if (not finite_number(duration) or duration <= 0 or not isinstance(log_cap, int) or isinstance(log_cap, bool) or log_cap < 1
                or not finite_number(max_gap) or max_gap < 0): raise ValueError('invalid config')
        self.duration, self.log_cap, self.max_gap = duration, log_cap, max_gap
        self.phase = Phase.IDLE
        self.reason = ''
        self.refs: dict[str, Ref] = {}
        self.registered: tuple[tuple[str, Ref], ...] = ()
        self.owned: set[Ref] = set()
        self.windows = [Window(), Window()]
        self.early_events = 0
        self.gap_events = 0
        self.total_events = 0
        self.overflow = 0
        self.records: list[tuple[str, str, str]] = []
        self.cleaned = False
        self.cleanup_attempts: list[Ref] = []
        self.last_time: float | None = None

    def _terminal(self, phase: Phase, reason: str):
        if self.phase not in TERMINAL:
            self.phase, self.reason = phase, reason

    def _time(self, at: float) -> bool:
        if not finite_number(at) or (self.last_time is not None and at < self.last_time):
            self._terminal(Phase.INCOMPLETE, 'CLOCK_INVALID'); return False
        self.last_time = at
        return True

    def start(self, preflight: bool, refs: Mapping[str, Ref], at: float) -> bool:
        if self.phase != Phase.IDLE: return False
        if not self._time(at): return False
        if preflight is not True:
            self._terminal(Phase.INCOMPLETE, 'PREFLIGHT'); return False
        if (not isinstance(refs, Mapping) or set(refs) != set(ROLES)
            or not all(valid_ref(r) for r in refs.values())
            or len({r.identity for r in refs.values()}) != 3):
            self._terminal(Phase.INCOMPLETE, 'REFS_INVALID'); return False
        self.refs = dict(refs)
        self.registered = tuple((r, refs[r]) for r in ROLES)
        self.owned = set(refs.values())  # model inputs declare ownership; not proven
        self.phase = Phase.SETUP
        return True

    def _refs_intact(self) -> bool:
        if dict(self.registered) != self.refs:
            self._terminal(Phase.INCOMPLETE, 'REGISTERED_REFS_CHANGED'); return False
        return True

    def _samples(self, samples: Mapping[str, Sample]) -> dict[str, float] | None:
        if not self._refs_intact(): return None
        if not isinstance(samples, Mapping) or set(samples) != set(ROLES):
            self._terminal(Phase.INCOMPLETE, 'SAMPLE_MISSING'); return None
        result = {}
        for role in ROLES:
            item = samples[role]
            if not isinstance(item, Sample) or item.valid is not True or not valid_ref(item.ref) or item.ref != self.refs[role]:
                self._terminal(Phase.INCOMPLETE, 'REF_MISSING_OR_REPLACED'); return None
            if not finite_number(item.hp) or item.hp <= 0.405:
                self._terminal(Phase.INCOMPLETE, 'HP_INVALID'); return None
            result[role] = item.hp
        return result

    def begin_window(self, samples: Mapping[str, Sample], at: float) -> bool:
        if self.phase not in (Phase.SETUP, Phase.GAP): return False
        if not self._time(at): return False
        values = self._samples(samples)
        if values is None: return False
        i = 0 if self.phase == Phase.SETUP else 1
        if i and at - self.windows[0].ended_at > self.max_gap:
            self._terminal(Phase.INCOMPLETE, 'GAP_TOO_LONG'); return False
        if i and any(values[r] != self.windows[0].after[r] for r in ROLES):
            self._terminal(Phase.FAIL, 'GAP_HP_CHANGED'); return False
        self.windows[i].before = values
        self.windows[i].before_samples = {r: samples[r] for r in ROLES}
        self.windows[i].started_at = at
        self.phase = (Phase.WINDOW1, Phase.WINDOW2)[i]
        return True

    def damage_event(self, target: Ref, source: Ref | None, at: float) -> None:
        self.damage_batch([(target, source)], at)

    def damage_batch(self, events: list[tuple[Ref, Ref | None]], at: float) -> None:
        """A delivered batch may already overflow before fail-stop takes effect."""
        if self.phase not in (Phase.SETUP, Phase.WINDOW1, Phase.GAP, Phase.WINDOW2): return
        if not self._time(at): return
        if not self._refs_intact(): return
        if (not isinstance(events, list) or any(not isinstance(event, tuple) or len(event) != 2
                or not valid_ref(event[0]) or (event[1] is not None and not valid_ref(event[1]))
                for event in events)):
            self._terminal(Phase.INCOMPLETE, 'EVENT_INVALID'); return
        if not events: return
        stage = self.phase
        unknown = False
        for target, source in events:
            self.total_events += 1
            role = next((r for r in ROLES if self.refs[r] == target), None)
            src = next((r for r in ROLES if self.refs[r] == source), 'UNKNOWN')
            unknown |= role is None
            if stage == Phase.SETUP: self.early_events += 1
            if stage == Phase.GAP: self.gap_events += 1
            if stage in (Phase.WINDOW1, Phase.WINDOW2) and role:
                self.windows[0 if stage == Phase.WINDOW1 else 1].events[role] += 1
            if len(self.records) < self.log_cap: self.records.append((stage.value, role or 'UNKNOWN', src))
            else: self.overflow += 1
        if self.overflow: self._terminal(Phase.INCOMPLETE, 'OVERFLOW')
        else: self._terminal(Phase.FAIL, 'UNKNOWN_TARGET' if unknown else 'DAMAGE_EVENT')

    def end_window(self, samples: Mapping[str, Sample], at: float) -> bool:
        if self.phase not in (Phase.WINDOW1, Phase.WINDOW2): return False
        if not self._time(at): return False
        i = 0 if self.phase == Phase.WINDOW1 else 1
        w = self.windows[i]
        if at - w.started_at < self.duration:
            self._terminal(Phase.INCOMPLETE, 'SHORT_WINDOW'); return False
        if at - w.started_at > self.duration + 0.25:
            self._terminal(Phase.INCOMPLETE, 'LATE_CALLBACK'); return False
        values = self._samples(samples)
        if values is None: return False
        w.after, w.ended_at = values, at
        w.after_samples = {r: samples[r] for r in ROLES}
        w.changed = {r: w.before[r] != values[r] for r in ROLES}
        if any(w.changed.values()):
            self._terminal(Phase.FAIL, 'HP_CHANGED'); return False
        if i == 0: self.phase = Phase.GAP
        else: self.phase, self.reason = Phase.PASS, 'NEGATIVE_OBSERVATION'
        return True

    def timeout(self): self._terminal(Phase.INCOMPLETE, 'TIMEOUT')
    def abort(self): self._terminal(Phase.ABORTED, 'USER_ABORT')

    def cleanup(self) -> tuple[Ref, ...]:
        """Report model-owned identities once, never operate on external units."""
        if self.phase not in TERMINAL or self.cleaned: return ()
        self.cleaned = True
        out = tuple(sorted(self.owned, key=lambda r: (r.identity, r.generation)))
        self.cleanup_attempts.extend(out)
        self.owned.clear()
        return out

def float32(value: float) -> float:
    """Optional quantization to model a single float32 observation, not JASS semantics."""
    return struct.unpack('<f', struct.pack('<f', value))[0]
