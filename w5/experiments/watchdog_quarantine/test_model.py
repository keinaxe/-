import unittest
import copy
from model import Quarantine
class Tests(unittest.TestCase):
    def test_normal_return_and_idempotent_cleanup(self):
        m=Quarantine();self.assertTrue(m.start());self.assertFalse(m.cleanup());self.assertTrue(m.returned_from_action())
        self.assertEqual((m.attempts,m.returned,m.unknown),(1,1,0));self.assertTrue(m.cleanup());self.assertFalse(m.cleanup())
    def test_timeout_never_clears_inflight_or_restarts(self):
        m=Quarantine();m.start();self.assertTrue(m.timeout());self.assertFalse(m.timeout())
        for _ in range(100):self.assertFalse(m.cleanup());self.assertFalse(m.start())
        self.assertTrue(m.inflight);self.assertEqual((m.unknown,m.returned),(1,0))
    def test_timeout_late_return_is_diagnostic_not_second_outcome(self):
        m=Quarantine();m.start();m.timeout();effects=[];effects.append('after timeout')
        self.assertTrue(m.returned_from_action());self.assertEqual(effects,['after timeout'])
        self.assertEqual((m.attempts,m.unknown,m.returned,m.late_returns),(1,1,0,1));self.assertTrue(m.cleanup())
        self.assertFalse(m.returned_from_action());self.assertFalse(m.start())
    def test_exception_before_or_after_effect_remains_unknown(self):
        for effect in (False,True):
            m=Quarantine();m.start();effects=[]
            if effect:effects.append(1)
            self.assertTrue(m.exception_from_action());self.assertEqual(m.phase,'UNKNOWN')
            self.assertEqual((m.unknown,m.returned),(1,0));self.assertEqual(len(effects),int(effect));self.assertTrue(m.cleanup())
    def test_exception_after_timeout_does_not_double_count_unknown(self):
        m=Quarantine();m.start();m.timeout();self.assertTrue(m.exception_from_action());self.assertEqual(m.unknown,1)
        self.assertTrue(m.cleanup());self.assertFalse(m.exception_from_action())
    def test_invalid_initial_events_do_not_change_state(self):
        m=Quarantine();self.assertFalse(m.timeout());self.assertFalse(m.cleanup());self.assertFalse(m.returned_from_action());self.assertFalse(m.exception_from_action())
        self.assertEqual((m.phase,m.attempts,m.unknown,m.returned),('IDLE',0,0,0))
    def test_bounded_event_sequence_invariants(self):
        actions=('start','timeout','returned_from_action','exception_from_action','cleanup')
        nodes=0
        def visit(m,depth):
            nonlocal nodes
            nodes+=1
            self.assertLessEqual(m.returned+m.unknown,m.attempts)
            self.assertLessEqual(m.late_returns,m.unknown)
            self.assertFalse(m.cleaned and m.inflight)
            if m.failstop:self.assertNotEqual(m.phase,'RETURNED')
            if depth:
                for action in actions:
                    n=copy.deepcopy(m);getattr(n,action)();visit(n,depth-1)
        visit(Quarantine(),6)
        self.assertEqual(nodes,19531)
    def test_returned_does_not_prove_effect_occurred(self):
        m=Quarantine();m.start();effects=[];m.returned_from_action()
        self.assertEqual(effects,[]);self.assertEqual(m.returned,1)
if __name__=='__main__':unittest.main()
