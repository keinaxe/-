"""Offline unit tests for the flame turret model (rev2). These are MODEL tests,
NOT in-game tests. Run: python3 -m unittest discover -s . -p 'test_*.py' -v
"""
import math
import unittest

from flame_model import (ATTACK_FRESHNESS, MAX_TARGETS, PRIMARY_MAX_RANGE,
                         FlameTurret, Unit, after_armor, cone_contains, flame_raw)

TURRET = (0.0, 0.0)
ENEMY = 10
ALLY = 1


def primary_at(x, y, uid="primary", owner=ENEMY):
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
        p = primary_at(500.0, 0.0)
        ev = self.t.legacy_pulse([p], p, 1.0)
        pe = [e for e in ev if e.target == p.uid]
        self.assertEqual(len(pe), 2, "pre-patch behaviour: native + scripted")
        self.assertAlmostEqual(sum(e.raw for e in pe), self.t.raw)

    def test_patched_primary_receives_exactly_one_event(self):
        p = primary_at(500.0, 0.0)
        ev = self.t.pulse([p], p, 1.0, 1.0)
        pe = [e for e in ev if e.target == p.uid]
        self.assertEqual(len(pe), 1)
        self.assertAlmostEqual(pe[0].raw, 55.0)
        self.assertEqual(pe[0].kind, "pulse")

    def test_primary_beyond_cone_range_still_hit_once(self):
        p = primary_at(700.0, 0.0)
        ev = self.t.pulse([p], p, 1.0, 1.0)
        self.assertEqual([e.target for e in ev], [p.uid])

    def test_no_duplicate_events_within_one_pulse(self):
        p = primary_at(500.0, 0.0)
        inside = Unit("inside", 300.0, 0.0, ENEMY)
        ev = self.t.pulse([p, inside, inside], p, 1.0, 1.0)
        self.assertEqual(len(ev), 2)
        self.assertEqual(len({e.target for e in ev}), 2)


class TestPrimaryValidityContract(unittest.TestCase):
    """Review item 1: no hit on a stale / ex-ally / distant / dead target."""

    def setUp(self):
        self.t = FlameTurret(*TURRET, owner=ALLY, rank=1, agility=0)

    def test_stale_attack_older_than_freshness_is_skipped(self):
        p = primary_at(500.0, 0.0)
        ev = self.t.pulse([p], p, 1.0 + ATTACK_FRESHNESS + 0.01, 1.0)
        self.assertEqual(ev, [])

    def test_attack_within_freshness_is_allowed(self):
        p = primary_at(500.0, 0.0)
        ev = self.t.pulse([p], p, 1.0 + ATTACK_FRESHNESS - 0.01, 1.0)
        self.assertEqual(len(ev), 1)

    def test_former_target_now_ally_is_skipped(self):
        p = primary_at(500.0, 0.0, owner=ALLY)
        self.assertEqual(self.t.pulse([p], p, 1.0, 1.0), [])

    def test_primary_beyond_preliminary_max_range_is_skipped(self):
        p = primary_at(PRIMARY_MAX_RANGE + 1.0, 0.0)
        self.assertEqual(self.t.pulse([p], p, 1.0, 1.0), [])

    def test_dead_or_removed_primary_is_skipped(self):
        dead = primary_at(500.0, 0.0)
        dead.dead = True
        self.assertEqual(self.t.pulse([dead], dead, 1.0, 1.0), [])
        removed = primary_at(500.0, 0.0)
        removed.type_id = ""
        self.assertEqual(self.t.pulse([removed], removed, 1.0, 1.0), [])

    def test_no_recent_attack_target_means_no_damage(self):
        p = primary_at(500.0, 0.0)
        self.assertEqual(self.t.pulse([p], p, 5.0, 1.0), [])
        self.assertEqual(self.t.pulse([p], None, 1.0, 1.0), [])

    def test_secondary_ally_is_still_filtered(self):
        p = primary_at(500.0, 0.0)
        ally = Unit("ally", 300.0, 0.0, ALLY)
        ev = self.t.pulse([p, ally], p, 1.0, 1.0)
        self.assertEqual({e.target for e in ev}, {p.uid})


class TestOwnerContract(unittest.TestCase):
    """Review item 2: model and JASS use ONE contract for owner death/removal."""

    def test_dead_owner_hero_does_not_suppress_pulse(self):
        t = FlameTurret(*TURRET, owner=ALLY, rank=1, agility=0)
        t.hero_dead = True                     # death alone does not stop it
        p = primary_at(500.0, 0.0)
        self.assertEqual(len(t.pulse([p], p, 1.0, 1.0)), 1)

    def test_removed_owner_handle_suppresses_pulse(self):
        t = FlameTurret(*TURRET, owner=ALLY, rank=1, agility=0)
        t.owner_removed = True
        p = primary_at(500.0, 0.0)
        self.assertEqual(t.pulse([p], p, 1.0, 1.0), [])

    def test_dead_turret_produces_no_events(self):
        t = FlameTurret(*TURRET, owner=ALLY, rank=1, agility=0)
        t.alive = False
        p = primary_at(500.0, 0.0)
        self.assertEqual(t.pulse([p], p, 1.0, 1.0), [])


