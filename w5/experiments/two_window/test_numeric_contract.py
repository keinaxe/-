import math, unittest
from model import Controller, Phase, Ref, Sample, ROLES
R={r:Ref(r,1) for r in ROLES}
def samples():return {r:Sample(R[r],100.0) for r in ROLES}
def ready():
    c=Controller();assert c.start(True,R,0);return c
class NumericContract(unittest.TestCase):
    def test_invalid_config_rejected(self):
        for duration,cap in [(True,1),(math.inf,1),(10**400,1),(0,1),(3,True),(3,1.5),(3,0)]:
            with self.subTest(duration=duration,cap=cap):
                with self.assertRaises(ValueError): Controller(duration,cap)
    def test_bigint_clock_incomplete_not_exception(self):
        c=ready();self.assertFalse(c.begin_window(samples(),10**400));self.assertEqual((c.phase,c.reason),(Phase.INCOMPLETE,'CLOCK_INVALID'))
    def test_bigint_hp_incomplete_not_exception(self):
        c=ready();v=samples();v['hero']=Sample(R['hero'],10**400);self.assertFalse(c.begin_window(v,1));self.assertEqual(c.reason,'HP_INVALID')
    def test_bad_ref_mapping_incomplete(self):
        for refs in (None,[],3,'bad'):
            c=Controller();self.assertFalse(c.start(True,refs,0));self.assertEqual(c.reason,'REFS_INVALID')
    def test_bad_sample_mapping_incomplete(self):
        for v in (None,[],3,'bad'):
            c=ready();self.assertFalse(c.begin_window(v,1));self.assertEqual(c.reason,'SAMPLE_MISSING')
    def test_bad_end_mapping_incomplete(self):
        c=ready();c.begin_window(samples(),1);self.assertFalse(c.end_window(None,4));self.assertEqual(c.reason,'SAMPLE_MISSING')
    def test_invalid_time_does_not_log_events(self):
        c=ready();c.begin_window(samples(),1);c.damage_event(R['ally'],None,10**400);self.assertEqual((c.reason,c.total_events),('CLOCK_INVALID',0))
if __name__=='__main__':unittest.main()
