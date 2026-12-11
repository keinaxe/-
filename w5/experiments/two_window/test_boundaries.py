"""Deterministic stress and boundary tests of the offline model, not game tests."""
import math, random, unittest
from model import Controller, Phase, Ref, Sample, ROLES, float32
R={r:Ref(r,7) for r in ROLES}
def s(h=100.0,e=5000.0,a=5000.0):
    return {role:Sample(R[role],hp) for role,hp in zip(ROLES,(h,e,a))}
def setup():
    c=Controller();assert c.start(True,R,0);return c
class BoundaryTests(unittest.TestCase):
    def test_float32_adjacent_at_5000(self):
        # Exactly one IEEE-754 binary32 ULP at 5000; synthetic format, not WC3 measurement.
        self.assertEqual(float32(5000.0 + 2**-11),5000.0+2**-11)
        c=setup();c.begin_window(s(),1);c.end_window(s(e=float32(5000.0+2**-11)),4)
        self.assertEqual((c.phase,c.reason),(Phase.FAIL,'HP_CHANGED'))
    def test_half_ulp_tie_can_disappear(self):
        self.assertEqual(float32(5000.0+2**-12),5000.0)
        c=setup();c.begin_window(s(),1);c.end_window(s(e=float32(5000.0+2**-12)),4)
        self.assertEqual(c.phase,Phase.GAP)  # missing precision before input
    def test_accepted_and_rejected_time_edges(self):
        for dt,expected in ((3.0,Phase.GAP),(3.25,Phase.GAP),(3.249999,Phase.GAP),(2.999999,Phase.INCOMPLETE),(3.250001,Phase.INCOMPLETE)):
            with self.subTest(dt=dt):
                c=setup();c.begin_window(s(),1);c.end_window(s(),1+dt);self.assertEqual(c.phase,expected)
    def test_timeout_in_gap_prevents_pass(self):
        c=setup();c.begin_window(s(),1);c.end_window(s(),4);c.timeout()
        self.assertEqual((c.phase,c.reason),(Phase.INCOMPLETE,'TIMEOUT'));self.assertFalse(c.begin_window(s(),5))
    def test_abort_during_second_window(self):
        c=setup();c.begin_window(s(),1);c.end_window(s(),4);c.begin_window(s(),4.1);c.abort();self.assertEqual(c.phase,Phase.ABORTED);self.assertEqual(c.windows[1].after,{})
    def test_stale_generation_between_windows(self):
        c=setup();c.begin_window(s(),1);c.end_window(s(),4);changed=s();changed['hero']=Sample(Ref('hero',6),100)
        self.assertFalse(c.begin_window(changed,4.1));self.assertEqual(c.reason,'REF_MISSING_OR_REPLACED')
    def test_unexpected_target_and_overflow(self):
        c=Controller(log_cap=1);c.start(True,R,0);c.begin_window(s(),1);c.damage_batch([(Ref('foreign',7),None),(R['ally'],None)],2)
        self.assertEqual((c.phase,c.reason,c.overflow),(Phase.INCOMPLETE,'OVERFLOW',1));self.assertEqual(c.records[0][1],'UNKNOWN')
    def test_no_negative_observation_without_second_window(self):
        c=setup();c.begin_window(s(),1);c.end_window(s(),4);self.assertNotEqual(c.phase,Phase.PASS)
    def test_randomized_terminal_and_cleanup_invariants(self):
        rnd=random.Random(1262026)
        for _ in range(1000):
            c=setup();c.begin_window(s(),1)
            choice=rnd.randrange(6)
            if choice==0: c.damage_event(rnd.choice(tuple(R.values())),None,2)
            elif choice==1: c.end_window(s(e=4999.5),4)
            elif choice==2: c.timeout()
            elif choice==3: c.abort()
            elif choice==4: c.end_window(s(),3.99)
            else:
                changed=s();changed['hero']=Sample(Ref('hero',8),100);c.end_window(changed,4)
            original=(c.phase,c.reason);self.assertIn(c.phase,{Phase.FAIL,Phase.INCOMPLETE,Phase.ABORTED})
            self.assertFalse(c.begin_window(s(),6));c.abort();c.timeout();self.assertEqual((c.phase,c.reason),original)
            out=c.cleanup();self.assertEqual(set(out),set(R.values()));self.assertEqual(c.cleanup(),())
if __name__=='__main__': unittest.main()