class TestConeGeometry(unittest.TestCase):
    def setUp(self):
        self.t = FlameTurret(*TURRET, owner=ALLY, rank=1, agility=0)

    def _hit(self, u, p=None, time=1.0):
        p = p or primary_at(500.0, 0.0)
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
        self.assertTrue(self._hit(Unit("edge450", 450.0, 0.0, ENEMY)))

    def test_just_outside_range_excluded(self):
        self.assertFalse(self._hit(Unit("out450", 450.01, 0.0, ENEMY)))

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
        p = primary_at(0.0, 500.0)
        up = Unit("up", 0.0, 300.0, ENEMY)
        side = Unit("side", 300.0, 0.0, ENEMY)
        ev = self.t.pulse([p, up, side], p, 1.0, 1.0)
        hit = {e.target for e in ev}
        self.assertIn(up.uid, hit)
        self.assertNotIn(side.uid, hit)

    def test_zero_length_aim_falls_back_to_facing(self):
        t = FlameTurret(*TURRET, owner=ALLY, rank=1, agility=0, facing_deg=90.0)
        p = primary_at(0.0, 0.0)
        north = Unit("north", 0.0, 300.0, ENEMY)
        east = Unit("east", 300.0, 0.0, ENEMY)
        ev = t.pulse([p, north, east], p, 1.0, 1.0)
        hit = {e.target for e in ev}
        self.assertIn(north.uid, hit)
        self.assertNotIn(east.uid, hit)

    def test_contains_helper_matches_patch(self):
        self.assertTrue(cone_contains(0, 0, 1, 0, 1, Unit("a", 400, 0, ENEMY)))
        self.assertFalse(cone_contains(0, 0, 1, 0, 1, Unit("b", -400, 0, ENEMY)))


class TestSnapshotAndBudget(unittest.TestCase):
    """Review item 4: no damage during group iteration, explicit budget."""

    def test_budget_caps_targets_per_pulse(self):
        t = FlameTurret(*TURRET, owner=ALLY, rank=1, agility=0)
        p = primary_at(500.0, 0.0)
        crowd = [Unit("u%d" % i, 200.0 + i * 0.1, 0.0, ENEMY) for i in range(120)]
        ev = t.pulse([p] + crowd, p, 1.0, 1.0)
        self.assertEqual(len(ev), MAX_TARGETS)
        self.assertEqual(len({e.target for e in ev}), MAX_TARGETS)

    def test_snapshot_phase_deals_no_damage(self):
        t = FlameTurret(*TURRET, owner=ALLY, rank=1, agility=0)
        p = primary_at(500.0, 0.0)
        s = Unit("s", 300.0, 0.0, ENEMY)
        aim, targets = t._snapshot([p, s], p, 1.0, 1.0)
        self.assertIsNotNone(aim)
        self.assertEqual([u.uid for u in targets], [p.uid, s.uid])
        self.assertEqual(t.pulse_count, 0)      # snapshot alone is side-effect free

    def test_damage_phase_uses_snapshot_order(self):
        t = FlameTurret(*TURRET, owner=ALLY, rank=1, agility=0)
        p = primary_at(500.0, 0.0)
        s = Unit("s", 300.0, 0.0, ENEMY)
        ev = t.pulse([s, p], p, 1.0, 1.0)
        self.assertEqual([e.target for e in ev], [p.uid, s.uid])


class TestInstancesAndLifecycle(unittest.TestCase):
    def test_three_pulses_one_event_per_target_each(self):
        t = FlameTurret(*TURRET, owner=ALLY, rank=1, agility=0)
        p = primary_at(500.0, 0.0)
        s = Unit("secondary", 300.0, 0.0, ENEMY)
        for n in range(1, 4):
            ev = t.pulse([p, s], p, float(n), float(n))
            self.assertEqual(len(ev), 2, "pulse %d" % n)
            self.assertEqual({e.target for e in ev}, {p.uid, s.uid})
        self.assertEqual(t.pulse_count, 3)

    def test_secondary_damage_uses_same_raw_as_primary(self):
        t = FlameTurret(*TURRET, owner=ALLY, rank=20, agility=75)
        p = primary_at(500.0, 0.0)
        s = Unit("secondary", 300.0, 0.0, ENEMY)
        ev = t.pulse([p, s], p, 1.0, 1.0)
        self.assertEqual({e.raw for e in ev}, {157.5})

    def test_two_independent_turrets_have_own_state(self):
        a = FlameTurret(0, 0, ALLY, 1, 0)
        b = FlameTurret(1000, 0, ALLY, 20, 75)
        p = primary_at(500, 0)
        a.pulse([p], p, 1.0, 1.0)
        self.assertEqual(a.pulse_count, 1)
        self.assertEqual(b.pulse_count, 0)
        self.assertNotEqual(a.raw, b.raw)


if __name__ == "__main__":
    unittest.main(verbosity=2)
