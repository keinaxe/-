"""Synthetic adversarial interleavings; no claim that Warcraft runs concurrently."""
import unittest
from lifecycle_model import Model

class WatchdogCounterexamples(unittest.TestCase):
    def test_injected_watchdog_cannot_cancel_a_still_running_action(self):
        m=Model(slots=1,items=2,seen=2,quota=1);token=m.open();m.begin(token,1)
        target=(4,1);m.offer(token,1,target,9);effects=[]
        def action(*args):
            self.assertTrue(m.watchdog())
            self.assertTrue(m.failstop)
            effects.append('effect-after-watchdog')
        m.tick(0,{target},action)
        # One physical attempt is now counted both unknown and returned; callback
        # resumed after the injection, so neither metric establishes atomicity.
        self.assertEqual(effects,['effect-after-watchdog'])
        self.assertEqual((m.attempts,m.unknown,m.returned),(1,1,1))
        self.assertIsNone(m.open())
    def test_injected_watchdog_allows_cleanup_before_callback_returns(self):
        m=Model(slots=1,items=1,seen=1,quota=1);token=m.open();m.begin(token,1)
        target=(4,1);m.offer(token,1,target,9);observed=[]
        def action(*args):
            self.assertTrue(m.watchdog())
            for _ in range(4): m.tick(0,{target},lambda *x:None)
            observed.append((m.valid(token),m.slots[0].active))
        m.tick(0,{target},action)
        self.assertEqual(observed,[(False,False)])
        self.assertEqual((m.unknown,m.returned),(1,1))
    def test_callback_fail_after_effect_is_not_retried(self):
        m=Model(slots=1,items=1,seen=1,quota=1);token=m.open();m.begin(token,1)
        target=(4,1);m.offer(token,1,target,9);effects=[]
        def action(*args):
            effects.append('effect');raise RuntimeError('unknown outcome')
        m.tick(0,{target},action)
        for _ in range(5):m.tick(0,{target},lambda *args:effects.append('retry'))
        self.assertEqual(effects,['effect']);self.assertTrue(m.failstop);self.assertEqual((m.unknown,m.returned),(1,0))
if __name__=='__main__':unittest.main()
