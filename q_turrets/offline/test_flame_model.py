"""Offline unit tests for the flame turret model (rev3). These are MODEL tests,
NOT in-game tests. Run: python3 -m unittest discover -s . -p 'test_*.py' -v
"""
import math
import os
import unittest

from flame_model import (ATTACK_FRESHNESS, CONE_RANGE, MAX_TARGETS,
                         PRIMARY_MAX_RANGE, FlameTurret, Unit, after_armor,
                         cone_contains, flame_raw)

TURRET = (0.0, 0.0)
ENEMY = 10
ALLY = 1

# The main agent's local QA builder reports tfXX range 450; rev3 aligned the
# primary-range check to it. Test primaries therefore stay inside 450.
P_X = 400.0
JASS = os.path.normpath(os.path.join(os.path.dirname(__file__),
                                    "..", "..", "drafts", "turret_draft.j"))


def primary_at(x=P_X, y=0.0, uid="primary", owner=ENEMY):
    return Unit(uid, x, y, owner)


class TestFormulas(unittest.TestCase):
    def test_raw_rank_1_and_20(self):
        self.assertAlmostEqual(flame_raw(1, 0), 55.0)
        self.assertAlmostEqual(flame_raw(20, 0), 150.0)
        self.assertAlmostEqual(flame_raw(1, 75), 62.5)
        self.assertAlmostEqual(flame_raw(20, 75), 157.5)

    def test_armor_is_separate_from_event_count(self):
        raw = flame_raw(1, 0)
        self.assertAlmostEqual(after_armor(raw, 0), raw)
        self.assertLess(after_armor(raw, 6), raw)
        self.assertGreater(after_armor(raw, 6), 0.0)


class TestPrimaryDoubleDamage(unittest.TestCase):
    def setUp(self):
        self.t = FlameTurret(*TURRET, owner=ALLY, rank=1, agility=0)

    def test_legacy_primary_receives_two_events(self):
        p = primary_at()
        ev = self.t.legacy_pulse([p], p, 1.0)
        pe = [e for e in ev if e.target == p.uid]
        self.assertEqual(len(pe), 2, "pre-patch behaviour: native + scripted")
        self.assertAlmostEqual(sum(e.raw for e in pe), self.t.raw)

    def test_patched_primary_receives_exactly_one_event(self):
        p = primary_at()
        ev = self.t.pulse([p], p, 1.0, 1.0)
        pe = [e for e in ev if e.target == p.uid]
        self.assertEqual(len(pe), 1)
        self.assertAlmostEqual(pe[0].raw, 55.0)
        self.assertEqual(pe[0].kind, "pulse")

    def test_primary_at_object_range_boundary_hit_once(self):
        p = primary_at(x=PRIMARY_MAX_RANGE)
        ev = self.t.pulse([p], p, 1.0, 1.0)
        self.assertEqual([e.target for e in ev], [p.uid])

    def test_primary_outside_cone_angle_still_hit_as_aim_source(self):
        # Primary defines the aim, so it is never rejected by cone geometry.
        p = primary_at(x=0.0, y=PRIMARY_MAX_RANGE)
        ev = self.t.pulse([p], p, 1.0, 1.0)
        self.assertEqual([e.target for e in ev], [p.uid])

    def test_no_duplicate_events_within_one_pulse(self):
        p = primary_at()
        inside = Unit("inside", 300.0, 0.0, ENEMY)
        ev = self.t.pulse([p, inside, inside], p, 1.0, 1.0)
        self.assertEqual(len(ev), 2)
        self.assertEqual(len({e.target for e in ev}), 2)


