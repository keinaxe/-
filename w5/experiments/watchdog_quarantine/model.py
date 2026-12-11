"""Synthetic quarantine experiment; NOT an engine adapter or gameplay policy.

Only one attempted callback, no units, timers, concurrency, queue, or resources.
Timeout is manually injected and doesn't cancel an external effect.
"""
class Quarantine:
    def __init__(self):
        self.phase='IDLE'; self.inflight=False; self.failstop=False
        self.attempts=0; self.returned=0; self.unknown=0; self.late_returns=0
        self.cleaned=False
    def start(self):
        if self.phase!='IDLE' or self.failstop: return False
        self.phase='RUNNING'; self.inflight=True; self.attempts+=1; return True
    def timeout(self):
        if self.phase!='RUNNING' or not self.inflight: return False
        self.failstop=True; self.phase='UNKNOWN'; self.unknown+=1
        # Deliberately retain inflight: no automatic cleanup/retry.
        return True
    def returned_from_action(self):
        if not self.inflight: return False
        self.inflight=False
        if self.phase=='UNKNOWN':
            self.late_returns+=1  # diagnostic, NOT a second classified outcome
        elif self.phase=='RUNNING':
            self.phase='RETURNED'; self.returned+=1
        else: raise AssertionError('invalid state')
        return True
    def exception_from_action(self):
        if not self.inflight: return False
        if self.phase=='RUNNING': self.timeout()
        self.inflight=False
        return True
    def cleanup(self):
        if self.inflight or self.cleaned or self.phase not in ('UNKNOWN','RETURNED'): return False
        self.cleaned=True;return True
