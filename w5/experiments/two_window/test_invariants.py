"""Deterministic model invariants only; this is not an engine trace."""
from copy import deepcopy
from itertools import product
import unittest
from model import Controller, Phase, Ref, Sample, ROLES
R={r:Ref(r,1) for r in ROLES}
def sample():return {r:Sample(R[r],100.0) for r in ROLES}
def ready():
    c=Controller();assert c.start(True,R,0.0);return c
class Invariants(unittest.TestCase):
    def test_generation_bool_and_float_cannot_alias_integer(self):
        for invalid in (True,1.0):
            c=ready();v=sample();v['hero']=Sample(Ref('hero',invalid),100.0)
            self.assertFalse(c.begin_window(v,1));self.assertEqual((c.phase,c.reason),(Phase.INCOMPLETE,'REF_MISSING_OR_REPLACED'))
    def test_invalid_event_ref_generation_is_not_real_ref(self):
        for invalid in (True,1.0):
            c=ready();c.begin_window(sample(),1);c.damage_event(Ref('ally',invalid),None,2)
            self.assertEqual((c.phase,c.reason),(Phase.INCOMPLETE,'EVENT_INVALID'));self.assertEqual(c.total_events,0)
    def test_each_ref_fractional_changes_in_both_windows(self):
        for window,role in product((1,2),ROLES):
            c=ready();c.begin_window(sample(),1)
            if window==2:
                c.end_window(sample(),4);c.begin_window(sample(),4.1);end=7.1
            else:end=4
            v=sample();v[role]=Sample(R[role],99.75);c.end_window(v,end)
            self.assertEqual((c.phase,c.reason),(Phase.FAIL,'HP_CHANGED'))
            self.assertTrue(c.windows[window-1].changed[role])
    def test_bounded_enumeration_terminal_and_pass_invariants(self):
        actions=('begin','end','event','timeout','abort','cleanup','restart')
        root=ready();visited=0;passes=0
        def visit(c,depth,t):
            nonlocal visited,passes
            visited+=1
            if c.phase==Phase.PASS:
                passes+=1
                self.assertEqual(c.reason,'NEGATIVE_OBSERVATION')
                self.assertEqual(c.total_events,0)
                for w in c.windows:
                    self.assertEqual(set(w.before),set(ROLES));self.assertEqual(w.before,w.after)
                    self.assertTrue(all(not changed for changed in w.changed.values()))
            if depth==0:return
            for action in actions:
                n=deepcopy(c);prev=n.phase
                now=t
                if action=='begin' and n.phase==Phase.GAP:
                    now=n.windows[0].ended_at
                if action=='end' and n.phase in (Phase.WINDOW1,Phase.WINDOW2):
                    index=0 if n.phase==Phase.WINDOW1 else 1
                    now=max(t,n.windows[index].started_at+3.0)
                if action=='begin':n.begin_window(sample(),now)
                elif action=='end':n.end_window(sample(),now)
                elif action=='event':n.damage_event(R['ally'],None,t)
                elif action=='timeout':n.timeout()
                elif action=='abort':n.abort()
                elif action=='cleanup':
                    out=n.cleanup();self.assertTrue(set(out)<=set(R.values()))
                else:self.assertFalse(n.start(True,R,t))
                if prev in (Phase.PASS,Phase.FAIL,Phase.INCOMPLETE,Phase.ABORTED):self.assertEqual(n.phase,prev)
                visit(n,depth-1,now+1.0)
        visit(root,6,1.0)
        self.assertGreater(visited,10000);self.assertGreater(passes,0)
if __name__=='__main__':unittest.main()