class TestPrimaryValidityContract(unittest.TestCase):
    """Review item 1: no hit on a stale / ex-ally / distant / dead target."""

    def setUp(self):
        self.t = FlameTurret(*TURRET, owner=ALLY, rank=1, agility=0)

    def test_stale_attack_older_than_freshness_is_skipped(self):
        p = primary_at()
        ev = self.t.pulse([p], p, 1.0 + ATTACK_FRESHNESS + 0.01, 1.0)
        self.assertEqual(ev, [])

    def test_attack_within_freshness_is_allowed(self):
        p = primary_at()
        ev = self.t.pulse([p], p, 1.0 + ATTACK_FRESHNESS - 0.01, 1.0)
        self.assertEqual(len(ev), 1)

    def test_former_target_now_ally_is_skipped(self):
        p = primary_at(owner=ALLY)
        self.assertEqual(self.t.pulse([p], p, 1.0, 1.0), [])

    def test_primary_beyond_preliminary_max_range_is_skipped(self):
        p = primary_at(x=PRIMARY_MAX_RANGE + 1.0)
        self.assertEqual(self.t.pulse([p], p, 1.0, 1.0), [])

    def test_dead_or_removed_primary_is_skipped(self):
        dead = primary_at()
        dead.dead = True
        self.assertEqual(self.t.pulse([dead], dead, 1.0, 1.0), [])
        removed = primary_at()
        removed.type_id = ""
        self.assertEqual(self.t.pulse([removed], removed, 1.0, 1.0), [])

    def test_no_recent_attack_target_means_no_damage(self):
        p = primary_at()
        self.assertEqual(self.t.pulse([p], p, 5.0, 1.0), [])
        self.assertEqual(self.t.pulse([p], None, 1.0, 1.0), [])

    def test_secondary_ally_is_still_filtered(self):
        p = primary_at()
        ally = Unit("ally", 300.0, 0.0, ALLY)
        ev = self.t.pulse([p, ally], p, 1.0, 1.0)
        self.assertEqual({e.target for e in ev}, {p.uid})


class TestOwnerContractNotApproved(unittest.TestCase):
    """Model/JASS alignment only. Post-death behaviour is NOT approved."""

    def test_dead_owner_hero_does_not_suppress_pulse(self):
        t = FlameTurret(*TURRET, owner=ALLY, rank=1, agility=0)
        t.hero_dead = True
        p = primary_at()
        self.assertEqual(len(t.pulse([p], p, 1.0, 1.0)), 1)

    def test_removed_owner_handle_suppresses_pulse(self):
        t = FlameTurret(*TURRET, owner=ALLY, rank=1, agility=0)
        t.owner_removed = True
        p = primary_at()
        self.assertEqual(t.pulse([p], p, 1.0, 1.0), [])

    def test_dead_turret_produces_no_events(self):
        t = FlameTurret(*TURRET, owner=ALLY, rank=1, agility=0)
        t.alive = False
        p = primary_at()
        self.assertEqual(t.pulse([p], p, 1.0, 1.0), [])


