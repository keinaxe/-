"""Synthetic gap policy, not a measurement of the engine."""
import unittest
from model import Controller, Phase, Ref, Sample, ROLES
from evidence_check import classify
from test_evidence_check import fixture
from simulated_export import export_simulated_pass, InvalidSnapshot
R={r:Ref(r,1) for r in ROLES}
def s():return {r:Sample(R[r],100.0) for r in ROLES}
def setup(**kw):
    c=Controller(**kw);assert c.start(True,R,0);assert c.begin_window(s(),1);assert c.end_window(s(),4);return c
class GapTests(unittest.TestCase):
    def test_zero_and_boundary_gap_accepted(self):
        for gap in (0,0.25):
            c=setup();self.assertTrue(c.begin_window(s(),4+gap));self.assertTrue(c.end_window(s(),7+gap));self.assertEqual(c.phase,Phase.PASS)
    def test_long_gap_incomplete(self):
        c=setup();self.assertFalse(c.begin_window(s(),4.250001));self.assertEqual((c.phase,c.reason),(Phase.INCOMPLETE,'GAP_TOO_LONG'))
    def test_hours_long_unobserved_gap_not_pass(self):
        c=setup();self.assertFalse(c.begin_window(s(),3604));self.assertEqual(c.phase,Phase.INCOMPLETE)
    def test_negative_bad_and_bool_max_gap(self):
        for gap in (-1,True,float('nan')):
            with self.assertRaises(ValueError):Controller(max_gap=gap)
    def test_gap_event_still_fail(self):
        c=setup();c.damage_event(R['ally'],None,4.125);self.assertEqual((c.phase,c.reason),(Phase.FAIL,'DAMAGE_EVENT'))
    def test_synthetic_classifier_long_gap_incomplete(self):
        x=fixture();x['windows'][1]['start']=4.5;x['windows'][1]['end']=7.5;self.assertEqual(classify(x),('INCOMPLETE','GAP_TOO_LONG'))
    def test_config_mismatch_export_rejected(self):
        c=setup(max_gap=1);self.assertTrue(c.begin_window(s(),4.5));self.assertTrue(c.end_window(s(),7.5))
        with self.assertRaises(InvalidSnapshot):export_simulated_pass(c)
    def test_undelivered_short_gap_event_cannot_be_seen(self):
        c=setup();c.begin_window(s(),4.125);c.end_window(s(),7.125)
        # The model cannot detect an event that was not supplied during this gap.
        self.assertEqual(c.phase,Phase.PASS)
if __name__=='__main__':unittest.main()
