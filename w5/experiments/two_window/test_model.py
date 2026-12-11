import math, unittest
from model import Controller, Phase, Ref, Sample, ROLES, float32

REFS = {r:Ref(r,1) for r in ROLES}
def samples(h=100.0,e=5000.0,a=5000.0):
    return {r:Sample(REFS[r],hp) for r,hp in zip(ROLES,(h,e,a))}
def ready():
    c=Controller(); assert c.start(True, REFS, 0); return c
class TwoWindow(unittest.TestCase):
    def test_two_windows_same_session(self):
        c=ready(); self.assertTrue(c.begin_window(samples(),1)); self.assertTrue(c.end_window(samples(),4)); self.assertEqual(c.phase,Phase.GAP)
        self.assertTrue(c.begin_window(samples(),4.1)); self.assertTrue(c.end_window(samples(),7.1)); self.assertEqual((c.phase,c.reason),(Phase.PASS,'NEGATIVE_OBSERVATION'))
        self.assertEqual([w.events for w in c.windows],[dict.fromkeys(ROLES,0)]*2)
    def test_fractional_change_no_rounding(self):
        c=ready(); c.begin_window(samples(),1); c.end_window(samples(e=4999.75),4)
        self.assertEqual((c.phase,c.reason),(Phase.FAIL,'HP_CHANGED')); self.assertTrue(c.windows[0].changed['enemy'])
    def test_float32_resolution_limit(self):
        a=5000.0; b=5000.000001; self.assertNotEqual(a,b); self.assertEqual(float32(a),float32(b))
        c=ready(); c.begin_window(samples(e=float32(a)),1); c.end_window(samples(e=float32(b)),4)
        self.assertEqual(c.phase,Phase.GAP)  # lost before observation, not proof of no change
    def test_early_damage(self):
        c=ready(); c.damage_event(REFS['enemy'],None,.1); self.assertEqual((c.phase,c.early_events),(Phase.FAIL,1))
    def test_window_damage(self):
        c=ready(); c.begin_window(samples(),1); c.damage_event(REFS['ally'],REFS['hero'],2)
        self.assertEqual(c.phase,Phase.FAIL); self.assertEqual(c.windows[0].events['ally'],1)
    def test_hero_damage_second_window(self):
        c=ready(); c.begin_window(samples(),1); c.end_window(samples(),4); c.begin_window(samples(),5); c.damage_event(REFS['hero'],None,6)
        self.assertEqual((c.phase,c.windows[1].events['hero']),(Phase.FAIL,1))
    def test_gap_damage(self):
        c=ready(); c.begin_window(samples(),1); c.end_window(samples(),4); c.damage_event(REFS['ally'],None,4.2); self.assertEqual((c.phase,c.gap_events),(Phase.FAIL,1))
    def test_gap_hp_changed(self):
        c=ready(); c.begin_window(samples(),1); c.end_window(samples(),4); c.begin_window(samples(h=99.9),4.1); self.assertEqual(c.reason,'GAP_HP_CHANGED')
    def test_missing_ref(self):
        c=ready(); c.begin_window(samples(),1); s=samples(); del s['ally']; c.end_window(s,4); self.assertEqual(c.phase,Phase.INCOMPLETE)
    def test_replaced_ref_or_generation(self):
        for ref in (Ref('intruder',1), Ref('ally',2)):
            c=ready(); c.begin_window(samples(),1); s=samples();s['ally']=Sample(ref,5000);c.end_window(s,4);self.assertEqual(c.reason,'REF_MISSING_OR_REPLACED')
    def test_nan_and_death(self):
        for hp in (math.nan,math.inf,0.4):
            c=ready(); c.begin_window(samples(e=hp),1); self.assertEqual(c.reason,'HP_INVALID')
    def test_timeout_abort(self):
        c=ready(); c.begin_window(samples(),1); c.timeout(); self.assertEqual(c.phase,Phase.INCOMPLETE)
        d=ready(); d.abort(); self.assertEqual(d.phase,Phase.ABORTED)
    def test_overflow_batch(self):
        c=Controller(log_cap=1); c.start(True, REFS,0); c.begin_window(samples(),1); c.damage_batch([(REFS['enemy'],None),(REFS['ally'],None)],2)
        self.assertEqual((c.phase,c.reason,c.overflow,len(c.records)),(Phase.INCOMPLETE,'OVERFLOW',1,1))
    def test_repeat_start_and_cleanup_own_only(self):
        c=ready(); self.assertFalse(c.start(True, REFS,.1)); foreign=Ref('foreign',1); c.abort()
        removed=c.cleanup(); self.assertEqual(set(removed),set(REFS.values())); self.assertNotIn(foreign,removed); self.assertEqual(c.cleanup(),())
    def test_premature_cleanup_noop(self):
        c=ready(); self.assertEqual(c.cleanup(),()); self.assertFalse(c.cleaned)
    def test_unexpected_target(self):
        c=ready(); c.begin_window(samples(),1); c.damage_event(Ref('other',1),None,2); self.assertEqual(c.reason,'UNKNOWN_TARGET')
    def test_bad_preflight_duplicate(self):
        c=Controller(); self.assertFalse(c.start(False,REFS,0)); self.assertEqual(c.phase,Phase.INCOMPLETE)
        d=Controller(); refs=dict(REFS);refs['ally']=refs['enemy'];self.assertFalse(d.start(True,refs,0));self.assertEqual(d.reason,'REFS_INVALID')
    def test_duplicate_identity_different_generation(self):
        d=Controller(); refs=dict(REFS);refs['ally']=Ref('enemy',2);self.assertFalse(d.start(True,refs,0));self.assertEqual(d.reason,'REFS_INVALID')
    def test_observation_before_setup_is_invisible(self):
        c=Controller(); c.damage_event(REFS['enemy'],None,-1); self.assertEqual(c.total_events,0)
        c.start(True,REFS,0);c.begin_window(samples(),1);c.end_window(samples(),4);c.begin_window(samples(),4);c.end_window(samples(),7);self.assertEqual(c.phase,Phase.PASS)
    def test_ownership_is_declared_not_verified(self):
        fake=dict(REFS);fake['ally']=Ref('foreign',1);c=Controller();self.assertTrue(c.start(True,fake,0));c.abort();self.assertIn(fake['ally'],c.cleanup())
    def test_clock_short_late_reverse(self):
        for at,reason in ((3.9,'SHORT_WINDOW'),(4.3,'LATE_CALLBACK'),(.5,'CLOCK_INVALID')):
            c=ready();c.begin_window(samples(),1);c.end_window(samples(),at);self.assertEqual((c.phase,c.reason),(Phase.INCOMPLETE,reason))
    def test_pass_is_limited_to_observations(self):
        c=ready();c.begin_window(samples(),1);c.end_window(samples(),4);c.begin_window(samples(),4);c.end_window(samples(),7)
        # An unreported intermediate event/temporary HP change leaves the same inputs and result.
        self.assertEqual(c.phase,Phase.PASS)
    def test_pass_and_terminal_immutable(self):
        c=ready();c.begin_window(samples(),1);c.end_window(samples(),4);c.begin_window(samples(),4);c.end_window(samples(),7);c.abort();c.damage_event(REFS['enemy'],None,8);self.assertEqual(c.phase,Phase.PASS)
if __name__=='__main__':unittest.main()