class TestConeGeometry(unittest.TestCase):
    def setUp(self):
        self.t = FlameTurret(*TURRET, owner=ALLY, rank=1, agility=0)

    def _hit(self, u, p=None, time=1.0):
        p = p or primary_at()
        ev = self.t.pulse([p, u], p, time, time)
        return u.uid in [e.target for e in ev]

    def test_inside_cone(self):
        self.assertTrue(self._hit(Unit("in", 400.0, 0.0, ENEMY)))

    def test_exact_30_degree_boundary_included(self):
        a = math.radians(30.0)
        u = Unit("edge", 400.0 * math.cos(a), 400.0 * math.sin(a), ENEMY)
        self.assertTrue(self._hit(u))

    def test_just_outside_30_degree_excluded(self):
        a = math.radians(30.001)
        u = Unit("out", 400.0 * math.cos(a), 400.0 * math.sin(a), ENEMY)
        self.assertFalse(self._hit(u))

    def test_exact_range_boundary_included(self):
        self.assertTrue(self._hit(Unit("edge450", CONE_RANGE, 0.0, ENEMY)))

    def test_just_outside_range_excluded(self):
        self.assertFalse(self._hit(Unit("out450", CONE_RANGE + 0.01, 0.0, ENEMY)))

    def test_behind_turret_excluded(self):
        self.assertFalse(self._hit(Unit("behind", -300.0, 0.0, ENEMY)))

    def test_ally_excluded(self):
        self.assertFalse(self._hit(Unit("ally", 300.0, 0.0, ALLY)))

    def test_dead_excluded(self):
        self.assertFalse(self._hit(Unit("dead", 300.0, 0.0, ENEMY, dead=True)))
        self.assertFalse(self._hit(Unit("lowhp", 300.0, 0.0, ENEMY, hp=0.4)))

    def test_unit_at_turret_center_included(self):
        self.assertTrue(self._hit(Unit("center", 0.0, 0.0, ENEMY)))

    def test_direction_follows_primary(self):
        p = primary_at(x=0.0, y=400.0)
        up = Unit("up", 0.0, 300.0, ENEMY)
        side = Unit("side", 300.0, 0.0, ENEMY)
        ev = self.t.pulse([p, up, side], p, 1.0, 1.0)
        hit = {e.target for e in ev}
        self.assertIn(up.uid, hit)
        self.assertNotIn(side.uid, hit)

    def test_zero_length_aim_falls_back_to_facing(self):
        t = FlameTurret(*TURRET, owner=ALLY, rank=1, agility=0, facing_deg=90.0)
        p = primary_at(x=0.0, y=0.0)
        north = Unit("north", 0.0, 300.0, ENEMY)
        east = Unit("east", 300.0, 0.0, ENEMY)
        ev = t.pulse([p, north, east], p, 1.0, 1.0)
        hit = {e.target for e in ev}
        self.assertIn(north.uid, hit)
        self.assertNotIn(east.uid, hit)

    def test_contains_helper_matches_patch(self):
        self.assertTrue(cone_contains(0, 0, 1, 0, 1, Unit("a", 400, 0, ENEMY)))
        self.assertFalse(cone_contains(0, 0, 1, 0, 1, Unit("b", -400, 0, ENEMY)))


class TestSnapshotBudgetPolicy(unittest.TestCase):
    """Review item 2: what the limit of 64 actually bounds, 63/64/65+."""

    def setUp(self):
        self.t = FlameTurret(*TURRET, owner=ALLY, rank=1, agility=0)
        self.p = primary_at()

    def _crowd(self, n):
        return [Unit("u%d" % i, 200.0 + i * 0.1, 0.0, ENEMY) for i in range(n)]

    def test_63_secondaries_fit_exactly(self):
        crowd = self._crowd(MAX_TARGETS - 1)
        ev = self.t.pulse([self.p] + crowd, self.p, 1.0, 1.0)
        self.assertEqual(len(ev), MAX_TARGETS)
        self.assertFalse(self.t.last_budget_reached)

    def test_64_secondaries_budget_is_reached(self):
        crowd = self._crowd(MAX_TARGETS)
        ev = self.t.pulse([self.p] + crowd, self.p, 1.0, 1.0)
        self.assertEqual(len(ev), MAX_TARGETS)
        self.assertTrue(self.t.last_budget_reached)

    def test_65_plus_candidates_are_dropped_not_counted(self):
        crowd = self._crowd(200)
        ev = self.t.pulse([self.p] + crowd, self.p, 1.0, 1.0)
        self.assertEqual(len(ev), MAX_TARGETS)
        self.assertEqual(self.t.last_saved, MAX_TARGETS)
        self.assertTrue(self.t.last_budget_reached)

    def test_snapshot_phase_deals_no_damage(self):
        s = Unit("s", 300.0, 0.0, ENEMY)
        aim, targets, _ = self.t._snapshot([self.p, s], self.p, 1.0, 1.0)
        self.assertIsNotNone(aim)
        self.assertEqual([u.uid for u in targets], [self.p.uid, s.uid])
        self.assertEqual(self.t.pulse_count, 0)

    def test_damage_phase_uses_snapshot_order(self):
        s = Unit("s", 300.0, 0.0, ENEMY)
        ev = self.t.pulse([s, self.p], self.p, 1.0, 1.0)
        self.assertEqual([e.target for e in ev], [self.p.uid, s.uid])

    def test_counters_are_slots_and_calls_not_measured_events(self):
        s = Unit("s", 300.0, 0.0, ENEMY)
        self.t.pulse([self.p, s], self.p, 1.0, 1.0)
        self.assertEqual(self.t.last_saved, 2)
        self.assertEqual(self.t.last_calls, 2)
        self.assertEqual(self.t.last_skipped, 0)
        # In a real game 78130 would count EVENT_UNIT_DAMAGED per dummy; the
        # model cannot claim that last_calls equals measured damage events.


