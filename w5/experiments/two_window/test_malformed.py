"""Malformed-observation tests: a model is not a validation layer for real handles."""
import math, unittest
from model import Controller, Phase, Ref, Sample, ROLES
R={r:Ref(r,1) for r in ROLES}
def samples(): return {r:Sample(R[r],100.0) for r in ROLES}
def ready():
    c=Controller();assert c.start(True,R,0.0);return c
class InvalidData(unittest.TestCase):
    def test_truthy_preflight_is_not_confirmation(self):
        for value in ('yes',1,[],None):
            c=Controller();self.assertFalse(c.start(value,R,0));self.assertEqual((c.phase,c.reason),(Phase.INCOMPLETE,'PREFLIGHT'))
    def test_invalid_clock_is_incomplete(self):
        for value in (None,'1',True,math.nan,math.inf):
            c=ready();self.assertFalse(c.begin_window(samples(),value));self.assertEqual((c.phase,c.reason),(Phase.INCOMPLETE,'CLOCK_INVALID'))
    def test_invalid_hp_is_incomplete(self):
        for value in (None,'100',True,math.nan,math.inf):
            c=ready();values=samples();values['ally']=Sample(R['ally'],value);self.assertFalse(c.begin_window(values,1));self.assertEqual(c.reason,'HP_INVALID')
    def test_missing_or_wrong_sample_is_incomplete(self):
        c=ready();values=samples();values['ally']=None;self.assertFalse(c.begin_window(values,1));self.assertEqual(c.reason,'REF_MISSING_OR_REPLACED')
    def test_nonboolean_validity_is_not_confirmation(self):
        for value in ('yes',1,None,False):
            c=ready();v=samples();v['hero']=Sample(R['hero'],100,value);self.assertFalse(c.begin_window(v,1));self.assertEqual(c.reason,'REF_MISSING_OR_REPLACED')
    def test_invalid_generations(self):
        for gen in (True,'1',-1):
            c=Controller();r=dict(R);r['ally']=Ref('ally',gen);self.assertFalse(c.start(True,r,0));self.assertEqual(c.reason,'REFS_INVALID')
    def test_malformed_batch_is_atomic(self):
        for bad in ([(R['ally'],None),('not a ref',None)],[(R['ally'],None),(R['enemy'],)],[(R['ally'],None),(R['enemy'],'bad')]):
            c=ready();c.begin_window(samples(),1);c.damage_batch(bad,2)
            self.assertEqual((c.phase,c.reason,c.total_events,len(c.records)),(Phase.INCOMPLETE,'EVENT_INVALID',0,0))
    def test_nonlist_event_batch_is_invalid(self):
        for value in (None, (), ((R['ally'],None),)):
            c=ready();c.begin_window(samples(),1);c.damage_batch(value,2);self.assertEqual(c.reason,'EVENT_INVALID')
    def test_empty_event_batch_is_noop(self):
        c=ready();c.begin_window(samples(),1);c.damage_batch([],2);self.assertEqual(c.phase,Phase.WINDOW1)
if __name__=='__main__':unittest.main()
