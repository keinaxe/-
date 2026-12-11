"""Offline scheduler thought experiment, not Warcraft/JASS and not production code.

Membership at a pulse is supplied as an immutable snapshot.  This file does not
implement enumeration, movement, collision, JASS timeouts or damage callbacks.
"""
from collections import deque
from dataclasses import dataclass, field

@dataclass
class Field:
    ident: int
    owner: int
    queue: deque = field(default_factory=deque)
    scheduled: set = field(default_factory=set)
    attempted: set = field(default_factory=set)
    completed: set = field(default_factory=set)
    canceled: bool = False

    def pulse(self, number, target_generations):
        if self.canceled or number not in (1, 2, 3):
            raise ValueError('invalid pulse')
        if number in self.scheduled:
            raise ValueError('duplicate pulse')
        self.scheduled.add(number)
        for target in dict.fromkeys(target_generations):
            self.queue.append((number, target))

    def cancel(self):
        self.canceled = True
        self.queue.clear()

    def step(self, budget, live, call):
        if budget <= 0:
            raise ValueError('budget must be positive')
        consumed = 0
        while self.queue and consumed < budget and not self.canceled:
            key = self.queue.popleft()
            consumed += 1
            if key in self.attempted:
                raise AssertionError('duplicate attempt')
            self.attempted.add(key)  # commit before external side effect
            if key[1] not in live:
                continue
            call(self.ident, self.owner, *key)
            self.completed.add(key)  # absent if callback failed
        return consumed
