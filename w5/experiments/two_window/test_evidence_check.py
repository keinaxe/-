import copy, math, unittest
from evidence_check import classify, load_json
ROLES=('hero','enemy','ally')
def fixture():
    refs={r:{'id':r,'generation':1} for r in ROLES}
    def sample():return {r:{**refs[r],'valid':True,'hp':100.0} for r in ROLES}
    return {'preflight':True,'log_complete':True,'refs':refs,'early_events':0,'gap_events':0,'overflow':0,'total_events':0,'unknown_events':0,'windows':[{'start':1.0,'end':4.0,'events':dict.fromkeys(ROLES,0),'before':sample(),'after':sample()},{'start':4.1,'end':7.1,'events':dict.fromkeys(ROLES,0),'before':sample(),'after':sample()}]}
class Evidence(unittest.TestCase):
    def test_complete(self):self.assertEqual(classify(fixture()),('PASS','NEGATIVE_OBSERVATION'))
    def test_claimed_pass_does_not_override_damage(self):
        x=fixture();x['claimed']='PASS';x['windows'][0]['events']['enemy']=1;self.assertEqual(classify(x),('FAIL','DAMAGE_EVENT'))
    def test_claimed_pass_cannot_override_missing_window(self):
        x=fixture();x['claimed']='PASS';x['windows'].pop();self.assertEqual(classify(x),('INCOMPLETE','WINDOW_COUNT'))
    def test_fractional_loss(self):
        x=fixture();x['windows'][1]['after']['ally']['hp']-=0.1;self.assertEqual(classify(x),('FAIL','HP_CHANGED'))
    def test_ref_mismatch(self):
        x=fixture();x['windows'][0]['before']['hero']['generation']=True;self.assertEqual(classify(x),('INCOMPLETE','REF_OR_SAMPLE'))
    def test_duplicate_identity(self):
        x=fixture();x['refs']['ally']['id']='hero';self.assertEqual(classify(x),('INCOMPLETE','REF_ALIAS'))
    def test_gap_change(self):
        x=fixture();x['windows'][1]['before']['ally']['hp']-=1;self.assertEqual(classify(x),('FAIL','GAP_HP_CHANGED'))
    def test_overflow_cannot_be_pass(self):
        x=fixture();x['overflow']=1;self.assertEqual(classify(x),('INCOMPLETE','OVERFLOW'))
    def test_event_gap_fails(self):
        x=fixture();x['gap_events']=1;self.assertEqual(classify(x),('FAIL','EARLY_OR_GAP_EVENT'))
    def test_overlap_and_bad_clock(self):
        x=fixture();x['windows'][1]['start']=3.9;x['windows'][1]['end']=6.9;self.assertEqual(classify(x),('INCOMPLETE','WINDOW_OVERLAP'))
        x=fixture();x['windows'][0]['start']=math.nan;self.assertEqual(classify(x),('INCOMPLETE','WINDOW_TIME'))
    def test_missing_log_and_invalid_counter(self):
        x=fixture();x['log_complete']=False;self.assertEqual(classify(x),('INCOMPLETE','PREFLIGHT_OR_LOG'))
        x=fixture();x['early_events']=True;self.assertEqual(classify(x),('INCOMPLETE','COUNTER'))
    def test_duplicate_json_keys_rejected(self):
        with self.assertRaises(ValueError):load_json('{"preflight":false,"preflight":true}')
    def test_nonfinite_json_rejected(self):
        for x in ('NaN','Infinity','-Infinity'):
            with self.assertRaises(ValueError):load_json('{"x":'+x+'}')
    def test_huge_numeric_input_is_incomplete(self):
        x=fixture();x['windows'][0]['start']=10**400;self.assertEqual(classify(x),('INCOMPLETE','WINDOW_TIME'))
    def test_total_event_cannot_be_ignored(self):
        x=fixture();x['total_events']=1;self.assertEqual(classify(x),('FAIL','TOTAL_EVENT'))
    def test_missing_total_or_unknown_cannot_pass(self):
        for field in ('total_events','unknown_events'):
            x=fixture();del x[field];self.assertEqual(classify(x),('INCOMPLETE','COUNTER'))
    def test_unknown_cannot_exceed_total(self):
        x=fixture();x['unknown_events']=1;self.assertEqual(classify(x),('INCOMPLETE','COUNTER_CONTRADICTION'))
    def test_unknown_in_positive_total_is_fail(self):
        x=fixture();x['unknown_events']=1;x['total_events']=1;self.assertEqual(classify(x),('FAIL','TOTAL_EVENT'))
    def test_invalid_count_types_are_incomplete(self):
        for field in ('total_events','unknown_events'):
            for value in (True,-1,1.0):
                x=fixture();x[field]=value;self.assertEqual(classify(x),('INCOMPLETE','COUNTER'))
    def test_input_cannot_prove_no_hidden_event(self):
        x=fixture();y=copy.deepcopy(x)
        # Unreported events don't change the supplied evidence and cannot be inferred.
        self.assertEqual(classify(x),classify(y));self.assertEqual(classify(x)[0],'PASS')
if __name__=='__main__':unittest.main()
