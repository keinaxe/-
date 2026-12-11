"""OFFLINE regression over captured engine evidence, NOT another engine run."""
import pathlib, unittest
from analyse_log import analyse
E=pathlib.Path(__file__).with_name('evidence')

class EvidenceTests(unittest.TestCase):
    def r(self,name):return analyse(E/(name+'.pld'))
    def test_all_logs_complete_and_sources_local(self):
        for p in E.glob('*.pld'):
            with self.subTest(log=p.name):
                r=analyse(p)
                self.assertTrue(r['normal_end']); self.assertEqual(r['foreign_source_events'],0)
                self.assertEqual(r['snapshot_foreign_labels'],0)
                self.assertEqual(r['call_attempts'],r['call_returns'])
                self.assertTrue(all(n==1 for n in r['in_call_events_per_attempt']))
                self.assertEqual(r['after_clean'][0]['leftover'],'0')
                self.assertEqual(r['after_clean'][0]['pulseRef'],'false')
                self.assertEqual(r['after_clean'][0]['lifeRef'],'false')
    def test_positive_control(self):
        r=self.r('r2-control'); self.assertEqual(r['outside_call_values'],{'11.000':8})
        self.assertEqual(r['call_attempts'],0)
        self.assertEqual(r['targets_end'][0]['hp'],'4912.000')
    def test_zero_dice_is_not_a_working_flame(self):
        for name in ['r1-A','r1-B','r2-A','r2-B','r2-autoA']:
            r=self.r(name); self.assertEqual((r['attacks'],r['damage_events'],r['call_attempts']),(0,0,0))
        self.assertEqual(self.r('r2-A')['orders'][0]['accepted'],'false')
    def test_native_plus_script_events_remain(self):
        for name in ['r1-C','r2-C','r2-autoC']:
            r=self.r(name); self.assertEqual(r['outside_call_values'],{'1.000':8})
            self.assertEqual(r['in_call_values'],{'57.500':40})
        self.assertEqual(self.r('r2-D')['outside_call_values'],{'1.000':8})
    def test_removal_does_not_match_instant_invalid_model(self):
        for tag in ['r1','r2']:
            a=self.r(tag+'-N1'); self.assertEqual(a['call_attempts'],33)
            self.assertEqual(a['pulse_end'][0]['calls'],'5')
            b=self.r(tag+'-N2a'); self.assertEqual(b['call_attempts'],5)
            self.assertEqual(b['pulse_end'][0]['aborted'],'0')
            self.assertEqual(b['before_clean'][0]['pulseRef'],'true')
            self.assertEqual(b['before_clean'][0]['lifeRef'],'true')
        self.assertEqual(self.r('r2-N2a')['before_clean'][0]['heroSlotSaved'],'true')
    def test_retire_cleans_before_manual_finish(self):
        for tag in ['r1','r2']:
            r=self.r(tag+'-N2b'); self.assertEqual(r['call_attempts'],1)
            for key in ['pulseRef','lifeRef','heroSlot']:
                self.assertEqual(r['before_clean'][0][key],'false')
    def test_budget_counts_not_native_enum_bound(self):
        for tag in ['r1','r2']:
            for n,calls in [(63,504),(64,512),(65,512)]:
                r=self.r(f'{tag}-cap{n}'); self.assertEqual(r['call_attempts'],calls)
                self.assertEqual(r['damage_events'],calls+8)
                self.assertTrue(all(int(x['saved'])==min(n,64) for x in r['pulse_end']))
        self.assertEqual(self.r('r2-cap65')['targets_end'][-1]['hp'],'5000.000')
    def test_zero_hp_loss_still_has_zero_damage_events(self):
        r=self.r('z1-zeroNegOn')
        self.assertEqual(r['outside_call_values'],{'0.000':8})
        self.assertEqual(r['in_call_values'],{'57.500':40})
        self.assertTrue(all(x['hp']=='4540.000' for x in r['targets_end']))
        r=self.r('z1-zeroNegOff'); self.assertEqual(r['zero'],8)
        self.assertTrue(all(x['hp']=='5000.000' for x in r['targets_end']))
    def test_zero_sides_still_deals_native_one(self):
        for name in ['z1-zeroSidesOn','z1-zeroSidesOff']:
            self.assertEqual(self.r(name)['outside_call_values'],{'1.000':8})

if __name__=='__main__':unittest.main()
