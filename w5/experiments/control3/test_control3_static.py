"""Textual regression checks only: not Warcraft engine or resource tests."""
import pathlib
import re
import unittest
S = pathlib.Path(__file__).with_name('w5_control_qa.j').read_text()
def section(name):
    m = re.search(r'^function '+name+r' takes .*?^endfunction', S, re.M | re.S)
    if not m: raise AssertionError(name)
    return m.group(0)
class StaticChecks(unittest.TestCase):
    def test_order(self):
        s = section('W5K_Start')
        tokens = ['set W5K_damage=CreateTrigger()', 'set W5K_clock=CreateTimer()',
                  'set damageAction=TriggerAddAction(', 'call TimerStart(W5K_clock',
                  'set W5K_enemy=CreateUnit(', 'set enemyEvent=TriggerRegisterUnitEvent(',
                  'set W5K_ally=CreateUnit(', 'set allyEvent=TriggerRegisterUnitEvent(',
                  'set W5K_enemyInitial=GetWidgetLife(', 'set W5K_preInitial=W5K_events',
                  'call TimerStart(W5K_end']
        loc = [s.index(t) for t in tokens]
        self.assertEqual(loc, sorted(loc))
    def test_only_own_units_removed(self):
        self.assertEqual(sorted(re.findall(r'call RemoveUnit\(([^)]+)\)', S)), ['W5K_ally','W5K_enemy'])
    def test_guarded_destroy(self):
        s=section('W5K_Dispose')
        for k,typ in [('W5K_damage','Trigger'),('W5K_clock','Timer'),('W5K_end','Timer')]:
            self.assertIn('if '+k+'!=null then\n        call Destroy'+typ+'('+k+')',s)
    def test_early_and_idempotence_wired(self):
        s=section('W5K_Chat')
        self.assertIn('W5K_preInitial',s)
        self.assertLess(s.index('if W5K_cleaned then'), s.index('call W5K_Dispose()'))
        self.assertLess(s.index('set W5K_cleaned=true'), s.index('call W5K_Dispose()'))
    def test_action_and_clock_guards_present(self):
        s=section('W5K_Start')
        self.assertIn('if damageAction==null then',s)
        self.assertIn('TimerGetElapsed(W5K_clock)>=10.00',s)
        self.assertIn('TimerGetRemaining(W5K_clock)<5.00',s)
    def test_explicit_fail_fast_guards_in_source(self):
        s=section('W5K_Start')
        self.assertLess(s.index('if TimerGetRemaining(W5K_clock)<=0.00 then'),s.index('set W5K_enemy=CreateUnit('))
        self.assertLess(s.index('if W5K_enemy==null or enemyEvent==null then'),s.index('set W5K_ally=CreateUnit('))
        self.assertIn('K ENEMY FAIL',s)
        self.assertIn('K ALLY FAIL',s)
    def test_abort_guard_and_callback_check(self):
        s=section('W5K_Chat')
        s=s[s.index('elseif s=="-w5ctl abort" then'):s.index('elseif s=="-w5ctl clean" then')]
        for t in ['if W5K_cleaned then','elseif not W5K_started then','elseif W5K_done then','set W5K_cleaned=true','call W5K_Dispose()']:
            self.assertIn(t,s)
        self.assertLess(s.index('set W5K_cleaned=true'),s.index('call W5K_Dispose()'))
        self.assertIn('if W5K_cleaned then\n        return', section('W5K_End'))
    def test_no_damage_or_field_calls(self):
        self.assertNotIn('UnitDamageTarget(', S)
        self.assertNotIn('TV_VoidTick(', S)
if __name__ == '__main__': unittest.main()
