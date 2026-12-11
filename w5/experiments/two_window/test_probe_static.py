"""Static constraints only: not JASS semantic or runtime tests."""
import unittest
from pathlib import Path
P = Path(__file__).parent
class ProbeText(unittest.TestCase):
    def test_no_game_actions_or_hooks(self):
        s=(P/'offline_probe.j').read_text()+'\n'+(P/'offline_driver.j').read_text()
        for token in ('CreateUnit(', 'RemoveUnit(', 'UnitDamageTarget(', 'TriggerRegister', 'TimerStart(', 'GetWidgetLife(', 'udg_', 'HT07', 'tvDT'):
            self.assertNotIn(token,s)
    def test_real_compare_precedes_flag(self):
        s=(P/'offline_probe.j').read_text()
        self.assertIn('set W5O_changed[base]=W5O_before[base]!=ha',s)
        self.assertNotIn('R2I(',s)
    def test_gap_guard_is_explicit_and_incomplete(self):
        s=(P/'offline_probe.j').read_text()
        self.assertIn('if at-W5O_last>0.25 then',s)
        self.assertIn('set W5O_reason=10',s)
    def test_synthetic_source_and_target_accounting_present(self):
        s=(P/'offline_probe.j').read_text()
        for token in ('integer source, integer count','W5O_unknownSource=W5O_unknownSource+count','W5O_unknownTarget=W5O_unknownTarget+count'):
            self.assertIn(token,s)
    def test_event_count_clamped_before_accounting(self):
        s=(P/'offline_probe.j').read_text()
        self.assertLess(s.index('set count=W5O_cap'),s.index('set W5O_unknownTarget=W5O_unknownTarget+count'))
        self.assertIn('if W5O_cap!=16 then',s)
        self.assertIn('if truncated then',s)
    def test_max_int_scenario_exists_but_is_not_runtime_execution(self):
        s=(P/'offline_driver.j').read_text()
        self.assertIn('W5O_Events(-1,-1,2147483647,0.10)',s)
        self.assertIn('W5O_overflow!=2147483631',s)
    def test_driver_contains_overflow_and_abort_examples(self):
        s=(P/'offline_driver.j').read_text()
        self.assertIn('W5O_Events(-1,3,17,0.10)',s)
        self.assertIn('call W5O_Abort()',s)
    def test_sketch_no_raw_timer_unit_or_world_calls(self):
        s=(P/'offline_probe.j').read_text()+'\n'+(P/'offline_driver.j').read_text()
        for token in ('GetWorldBounds(', 'GetUnitTypeId(', 'CreateTimer(', 'DestroyTrigger(', 'GetEventDamage('):self.assertNotIn(token,s)
    def test_driver_not_in_game_main(self):
        s=(P/'offline_driver.j').read_text()
        self.assertIn('function W5O_Driver',s)
        self.assertNotIn('function main ',s)
if __name__=='__main__': unittest.main()
