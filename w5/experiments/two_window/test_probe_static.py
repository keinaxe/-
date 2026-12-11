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
    def test_driver_not_in_game_main(self):
        s=(P/'offline_driver.j').read_text()
        self.assertIn('function W5O_Driver',s)
        self.assertNotIn('function main ',s)
if __name__=='__main__': unittest.main()
