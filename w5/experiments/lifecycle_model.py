"""Finite Python QA model, NOT a WC3 implementation or approved game policy.

Input is offered one target at a time. Each tick visits a fixed array slot once
per quota unit; external callback work, set/dict internals and Python runtime
costs are not bounded by that quota. Expiry=discard is a test-only choice.
"""
from collections import deque
from dataclasses import dataclass, field

@dataclass
class Slot:
    generation: int = 0
    active: bool = False
    closing: bool = False
    queue: deque = field(default_factory=deque)
    seen: set = field(default_factory=set)
    pulses: set = field(default_factory=set)

class Model:
    def __init__(self, slots=2, items=3, seen=6, quota=1, logs=4):
        if min(slots, items, seen, quota, logs) < 1: raise ValueError('positive limits only')
        self.slots = [Slot() for _ in range(slots)]
        self.items, self.seen_cap, self.quota = items, seen, quota
        self.log = deque(maxlen=logs); self.dropped_logs = 0
        self.cursor = 0; self.busy = False; self.failstop = False
        self.attempts = self.returned = self.unknown = self.expired = 0

    def note(self, value):
        if len(self.log) == self.log.maxlen: self.dropped_logs += 1
        self.log.append(value)

    def valid(self, token):
        i,g = token
        return 0 <= i < len(self.slots) and self.slots[i].active and self.slots[i].generation == g

    def open(self):
        if self.failstop: return None
        for i,s in enumerate(self.slots):
            if not s.active:
                s.generation += 1; s.active = True; s.closing = False
                return (i,s.generation)
        return None

    def begin(self, token, pulse):
        if not self.valid(token) or self.failstop: return False
        s=self.slots[token[0]]
        if s.closing or pulse not in (1,2,3) or pulse in s.pulses: return False
        s.pulses.add(pulse); return True

    def offer(self, token, pulse, target, deadline):
        if not self.valid(token) or self.failstop: return 'invalid'
        s=self.slots[token[0]]; key=(pulse,target)
        if s.closing or pulse not in s.pulses: return 'invalid'
        if key in s.seen: return 'duplicate'
        if len(s.queue) >= self.items or len(s.seen) >= self.seen_cap: return 'full'
        s.seen.add(key); s.queue.append((pulse,target,deadline)); return 'ok'

    def close(self, token):
        if not self.valid(token): return False
        self.slots[token[0]].closing=True; return True

    def watchdog(self):
        # Explicit injection, not a proven implementation of JASS interruption.
        if self.busy:
            self.failstop=True; self.busy=False; self.unknown += 1
            for s in self.slots:
                if s.active: s.closing=True
            return True
        return False

    def tick(self, now, live, action):
        if self.busy: return []
        self.busy=True; trace=[]
        try:
            for _ in range(self.quota):
                i=self.cursor; self.cursor=(i+1)%len(self.slots); s=self.slots[i]
                if not s.active: trace.append((i,'idle')); continue
                if s.closing:
                    if s.queue: s.queue.popleft(); trace.append((i,'drain_queue'))
                    elif s.seen: s.seen.pop(); trace.append((i,'drain_seen'))
                    elif s.pulses: s.pulses.pop(); trace.append((i,'drain_pulse'))
                    else: s.active=False; s.closing=False; trace.append((i,'closed'))
                    continue
                if not s.queue: trace.append((i,'idle')); continue
                p,target,deadline=s.queue.popleft() # claim before callback
                if now > deadline:
                    self.expired += 1; self.note(('expired',i,p,target)); trace.append((i,'expired')); continue
                if target not in live:
                    self.note(('stale',i,p,target)); trace.append((i,'stale')); continue
                self.attempts += 1
                try: action(i,s.generation,p,target)
                except Exception:
                    self.unknown += 1; self.failstop=True; self.note(('unknown',i,p,target))
                    for slot in self.slots:
                        if slot.active: slot.closing=True
                    trace.append((i,'unknown')); break
                self.returned += 1; self.note(('returned',i,p,target)); trace.append((i,'returned'))
        finally: self.busy=False
        return trace
