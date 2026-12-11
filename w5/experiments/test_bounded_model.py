import unittest
from bounded_model import Scheduler, Field

class BoundedTests(unittest.TestCase):
    def setUp(self):
        self.s = Scheduler(2, 1); self.f = Field(1, 3); self.s.add(self.f)
        self.live = {(1, 1), (2, 1), (3, 1)}; self.events = []
        self.cb = lambda *x: self.events.append(x)

    def ticks(self, n, now=0):
        return [self.s.tick(now, self.live, self.cb) for _ in range(n)]

    def test_collect_and_cleanup_are_incremental(self):
        self.f.submit(1, [(1, 1), (2, 1), (3, 1)], 100)
        self.ticks(3); self.assertEqual(len(self.f.jobs[0].items), 3)
        self.f.cancel(); self.ticks(1); self.assertEqual(len(self.f.jobs[0].items), 2)
        self.ticks(3); self.assertFalse(self.f.jobs); self.assertFalse(self.events)

    def test_round_robin_global_quota(self):
        other = Field(2, 3); self.s.add(other)
        self.f.submit(1, [(1, 1)], 100); other.submit(1, [(2, 1)], 100)
        trace = self.ticks(12)
        self.assertEqual([x[0][0] for x in trace], [1,2]*6)
        self.assertEqual(len(self.events), 2)

    def test_overflow_is_reported_and_drains(self):
        self.f.submit(1, [(1, 1), (2, 1), (3, 1), (4, 1)], 100)
        self.ticks(9)
        self.assertIn(('overflow',1),self.f.outcomes); self.assertFalse(self.events)
        self.assertFalse(self.f.jobs)

    def test_expiry_after_partial_application(self):
        self.f.submit(1, [(1, 1), (2, 1)], 2)
        self.ticks(4, now=1); self.assertEqual(len(self.events), 1)
        self.ticks(3, now=3); self.assertFalse(self.f.jobs)
        self.assertEqual(len(self.events), 1)

    def test_snapshot_and_live_generation(self):
        self.f.submit(1, [(1, 1), (2, 1)], 100)
        self.ticks(3); self.live.remove((1,1)); self.live.add((1,2))
        self.ticks(4)
        self.assertEqual(self.events, [(1,1,(2,1))])
        self.assertIn(('stale_target',1,(1,1)), self.f.outcomes)

    def test_callback_reentry_is_blocked(self):
        self.f.submit(1, [(1,1)], 100); self.ticks(2)
        def callback(*e): self.assertEqual(self.s.tick(0,self.live,self.cb), [])
        self.s.tick(0,self.live,callback)
        self.assertIn(('returned',1,(1,1)),self.f.outcomes)

    def test_callback_exception_before_or_after_side_effect_unknown(self):
        for side_effect in (False, True):
            s=Scheduler(1,1); f=Field(1,2); s.add(f); f.submit(1,[(1,1)],100); events=[]
            s.tick(0,self.live,self.cb); s.tick(0,self.live,self.cb)
            def fail(*e):
                if side_effect: events.append(e)
                raise RuntimeError('interrupted')
            s.tick(0,self.live,fail)
            for _ in range(3): s.tick(0,self.live,self.cb)
            self.assertIn(('unknown',1,(1,1)),f.outcomes)
            self.assertEqual(len(events), int(side_effect)); self.assertFalse(f.jobs)

    def test_after_return_recorded_not_retried(self):
        self.f.submit(1, [(1,1)], 100); self.ticks(8)
        self.assertEqual(len(self.events), 1)
        self.assertIn(('returned',1,(1,1)),self.f.outcomes)

    def test_max_jobs_and_fields(self):
        for p in (1,2,3): self.assertTrue(self.f.submit(p, [],100))
        self.assertFalse(self.f.submit(4, [],100)); self.assertTrue(self.s.add(Field(2,1)))
        self.assertFalse(self.s.add(Field(3,1)))

    def test_entry_exit_policy_is_only_hypothetical(self):
        snap = [(1,1)]; self.f.submit(1,snap,100)
        # Position is deliberately not modelled: leaving does not remove a live target.
        self.ticks(6); self.assertEqual(self.events,[(1,1,(1,1))])

if __name__ == '__main__': unittest.main(verbosity=2)
