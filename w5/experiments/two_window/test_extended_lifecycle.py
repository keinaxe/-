"""Extended offline lifecycle tests for the two-window negative-observation model.

Synthetic only: no Warcraft handles, no native calls, no game damage/windows,
no object data import. These tests verify model-internal guards and cleanup
boundaries, not engine semantics.
"""
import math, unittest
from model import Controller, Phase, Ref, Sample, ROLES

REFS = {r: Ref(r, 1) for r in ROLES}


def samples(h=100.0, e=5000.0, a=5000.0):
    return {r: Sample(REFS[r], hp) for r, hp in zip(ROLES, (h, e, a))}


def ready():
    c = Controller()
    assert c.start(True, REFS, 0)
    return c


class ExtendedLifecycle(unittest.TestCase):
    # --- cleanup in every terminal state -------------------------------------

    def test_cleanup_after_pass(self):
        c = ready()
        c.begin_window(samples(), 1); c.end_window(samples(), 4)
        c.begin_window(samples(), 4.1); c.end_window(samples(), 7.1)
        self.assertEqual(c.phase, Phase.PASS)
        removed = c.cleanup()
        self.assertEqual(set(removed), set(REFS.values()))
        self.assertTrue(c.cleaned)

    def test_cleanup_after_fail(self):
        c = ready()
        c.begin_window(samples(), 1)
        c.damage_event(REFS['enemy'], None, 2)
        self.assertEqual(c.phase, Phase.FAIL)
        removed = c.cleanup()
        self.assertEqual(set(removed), set(REFS.values()))

    def test_cleanup_after_incomplete_short_window(self):
        c = ready()
        c.begin_window(samples(), 1)
        c.end_window(samples(), 3.9)
        self.assertEqual(c.phase, Phase.INCOMPLETE)
        removed = c.cleanup()
        self.assertEqual(set(removed), set(REFS.values()))

    def test_cleanup_after_timeout(self):
        c = ready()
        c.begin_window(samples(), 1)
        c.timeout()
        self.assertEqual(c.phase, Phase.INCOMPLETE)
        removed = c.cleanup()
        self.assertEqual(set(removed), set(REFS.values()))

    def test_cleanup_after_abort(self):
        c = ready()
        c.abort()
        self.assertEqual(c.phase, Phase.ABORTED)
        removed = c.cleanup()
        self.assertEqual(set(removed), set(REFS.values()))

    # --- idempotent cleanup --------------------------------------------------

    def test_cleanup_twice_returns_empty(self):
        c = ready()
        c.abort()
        first = c.cleanup()
        second = c.cleanup()
        self.assertEqual(first, tuple(sorted(REFS.values(), key=lambda r: (r.identity, r.generation))))
        self.assertEqual(second, ())
        self.assertTrue(c.cleaned)

    def test_cleanup_before_terminal_is_noop(self):
        c = ready()
        c.begin_window(samples(), 1)
        self.assertFalse(c.cleaned)
        self.assertEqual(c.cleanup(), ())
        self.assertFalse(c.cleaned)

    # --- re-entry after cleanup ----------------------------------------------

    def test_restart_after_terminal_rejected(self):
        c = ready()
        c.abort()
        # Model has no re-entry: once terminal, start returns False.
        self.assertFalse(c.start(True, REFS, 10))
        self.assertEqual(c.phase, Phase.ABORTED)
        removed = c.cleanup()
        self.assertEqual(set(removed), set(REFS.values()))

    def test_fresh_controller_new_refs(self):
        c = Controller()
        new_refs = {r: Ref(r, 2) for r in ROLES}
        self.assertTrue(c.start(True, new_refs, 10))
        self.assertEqual(c.refs['hero'], Ref('hero', 2))
        c.abort()
        removed = c.cleanup()
        self.assertIn(Ref('hero', 2), removed)

    # --- invalid phase transitions -------------------------------------------

    def test_begin_window_invalid_phases(self):
        c = Controller()
        # before start
        self.assertFalse(c.begin_window(samples(), 0))
        # after start but before first window: ok
        c.start(True, REFS, 0)
        self.assertTrue(c.begin_window(samples(), 0))
        # inside WINDOW1: begin_window returns False, phase stays WINDOW1
        self.assertFalse(c.begin_window(samples(), 1))
        self.assertEqual(c.phase, Phase.WINDOW1)
        # end WINDOW1 at exact duration boundary → GAP
        self.assertTrue(c.end_window(samples(), 3))
        self.assertEqual(c.phase, Phase.GAP)
        # inside GAP: ok → WINDOW2
        self.assertTrue(c.begin_window(samples(), 3.125))
        self.assertEqual(c.phase, Phase.WINDOW2)
        # inside WINDOW2: begin_window returns False
        self.assertFalse(c.begin_window(samples(), 4))

    def test_end_window_invalid_phases(self):
        c = Controller()
        c.start(True, REFS, 0)
        # before any window: returns False
        self.assertFalse(c.end_window(samples(), 0))
        c.begin_window(samples(), 0)
        # WINDOW1 ok
        self.assertTrue(c.end_window(samples(), 3))
        # after WINDOW1 (in GAP): end_window returns False
        self.assertFalse(c.end_window(samples(), 4))
        # 3.125 и 6.125 — точные бинарные дроби, разница ровно 3.0 без float-погрешности
        self.assertTrue(c.begin_window(samples(), 3.125))
        self.assertTrue(c.end_window(samples(), 6.125))
        # after terminal: returns False
        self.assertFalse(c.end_window(samples(), 9))
        self.assertEqual(c.phase, Phase.PASS)

    # --- partial overflow in a batch -----------------------------------------

    def test_damage_batch_partial_overflow(self):
        c = Controller(log_cap=2)
        c.start(True, REFS, 0)
        c.begin_window(samples(), 1)
        # two records fit, third overflows
        c.damage_batch([(REFS['enemy'], None), (REFS['ally'], None), (REFS['hero'], None)], 2)
        self.assertEqual(c.phase, Phase.INCOMPLETE)
        self.assertEqual(c.overflow, 1)
        self.assertEqual(len(c.records), 2)
        # event roles were still counted before overflow
        self.assertEqual(c.windows[0].events['enemy'], 1)
        self.assertEqual(c.windows[0].events['ally'], 1)
        self.assertEqual(c.windows[0].events['hero'], 1)

    def test_damage_batch_empty_is_noop(self):
        c = ready()
        c.begin_window(samples(), 1)
        c.damage_batch([], 2)
        self.assertEqual(c.phase, Phase.WINDOW1)
        self.assertEqual(c.total_events, 0)

    # --- invalid event refs --------------------------------------------------

    def test_damage_event_unregistered_target(self):
        c = ready()
        c.begin_window(samples(), 1)
        c.damage_event(Ref('intruder', 1), None, 2)
        # Structurally valid ref but not among registered roles → unknown target.
        self.assertEqual((c.phase, c.reason), (Phase.FAIL, 'UNKNOWN_TARGET'))

    def test_damage_event_invalid_source(self):
        c = ready()
        c.begin_window(samples(), 1)
        c.damage_event(REFS['enemy'], Ref(True, 1), 2)  # bool identity invalid
        self.assertEqual(c.phase, Phase.INCOMPLETE)

    # --- clock boundaries -----------------------------------------------------

    def test_gap_exactly_max_gap_allowed(self):
        c = ready()
        c.begin_window(samples(), 1); c.end_window(samples(), 4)
        # gap exactly 0.25 == max_gap: allowed
        self.assertTrue(c.begin_window(samples(), 4.25))
        c.abort()

    def test_gap_just_over_max_gap_incomplete(self):
        c = ready()
        c.begin_window(samples(), 1); c.end_window(samples(), 4)
        self.assertFalse(c.begin_window(samples(), 4.250001))
        self.assertEqual(c.reason, 'GAP_TOO_LONG')

    def test_window_exact_duration_allowed(self):
        c = ready()
        c.begin_window(samples(), 1)
        self.assertTrue(c.end_window(samples(), 1 + 3.0))
        self.assertEqual(c.phase, Phase.GAP)

    def test_window_duration_plus_quarter_allowed(self):
        c = ready()
        c.begin_window(samples(), 1)
        # exactly duration + 0.25 is allowed (> triggers LATE_CALLBACK)
        self.assertTrue(c.end_window(samples(), 1 + 3.25))
        self.assertEqual(c.phase, Phase.GAP)

    def test_window_just_over_late_is_incomplete(self):
        c = ready()
        c.begin_window(samples(), 1)
        self.assertFalse(c.end_window(samples(), 1 + 3.250001))
        self.assertEqual(c.reason, 'LATE_CALLBACK')

    def test_clock_reverse_in_gap_is_incomplete(self):
        c = ready()
        c.begin_window(samples(), 1); c.end_window(samples(), 4)
        self.assertFalse(c.begin_window(samples(), 3.9))
        self.assertEqual(c.reason, 'CLOCK_INVALID')

    # --- interruption before/during/after ------------------------------------

    def test_abort_in_gap(self):
        c = ready()
        c.begin_window(samples(), 1); c.end_window(samples(), 4)
        c.abort()
        self.assertEqual(c.phase, Phase.ABORTED)
        removed = c.cleanup()
        self.assertEqual(set(removed), set(REFS.values()))

    def test_abort_in_window2(self):
        c = ready()
        c.begin_window(samples(), 1); c.end_window(samples(), 4)
        c.begin_window(samples(), 4.1)
        c.abort()
        self.assertEqual(c.phase, Phase.ABORTED)
        self.assertEqual(c.windows[1].after, {})

    def test_events_after_terminal_not_counted(self):
        c = ready()
        c.begin_window(samples(), 1); c.end_window(samples(), 4)
        c.begin_window(samples(), 4.1); c.end_window(samples(), 7.1)
        self.assertEqual(c.phase, Phase.PASS)
        before_total = c.total_events
        c.damage_event(REFS['enemy'], None, 8)
        c.damage_batch([(REFS['ally'], None)], 8.1)
        self.assertEqual(c.total_events, before_total)
        self.assertEqual(c.phase, Phase.PASS)

    # --- record ordering under truncation ------------------------------------

    def test_record_order_preserved_under_cap(self):
        c = Controller(log_cap=3)
        c.start(True, REFS, 0)
        c.begin_window(samples(), 1)
        # Single batch of 4 events: 3 stored, 1 overflows; terminal set after loop.
        c.damage_batch([
            (REFS['enemy'], None), (REFS['ally'], None),
            (REFS['hero'], None), (REFS['enemy'], None),
        ], 1.1)
        self.assertEqual((c.phase, c.reason, c.overflow), (Phase.INCOMPLETE, 'OVERFLOW', 1))
        self.assertEqual(len(c.records), 3)
        self.assertEqual(c.records, [
            ('WINDOW1', 'enemy', 'UNKNOWN'),
            ('WINDOW1', 'ally', 'UNKNOWN'),
            ('WINDOW1', 'hero', 'UNKNOWN'),
        ])


if __name__ == '__main__':
    unittest.main()
