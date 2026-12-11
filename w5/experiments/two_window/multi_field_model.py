"""Offline multi-field shared-quota model; synthetic only, never controls the game.

Extends the two-window negative-observation model to multiple concurrent fields
sharing one event-log quota. No Warcraft handles, no native calls, no game
damage/windows, no object data import. Verifies model-internal guards only.
"""
from __future__ import annotations
from dataclasses import dataclass, field
from enum import Enum
import math
from typing import Mapping

ROLES = ('hero', 'enemy', 'ally')

TERMINAL = frozenset({'PASS', 'FAIL', 'INCOMPLETE', 'ABORTED'})


def finite_number(value: object) -> bool:
    if not isinstance(value, (float, int)) or isinstance(value, bool):
        return False
    try:
        return math.isfinite(value)
    except OverflowError:
        return False


@dataclass(frozen=True)
class Ref:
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
class FieldWindow:
    before: dict[str, float] = field(default_factory=dict)
    after: dict[str, float] = field(default_factory=dict)
    events: dict[str, int] = field(default_factory=lambda: dict.fromkeys(ROLES, 0))
    started_at: float | None = None
    ended_at: float | None = None
    changed: dict[str, bool] = field(default_factory=dict)


@dataclass
class FieldState:
    """Per-field observation state; owns only model-declared refs."""
    field_id: str
    refs: dict[str, Ref] = field(default_factory=dict)
    registered: tuple = ()
    owned: set = field(default_factory=set)
    phase: str = 'IDLE'
    reason: str = ''
    windows: list = field(default_factory=lambda: [FieldWindow(), FieldWindow()])
    early_events: int = 0
    gap_events: int = 0
    total_events: int = 0
    overflow: int = 0
    records: list = field(default_factory=list)
    cleaned: bool = False
    cleanup_attempts: list = field(default_factory=list)
    last_time: float | None = None


