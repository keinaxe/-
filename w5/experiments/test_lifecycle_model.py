import unittest
from lifecycle_model import Model

class Lifecycle(unittest.TestCase):
    def setUp(self):
        self.m=Model(); self.t=self.m.open(); self.assertTrue(self.m.begin(self.t,1))
        self.live={(4,1),(4,2)}; self.e=[]
    def step(self,n=1,now=0):
        for _ in range(n): self.m.tick(now,self.live,lambda *e:self.e.append(e))
    def finish(self):
        for _ in range(50): self.step()
    def test_duplicate_input_and_after_queue_drains(self):
        self.assertEqual(self.m.offer(self.t,1,(4,1),9),'ok')
        self.assertEqual(self.m.offer(self.t,1,(4,1),9),'duplicate')
        self.step(); self.assertEqual(self.m.offer(self.t,1,(4,1),9),'duplicate')
        self.assertFalse(self.m.begin(self.t,1)); self.assertEqual(len(self.e),1)
    def test_stream_no_mutable_snapshot(self):
        source=[(4,1)]; self.assertEqual(self.m.offer(self.t,1,source[0],9),'ok')
        source[0]=(4,2); self.step(); self.assertEqual(self.e[0][-1],(4,1))
    def test_bounded_log(self):
        for p in (1,2,3):
            if p>1:self.m.begin(self.t,p)
            for target in self.live:
                self.assertEqual(self.m.offer(self.t,p,target,20),'ok'); self.step(2)
        self.assertEqual(len(self.m.log),4); self.assertEqual(self.m.dropped_logs,2)
    def test_long_recycle_and_stale_token(self):
        old=self.t
        for _ in range(300):
            self.m.close(self.t); self.finish(); self.t=self.m.open(); self.assertIsNotNone(self.t)
        self.assertFalse(self.m.valid(old)); self.assertFalse(self.m.begin(old,2))
        self.assertLessEqual(sum(len(s.seen) for s in self.m.slots),12)
    def test_distinct_generation_and_full(self):
        self.assertEqual(self.m.offer(self.t,1,(4,1),9),'ok')
        self.assertEqual(self.m.offer(self.t,1,(4,2),9),'ok')
        self.assertEqual(self.m.offer(self.t,1,(7,1),9),'ok')
        self.assertEqual(self.m.offer(self.t,1,(8,1),9),'full')
    def test_removed_target_is_skipped(self):
        self.m.offer(self.t,1,(4,1),9); self.live.remove((4,1)); self.step()
        self.assertFalse(self.e); self.assertEqual(self.m.log[-1][0],'stale')
    def test_expiry_and_fairness(self):
        b=self.m.open(); self.m.begin(b,1)
        self.m.offer(self.t,1,(4,1),-1); self.m.offer(b,1,(4,2),9)
        self.step(2); self.assertEqual(self.m.expired,1); self.assertEqual(len(self.e),1)
    def test_reentry_is_ignored(self):
        self.m.offer(self.t,1,(4,1),9)
        def action(*e): self.assertEqual(self.m.tick(0,self.live,lambda *x:None),[])
        self.m.tick(0,self.live,action); self.assertEqual(self.m.returned,1)
    def test_exception_before_and_after_is_unknown(self):
        for after in (False,True):
            m=Model(); t=m.open(); m.begin(t,1); m.offer(t,1,(4,1),9); result=[]
            def action(*e):
                if after: result.append(e)
                raise ValueError()
            m.tick(0,self.live,action); self.assertEqual(m.unknown,1); self.assertTrue(m.failstop)
            for _ in range(20):m.tick(0,self.live,lambda *x:result.append(x))
            self.assertEqual(len(result),int(after)); self.assertIsNone(m.open())
    def test_watchdog_injected_failstop_then_incremental_cleanup(self):
        self.m.offer(self.t,1,(4,1),9); self.m.busy=True
        self.assertTrue(self.m.watchdog()); self.assertTrue(self.m.failstop)
        self.assertFalse(self.m.busy); self.finish()
        self.assertFalse(self.m.slots[0].active); self.assertEqual(self.m.unknown,1)

if __name__=='__main__': unittest.main(verbosity=2)