class TestCallbackMutationInDamagePhase(unittest.TestCase):
    """Review item 3: a callback may remove/change a saved target or turret."""

    def setUp(self):
        self.t = FlameTurret(*TURRET, owner=ALLY, rank=1, agility=0)
        self.p = primary_at()
        self.late = Unit("late", 300.0, 0.0, ENEMY)

    def _pulse_with(self, cb):
        return self.t.pulse([self.p, self.late], self.p, 1.0, 1.0, on_damage=cb)

    def test_callback_removes_later_saved_target(self):
        def cb(turret, target, index):
            if index == 0:
                self.late.type_id = ""
        ev = self._pulse_with(cb)
        self.assertEqual([e.target for e in ev], [self.p.uid])
        self.assertEqual(self.t.last_calls, 1)
        self.assertEqual(self.t.last_skipped, 1)

    def test_callback_kills_later_saved_target(self):
        def cb(turret, target, index):
            if index == 0:
                self.late.dead = True
        ev = self._pulse_with(cb)
        self.assertEqual([e.target for e in ev], [self.p.uid])
        self.assertEqual(self.t.last_skipped, 1)

    def test_callback_changes_side_of_later_saved_target(self):
        def cb(turret, target, index):
            if index == 0:
                self.late.owner = ALLY
        ev = self._pulse_with(cb)
        self.assertEqual([e.target for e in ev], [self.p.uid])
        self.assertEqual(self.t.last_skipped, 1)

    def test_callback_moves_later_saved_target_out_of_cone(self):
        def cb(turret, target, index):
            if index == 0:
                self.late.x = -300.0
        ev = self._pulse_with(cb)
        self.assertEqual([e.target for e in ev], [self.p.uid])
        self.assertEqual(self.t.last_skipped, 1)

    def test_callback_after_first_damage_removes_turret(self):
        # The primary was already damaged; a callback from that damage removes
        # the turret, so the remaining saved slot must not be damaged.
        def cb(turret, target, index):
            if index == 1:
                turret.alive = False
        ev = self._pulse_with(cb)
        self.assertEqual([e.target for e in ev], [self.p.uid])
        self.assertTrue(self.t.last_aborted)
        self.assertEqual(self.t.last_calls, 1)
        self.assertEqual(self.t.last_skipped, 1)

    def test_turret_removed_before_damage_phase_yields_no_events(self):
        # Mirrors JASS: turret validity is checked at the top of each iteration.
        def cb(turret, target, index):
            if index == 0:
                turret.alive = False
        ev = self._pulse_with(cb)
        self.assertEqual(ev, [])
        self.assertTrue(self.t.last_aborted)
        self.assertEqual(self.t.last_calls, 0)
        self.assertEqual(self.t.last_skipped, 2)

    def test_unchanged_saved_targets_all_get_one_event(self):
        ev = self._pulse_with(lambda t, u, i: None)
        self.assertEqual([e.target for e in ev], [self.p.uid, self.late.uid])
        self.assertEqual(self.t.last_calls, 2)
        self.assertEqual(self.t.last_skipped, 0)