class MultiFieldController:
    """Multiple fields sharing one event-log quota; round-robin service.

    All inputs are synthetic observations. The model cannot prove ownership,
    cannot detect undelivered events, and cannot confirm engine behaviour.
    """

    def __init__(self, duration: float = 3.0, log_cap: int = 16, max_gap: float = 0.25):
        if (not finite_number(duration) or duration <= 0 or not isinstance(log_cap, int)
                or isinstance(log_cap, bool) or log_cap < 1 or not finite_number(max_gap)
                or max_gap < 0):
            raise ValueError('invalid config')
        self.duration, self.log_cap, self.max_gap = duration, log_cap, max_gap
        self.fields: dict[str, FieldState] = {}
        self.field_order: list[str] = []
        self.global_overflow = 0
        self.global_records: list = []
        self.cleaned_fields: set = set()

    # ---- field lifecycle ---------------------------------------------------

    def add_field(self, field_id: str) -> bool:
        if not isinstance(field_id, str) or not field_id or field_id in self.fields:
            return False
        self.fields[field_id] = FieldState(field_id)
        self.field_order.append(field_id)
        return True

    def remove_field(self, field_id: str) -> bool:
        """Delete a field id; model-only, does not touch game units."""
        if field_id not in self.fields:
            return False
        fs = self.fields[field_id]
        if fs.phase not in TERMINAL:
            return False
        fs.cleaned = True
        self.cleaned_fields.add(field_id)
        fs.cleanup_attempts.extend(sorted(fs.owned, key=lambda r: (r.identity, r.generation)))
        fs.owned.clear()
        del self.fields[field_id]
        self.field_order = [f for f in self.field_order if f != field_id]
        return True

    def start_field(self, field_id: str, preflight: bool, refs: Mapping[str, Ref],
                    at: float) -> bool:
        fs = self.fields.get(field_id)
        if fs is None or fs.phase != 'IDLE':
            return False
        if not self._clock(fs, at):
            return False
        if preflight is not True:
            fs.phase, fs.reason = 'INCOMPLETE', 'PREFLIGHT'
            return False
        if (not isinstance(refs, Mapping) or set(refs) != set(ROLES)
                or not all(valid_ref(r) for r in refs.values())
                or len({r.identity for r in refs.values()}) != 3):
            fs.phase, fs.reason = 'INCOMPLETE', 'REFS_INVALID'
            return False
        fs.refs = dict(refs)
        fs.registered = tuple((r, refs[r]) for r in ROLES)
        fs.owned = set(refs.values())  # declared ownership; not proven
        fs.phase = 'SETUP'
        return True

    def _clock(self, fs: FieldState, at: float) -> bool:
        if not finite_number(at) or (fs.last_time is not None and at < fs.last_time):
            fs.phase, fs.reason = 'INCOMPLETE', 'CLOCK_INVALID'
            return False
        fs.last_time = at
        return True

    def _refs_intact(self, fs: FieldState) -> bool:
        if dict(fs.registered) != fs.refs:
            fs.phase, fs.reason = 'INCOMPLETE', 'REGISTERED_REFS_CHANGED'
            return False
        return True

    def _samples_ok(self, fs: FieldState, samples: Mapping[str, Sample]):
        if not self._refs_intact(fs):
            return None
        if not isinstance(samples, Mapping) or set(samples) != set(ROLES):
            fs.phase, fs.reason = 'INCOMPLETE', 'SAMPLE_MISSING'
            return None
        result = {}
        for role in ROLES:
            item = samples[role]
            if (not isinstance(item, Sample) or item.valid is not True
                    or not valid_ref(item.ref) or item.ref != fs.refs[role]):
                fs.phase, fs.reason = 'INCOMPLETE', 'REF_MISSING_OR_REPLACED'
                return None
            if not finite_number(item.hp) or item.hp <= 0.405:
                fs.phase, fs.reason = 'INCOMPLETE', 'HP_INVALID'
                return None
            result[role] = item.hp
        return result

    # ---- windows -----------------------------------------------------------

    def begin_window(self, field_id: str, samples: Mapping[str, Sample], at: float) -> bool:
        fs = self.fields.get(field_id)
        if fs is None or fs.phase not in ('SETUP', 'GAP'):
            return False
        if not self._clock(fs, at):
            return False
        values = self._samples_ok(fs, samples)
        if values is None:
            return False
        i = 0 if fs.phase == 'SETUP' else 1
        if i and at - fs.windows[0].ended_at > self.max_gap:
            fs.phase, fs.reason = 'INCOMPLETE', 'GAP_TOO_LONG'
            return False
        if i and any(values[r] != fs.windows[0].after[r] for r in ROLES):
            fs.phase, fs.reason = 'FAIL', 'GAP_HP_CHANGED'
            return False
        w = fs.windows[i]
        w.before, w.started_at = values, at
        fs.windows[i].before_samples = {r: samples[r] for r in ROLES}
        fs.phase = ('WINDOW1', 'WINDOW2')[i]
        return True

    def damage_batch(self, field_id: str, events: list, at: float) -> None:
        fs = self.fields.get(field_id)
        if fs is None or fs.phase not in ('SETUP', 'WINDOW1', 'GAP', 'WINDOW2'):
            return
        if not self._clock(fs, at):
            return
        if not self._refs_intact(fs):
            return
        if (not isinstance(events, list)
                or any(not isinstance(e, tuple) or len(e) != 2 or not valid_ref(e[0])
                       or (e[1] is not None and not valid_ref(e[1])) for e in events)):
            fs.phase, fs.reason = 'INCOMPLETE', 'EVENT_INVALID'
            return
        if not events:
            return
        stage = fs.phase
        unknown = False
        for target, source in events:
            fs.total_events += 1
            role = next((r for r in ROLES if fs.refs[r] == target), None)
            src = next((r for r in ROLES if fs.refs[r] == source), 'UNKNOWN')
            unknown |= role is None
            if stage == 'SETUP':
                fs.early_events += 1
            elif stage == 'GAP':
                fs.gap_events += 1
            elif stage in ('WINDOW1', 'WINDOW2') and role:
                fs.windows[0 if stage == 'WINDOW1' else 1].events[role] += 1
            if len(fs.records) < self.log_cap:
                fs.records.append((stage, role or 'UNKNOWN', src))
            else:
                fs.overflow += 1
        if fs.overflow:
            fs.phase, fs.reason = 'INCOMPLETE', 'OVERFLOW'
        else:
            fs.phase, fs.reason = 'FAIL', 'UNKNOWN_TARGET' if unknown else 'DAMAGE_EVENT'

    def end_window(self, field_id: str, samples: Mapping[str, Sample], at: float) -> bool:
        fs = self.fields.get(field_id)
        if fs is None or fs.phase not in ('WINDOW1', 'WINDOW2'):
            return False
        if not self._clock(fs, at):
            return False
        i = 0 if fs.phase == 'WINDOW1' else 1
        w = fs.windows[i]
        if at - w.started_at < self.duration:
            fs.phase, fs.reason = 'INCOMPLETE', 'SHORT_WINDOW'
            return False
        if at - w.started_at > self.duration + 0.25:
            fs.phase, fs.reason = 'INCOMPLETE', 'LATE_CALLBACK'
            return False
        values = self._samples_ok(fs, samples)
        if values is None:
            return False
        w.after, w.ended_at = values, at
        w.changed = {r: w.before[r] != values[r] for r in ROLES}
        if any(w.changed.values()):
            fs.phase, fs.reason = 'FAIL', 'HP_CHANGED'
            return False
        if i == 0:
            fs.phase = 'GAP'
        else:
            fs.phase, fs.reason = 'PASS', 'NEGATIVE_OBSERVATION'
        return True

    # ---- shared-quota round-robin ------------------------------------------

    def service_round(self, field_id: str, action: str, **kwargs) -> bool:
        """Single round-robin service step for one field.

        action in {'start','begin_window','damage_batch','end_window','cleanup','remove'}.
        Returns False if the field is not next in round-robin order or unknown.
        """
        if not self.field_order or self.field_order[0] != field_id:
            return False
        fs = self.fields.get(field_id)
        if fs is None:
            return False

        if action == 'start':
            ok = self.start_field(field_id, kwargs.get('preflight', False),
                                  kwargs.get('refs', {}), kwargs.get('at', 0.0))
        elif action == 'begin_window':
            ok = self.begin_window(field_id, kwargs.get('samples', {}), kwargs.get('at', 0.0))
        elif action == 'damage_batch':
            self.damage_batch(field_id, kwargs.get('events', []), kwargs.get('at', 0.0))
            ok = True
        elif action == 'end_window':
            ok = self.end_window(field_id, kwargs.get('samples', {}), kwargs.get('at', 0.0))
        elif action == 'cleanup':
            ok = self._cleanup_field(field_id)
        elif action == 'remove':
            ok = self.remove_field(field_id)
        else:
            return False

        # advance round-robin only after a successful mutating step
        if ok or action in ('damage_batch', 'cleanup', 'remove'):
            self.field_order.pop(0)
            if field_id in self.fields:
                self.field_order.append(field_id)
        return ok

    def _cleanup_field(self, field_id: str) -> bool:
        fs = self.fields.get(field_id)
        if fs is None or fs.phase not in TERMINAL or fs.cleaned:
            return False
        fs.cleaned = True
        fs.cleanup_attempts.extend(sorted(fs.owned, key=lambda r: (r.identity, r.generation)))
        fs.owned.clear()
        self.cleaned_fields.add(field_id)
        return True

    def global_cleanup(self) -> list[str]:
        """Report all model-owned identities once per field; never touches units."""
        cleaned = []
        for field_id in list(self.fields):
            fs = self.fields[field_id]
            if fs.phase in TERMINAL and not fs.cleaned:
                fs.cleaned = True
                fs.cleanup_attempts.extend(sorted(fs.owned,
                                                  key=lambda r: (r.identity, r.generation)))
                fs.owned.clear()
                self.cleaned_fields.add(field_id)
                cleaned.append(field_id)
        return cleaned

    def summary(self) -> dict:
        return {
            'fields': {fid: {
                'phase': fs.phase, 'reason': fs.reason,
                'total_events': fs.total_events, 'overflow': fs.overflow,
                'early_events': fs.early_events, 'gap_events': fs.gap_events,
                'cleaned': fs.cleaned,
                'records': len(fs.records),
            } for fid, fs in self.fields.items()},
            'global_overflow': self.global_overflow,
            'global_records': len(self.global_records),
            'cleaned_fields': sorted(self.cleaned_fields),
        }
