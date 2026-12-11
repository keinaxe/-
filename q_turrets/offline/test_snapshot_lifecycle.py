"""OFFLINE-only N0-N3 state traces; no native damage-event assertions."""
import unittest
from flame_model import Unit
from snapshot_lifecycle import Harness, State, BASE, GUARD


def units(n=5):
    return [Unit('u%d' % i, 200.0+i*.1, 0, 10) for i in range(n)]


class Lifecycle(unittest.TestCase):
    def setUp(self):
        self.h = Harness()
        self.s = State('turret-A')
        self.u = units()

    def runpulse(self, **kw):
        return self.h.pulse(self.s, self.u[0], self.u, **kw)

    def test_N0_five_attempts_no_slots(self):
        r = self.runpulse()
        self.assertEqual((r.saved, len(r.calls), r.skipped, r.aborted), (5,5,0,False))
        self.assertEqual(self.h.table, {})

    def test_N1_remove_saved_target_after_first_call(self):
        def cb(h,s,u,i,r):
            if i == 0:
                self.u[2].type_id = ''
        r = self.runpulse(after_call=cb)
        self.assertEqual(r.calls, ['u0','u1','u3','u4'])
        self.assertEqual((r.skipped,r.aborted),(1,False))
        self.assertEqual(self.h.table,{})

    def test_N2a_raw_removal_clears_tail_but_not_lifecycle(self):
        def cb(h,s,u,i,r):
            if i == 0:
                s.alive = False
        r = self.runpulse(after_call=cb)
        self.assertEqual(r.calls,['u0'])
        self.assertTrue(r.aborted)
        self.assertEqual(r.skipped,0)  # JASS does not count aborted tail!
        self.assertEqual(self.h.table,{})
        self.assertTrue(self.s.expiry_active)
        self.assertTrue(self.s.pulse_active)
        self.assertTrue(self.s.hero_slot)

    def test_N2b_retire_normal_return_assumption(self):
        def cb(h,s,u,i,r):
            if i == 0:
                h.retire(s)
        r = self.runpulse(after_call=cb)
        self.assertEqual(r.calls,['u0'])
        self.assertTrue(r.aborted)
        self.assertFalse(self.s.expiry_active or self.s.pulse_active or self.s.hero_slot)
        self.assertEqual(self.h.table,{})

    def test_death_path_requests_corpse_timer(self):
        def cb(h,s,u,i,r):
            if i == 0:
                h.death(s)
        r = self.runpulse(after_call=cb)
        self.assertTrue(r.aborted)
        self.assertTrue(self.s.corpse_timer)
        self.assertFalse(self.s.hero_slot)

    def test_removed_owner_at_entry_returns_without_release(self):
        self.s.owner_removed = True
        r = self.runpulse()
        self.assertTrue(r.early_return)
        self.assertEqual(r.calls,[])
        self.assertTrue(self.s.pulse_active)

    def test_removed_owner_during_call_does_not_abort_current_jass_loop(self):
        def cb(h,s,u,i,r):
            if i == 0:
                s.owner_removed = True
        r = self.runpulse(after_call=cb)
        self.assertEqual(len(r.calls),5)
        self.assertFalse(r.aborted)
        self.assertTrue(self.runpulse().early_return)

    def test_side_change_after_first_call_skips_target(self):
        def cb(h,s,u,i,r):
            if i == 0:
                self.u[2].owner = s.owner
        r = self.runpulse(after_call=cb)
        self.assertEqual(len(r.calls),4)
        self.assertEqual(r.skipped,1)

    def test_N3_distinct_replacement_not_in_snapshot_NO_reuse_simulation(self):
        new = Unit('replacement',250,0,10)
        def cb(h,s,u,i,r):
            if i == 0:
                self.u[2].type_id = ''
                self.u.append(new)
        r = self.runpulse(after_call=cb)
        self.assertNotIn(new.uid,r.calls)
        self.assertEqual(len(r.calls),4)
        # No allocator/generation model: this is NOT an ID-reuse test.

    def test_63_64_65_targets_and_upper_key(self):
        for n in [63,64,65]:
            with self.subTest(n=n):
                us=units(n)
                seen=[]
                def snap(h,s,r):
                    seen.extend(k for p,k in h.table if p==s.parent)
                r=self.h.pulse(self.s,us[0],us,after_snapshot=snap)
                self.assertEqual(r.saved,min(n,64))
                self.assertEqual(len(r.calls),min(n,64))
                self.assertEqual(r.budget_reached,n>=64)
                self.assertEqual(max(seen),BASE+min(n,64)-1)
                self.assertNotIn(BASE+64,seen)
                self.assertEqual(self.h.table,{})

    def test_zero_budget_is_out_of_contract_primary_still_saved(self):
        r=self.runpulse(budget=0)
        self.assertEqual((r.saved,len(r.calls),r.budget_reached),(1,1,True))
        # Explicit counterexample to treating budget=0 as a disabled pulse.

    def test_one_budget_primary_only(self):
        r=self.runpulse(budget=1)
        self.assertEqual(r.calls,['u0'])
        self.assertTrue(r.budget_reached)

    def test_cleanup_does_not_touch_neighbor_keys_or_other_parent(self):
        for parent,key in [('turret-A',BASE-1),('turret-A',BASE+64),
                           ('turret-B',BASE),('turret-B',BASE+63),('turret-B',GUARD)]:
            self.h.table[parent,key]='sentinel'
        before=dict(self.h.table)
        def cb(h,s,u,i,r):
            if i==0:s.alive=False
        self.runpulse(after_call=cb)
        self.assertEqual(self.h.table,before)

    def test_nested_other_instance_has_distinct_parent(self):
        b=State('turret-B'); ub=units(3); nested=[]
        def cb(h,s,u,i,r):
            if i==0:nested.append(h.pulse(b,ub[0],ub))
        outer=self.runpulse(after_call=cb)
        self.assertEqual(len(outer.calls),5)
        self.assertEqual(len(nested[0].calls),3)
        self.assertEqual(self.h.table,{})

    def test_same_instance_reentry_overwrites_snapshot_and_guard(self):
        nested=[]; guard_after=[]
        def cb(h,s,u,i,r):
            if i==0:
                nested.append(h.pulse(s,self.u[0],self.u))
                guard_after.append(h.table.get((s.parent,GUARD),False))
        r=self.runpulse(after_call=cb)
        self.assertEqual(r.calls,['u0'])
        self.assertEqual(r.skipped,4)
        self.assertEqual(len(nested[0].calls),5)
        self.assertEqual(guard_after,[False])
        # Exposes lack of reentry lock; not proof a native timer can reenter.

    def test_raw_remove_on_last_call_has_no_next_iteration_to_set_abort(self):
        def cb(h,s,u,i,r):
            if i == 4:
                s.alive = False
        r = self.runpulse(after_call=cb)
        self.assertEqual(len(r.calls),5)
        self.assertFalse(r.aborted)
        self.assertEqual(self.h.table,{})
        self.assertTrue(self.s.pulse_active)

    def test_removed_target_before_entry_has_no_attempts(self):
        self.u[0].type_id = ''
        r = self.runpulse()
        self.assertTrue(r.early_return)
        self.assertEqual(r.calls,[])

    def test_changed_turret_position_during_pulse_keeps_captured_origin(self):
        def cb(h,s,u,i,r):
            if i == 0:
                s.pos = (5000.0,5000.0)
        r = self.runpulse(after_call=cb)
        self.assertEqual(len(r.calls),5)

    def test_raw_remove_before_damage_clears_all_saved_slots(self):
        def snap(h,s,r):
            s.alive = False
        r = self.runpulse(after_snapshot=snap)
        self.assertTrue(r.aborted)
        self.assertEqual(r.calls,[])
        self.assertEqual(self.h.table,{})

    def test_release_without_expiry_does_not_clear_hero_slot_or_remove_unit(self):
        self.s.expiry_active=False
        self.h.retire(self.s)
        self.assertTrue(self.s.hero_slot)
        self.assertTrue(self.s.alive)
        self.assertFalse(self.s.pulse_active)


if __name__ == '__main__':
    unittest.main()