class TestInstancesAndLifecycle(unittest.TestCase):
    def test_three_pulses_one_event_per_target_each(self):
        t = FlameTurret(*TURRET, owner=ALLY, rank=1, agility=0)
        p = primary_at()
        s = Unit("secondary", 300.0, 0.0, ENEMY)
        for n in range(1, 4):
            ev = t.pulse([p, s], p, float(n), float(n))
            self.assertEqual(len(ev), 2, "pulse %d" % n)
            self.assertEqual({e.target for e in ev}, {p.uid, s.uid})
        self.assertEqual(t.pulse_count, 3)

    def test_secondary_damage_uses_same_raw_as_primary(self):
        t = FlameTurret(*TURRET, owner=ALLY, rank=20, agility=75)
        p = primary_at()
        s = Unit("secondary", 300.0, 0.0, ENEMY)
        ev = t.pulse([p, s], p, 1.0, 1.0)
        self.assertEqual({e.raw for e in ev}, {157.5})

    def test_two_independent_turrets_have_own_state(self):
        a = FlameTurret(0, 0, ALLY, 1, 0)
        b = FlameTurret(1000, 0, ALLY, 20, 75)
        p = primary_at()
        a.pulse([p], p, 1.0, 1.0)
        self.assertEqual(a.pulse_count, 1)
        self.assertEqual(b.pulse_count, 0)
        self.assertNotEqual(a.raw, b.raw)


@unittest.skipUnless(os.path.exists(JASS), "JASS source not available")
class TestStaticSourceGuards(unittest.TestCase):
    """Static text checks of the JASS file, NOT game tests and NOT pjass."""

    @classmethod
    def setUpClass(cls):
        with open(JASS, encoding="utf-8") as fh:
            cls.src = fh.read()
        start = cls.src.index("function TV_TurretFlamePulse takes")
        end = cls.src.index("function TV_TurretPlaceType takes", start)
        cls.pulse = cls.src[start:end]

    def test_qa_line_does_not_call_saved_slots_events(self):
        self.assertNotIn('" events "', self.pulse)
        self.assertIn('" saved "', self.pulse)
        self.assertIn('" calls "', self.pulse)

    def test_enumeration_loop_stops_at_budget(self):
        loop = self.pulse[self.pulse.index("// ---- SNAPSHOT PHASE"):
                          self.pulse.index("// ---- DAMAGE PHASE")]
        self.assertIn("exitwhen saved>=budget", loop)
        self.assertLess(loop.index("exitwhen saved>=budget"),
                        loop.index("set u=FirstOfGroup(g)"))

    def test_no_damage_call_inside_group_iteration(self):
        loop = self.pulse[self.pulse.index("// ---- SNAPSHOT PHASE"):
                          self.pulse.index("// ---- DAMAGE PHASE")]
        self.assertNotIn("UnitDamageTarget", loop)

    def test_damage_phase_revalidates_targets(self):
        phase = self.pulse[self.pulse.index("// ---- DAMAGE PHASE"):]
        for guard in ("GetUnitTypeId(u)!=0", "IsUnitType(u,UNIT_TYPE_DEAD)",
                      "IsUnitEnemy(u,GetOwningPlayer(turret))",
                      "GetWidgetLife(turret)<=0.405"):
            self.assertIn(guard, phase)

    def test_aborted_pulse_clears_entire_snapshot_budget(self):
        # Static regression: raw RemoveUnit(turret) from a damage callback may
        # bypass TV_TurretRelease. Starting at saved leaks unprocessed slots
        # 78140+i..78140+saved-1. This checks source, NOT engine cleanup/reuse.
        start = self.pulse.index("    if aborted==1 then\n")
        end = self.pulse.index("    call RemoveSavedBoolean", start)
        cleanup = self.pulse[start:end]
        self.assertIn("set i=0", cleanup)
        self.assertNotIn("set i=saved", cleanup)
        self.assertIn("exitwhen i>=budget", cleanup)
        self.assertIn("call RemoveSavedHandle(udg_BY_Timers,k,78140+i)", cleanup)

    def test_primary_range_comes_from_single_knob(self):
        self.assertIn("function TV_FlamePrimaryMaxRange takes nothing returns real",
                      self.src)
        self.assertIn("primaryRange2=TV_FlamePrimaryMaxRange()*TV_FlamePrimaryMaxRange()",
                      self.pulse)


if __name__ == "__main__":
    unittest.main(verbosity=2)
