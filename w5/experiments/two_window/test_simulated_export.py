import unittest
from model import Controller, Phase, Ref, Sample, ROLES
from evidence_check import classify
from simulated_export import export_simulated_pass, InvalidSnapshot
R={r:Ref(r,1) for r in ROLES}
def s():return {r:Sample(R[r],100.0) for r in ROLES}
def done():
    c=Controller();assert c.start(True,R,0);assert c.begin_window(s(),1);assert c.end_window(s(),4);assert c.begin_window(s(),4);assert c.end_window(s(),7);return c
class SimulatedBridge(unittest.TestCase):
    def test_success(self):
        data=export_simulated_pass(done());self.assertEqual(classify(data),('PASS','NEGATIVE_OBSERVATION'));self.assertIn('SYNTHETIC',data['origin'])
    def test_refuses_setup_gap_fail_abort(self):
        for state in ('setup','gap','fail','abort'):
            c=Controller();c.start(True,R,0)
            if state=='gap':c.begin_window(s(),1);c.end_window(s(),4)
            elif state=='fail':c.damage_event(R['ally'],None,.1)
            elif state=='abort':c.abort()
            with self.subTest(state=state),self.assertRaises(InvalidSnapshot):export_simulated_pass(c)
    def test_refuses_mutated_counter(self):
        c=done();c.total_events=1
        with self.assertRaises(InvalidSnapshot):export_simulated_pass(c)
    def test_refuses_record_counter_disagreement(self):
        c=done();c.records.append(('WINDOW1','enemy','hero'))
        with self.assertRaises(InvalidSnapshot):export_simulated_pass(c)
    def test_refuses_inconsistent_changed_flag(self):
        c=done();c.windows[0].changed['ally']=True
        with self.assertRaises(InvalidSnapshot):export_simulated_pass(c)
    def test_nondefault_window_duration_cannot_be_misreported(self):
        c=Controller(duration=5.0);c.start(True,R,0);c.begin_window(s(),1);c.end_window(s(),6);c.begin_window(s(),6);c.end_window(s(),11)
        self.assertEqual(c.phase,Phase.PASS)
        with self.assertRaises(InvalidSnapshot):export_simulated_pass(c)
    def test_refuses_mutated_hp(self):
        c=done();c.windows[1].after['ally']=99.9
        with self.assertRaises(InvalidSnapshot):export_simulated_pass(c)
    def test_refuses_missing_sample(self):
        c=done();del c.windows[0].before['ally']
        with self.assertRaises(InvalidSnapshot):export_simulated_pass(c)
    def test_refuses_bad_window_times(self):
        c=done();c.windows[0].ended_at=3.0
        with self.assertRaises(InvalidSnapshot):export_simulated_pass(c)
    def test_export_is_copy_not_live_reference(self):
        c=done();data=export_simulated_pass(c);data['windows'][0]['before']['hero']['hp']=55
        self.assertEqual(c.windows[0].before['hero'],100.0)
    def test_changed_refs_before_sampling_is_incomplete(self):
        c=Controller();c.start(True,R,0);c.refs['hero']=Ref('fabricated',9)
        self.assertFalse(c.begin_window(s(),1));self.assertEqual((c.phase,c.reason),(Phase.INCOMPLETE,'REGISTERED_REFS_CHANGED'))
    def test_changed_refs_before_event_is_incomplete(self):
        c=Controller();c.start(True,R,0);c.refs['hero']=Ref('fabricated',9);c.damage_event(R['ally'],None,0.5)
        self.assertEqual((c.phase,c.reason),(Phase.INCOMPLETE,'REGISTERED_REFS_CHANGED'))
    def test_changed_registration_rejected(self):
        c=done();c.refs['hero']=Ref('fabricated',9)
        with self.assertRaises(InvalidSnapshot):export_simulated_pass(c)
    def test_changed_captured_identity_rejected(self):
        c=done();c.windows[0].before_samples['hero']=Sample(Ref('fabricated',9),100.0)
        with self.assertRaises(InvalidSnapshot):export_simulated_pass(c)
    def test_snapshot_values_unchanged_after_input_mapping_mutated(self):
        c=Controller();c.start(True,R,0);v=s();c.begin_window(v,1);v['hero']=Sample(Ref('wrong',9),20.0)
        self.assertEqual(c.windows[0].before_samples['hero'],Sample(R['hero'],100.0))
    def test_in_process_complete_forgery_remains_possible(self):
        c=done();ref=Ref('fabricated',9);c.refs['hero']=ref
        c.registered=tuple((r,ref if r=='hero' else obj) for r,obj in c.registered)
        for w in c.windows:
            w.before_samples['hero']=Sample(ref,100.0);w.after_samples['hero']=Sample(ref,100.0)
        # Mutable Python objects are not signed, and this is not game evidence.
        self.assertEqual(classify(export_simulated_pass(c))[0],'PASS')
    def test_hidden_intermediate_event_remains_undetectable(self):
        c=done();self.assertEqual(classify(export_simulated_pass(c))[0],'PASS')
        # Neither exporter nor classifier can detect an event never delivered to this model.
if __name__=='__main__':unittest.main()
