"""Synthetic cross-check; not engine validation or authenticity testing."""
import random, unittest
from model import Controller, Ref, Sample, ROLES
from evidence_check import classify
from simulated_export import export_simulated_pass, InvalidSnapshot
class BridgeProperties(unittest.TestCase):
    def test_500_valid_synthetic_sessions(self):
        rnd=random.Random(1262027)
        for k in range(500):
            refs={r:Ref(r+str(k),k) for r in ROLES}
            hp={r:rnd.uniform(1,100000) for r in ROLES}
            samples={r:Sample(refs[r],hp[r]) for r in ROLES}
            start=rnd.randrange(0,10000)/8.0
            c=Controller();self.assertTrue(c.start(True,refs,start))
            self.assertTrue(c.begin_window(samples,start+1));self.assertTrue(c.end_window(samples,start+4))
            self.assertTrue(c.begin_window(samples,start+4));self.assertTrue(c.end_window(samples,start+7))
            data=export_simulated_pass(c);self.assertEqual(classify(data),('PASS','NEGATIVE_OBSERVATION'))
            self.assertEqual(data['windows'][1]['after']['hero']['hp'],hp['hero'])
    def test_binary_float_boundary_gives_incomplete(self):
        refs={r:Ref(r,0) for r in ROLES};samples={r:Sample(refs[r],100.) for r in ROLES}
        c=Controller();c.start(True,refs,123.7);c.begin_window(samples,124.7);c.end_window(samples,127.7);c.begin_window(samples,127.7)
        self.assertLess(130.7-127.7,3.0);self.assertFalse(c.end_window(samples,130.7));self.assertEqual(c.reason,'SHORT_WINDOW')
    def test_model_pass_does_not_mean_no_hidden_events(self):
        refs={r:Ref(r,0) for r in ROLES};samples={r:Sample(refs[r],100.) for r in ROLES}
        c=Controller();c.start(True,refs,0);c.begin_window(samples,1);c.end_window(samples,4);c.begin_window(samples,4);c.end_window(samples,7)
        # Hypothetical event never supplied; neither model nor independent classifier sees it.
        self.assertEqual(classify(export_simulated_pass(c))[0],'PASS')
if __name__=='__main__':unittest.main()
