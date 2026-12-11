"""Synthetic offline tests for the multi-field shared-quota model.

No Warcraft handles, no native calls, no game damage/windows, no object data.
Verifies model-internal guards only — not engine semantics.
"""
import unittest
from multi_field_model import MultiFieldController, Ref, Sample, ROLES, TERMINAL

REFS = {r: Ref(r, 1) for r in ROLES}


def samples(h=100.0, e=5000.0, a=5000.0):
    return {r: Sample(REFS[r], hp) for r, hp in zip(ROLES, (h, e, a))}


def start_field(c, field_id, at=0.0):
    c.add_field(field_id)
    assert c.start_field(field_id, True, REFS, at), f'{field_id} start'


class MultiFieldRoundRobin(unittest.TestCase):
    """service_round enforces strict alternation between fields."""

    def test_service_round_turn_order(self):
        c = MultiFieldController(log_cap=16)
        start_field(c, 'A', 0)
        start_field(c, 'B', 0)
        # B is not first in order
        self.assertFalse(c.service_round('B', 'begin_window', samples=samples(), at=0.1))
        self.assertEqual(c.field_order, ['A', 'B'])
        # A takes its turn and moves to back
        self.assertTrue(c.service_round('A', 'begin_window', samples=samples(), at=0))
        self.assertEqual(c.field_order, ['B', 'A'])
        # B now goes
        self.assertTrue(c.service_round('B', 'begin_window', samples=samples(), at=0.1))
        self.assertEqual(c.field_order, ['A', 'B'])
        # unknown field blocks order without advancing
        self.assertFalse(c.service_round('C', 'begin_window', samples=samples(), at=0.2))
        self.assertEqual(c.field_order, ['A', 'B'])

    def test_service_round_unknown_field(self):
        c = MultiFieldController()
        c.add_field('A')
        self.assertFalse(c.service_round('ghost', 'begin_window', samples=samples(), at=0))

    def test_service_round_unknown_action(self):
        c = MultiFieldController()
        c.add_field('A')
        self.assertFalse(c.service_round('A', 'bogus_action'))


class MultiFieldDirect(unittest.TestCase):
    """Direct controller-method calls for internal-logic tests."""

    def test_two_fields_independent_pass(self):
        c = MultiFieldController(log_cap=16)
        start_field(c, 'A'); start_field(c, 'B')
        c.begin_window('A', samples(), 0); c.end_window('A', samples(), 3)
        c.begin_window('A', samples(), 3.125); c.end_window('A', samples(), 6.125)
        self.assertEqual(c.fields['A'].phase, 'PASS')
        c.begin_window('B', samples(), 0); c.end_window('B', samples(), 3)
        c.begin_window('B', samples(), 3.125); c.end_window('B', samples(), 6.125)
        self.assertEqual(c.fields['B'].phase, 'PASS')

    def test_damage_in_one_field_does_not_block_other(self):
        c = MultiFieldController(log_cap=16)
        start_field(c, 'A'); start_field(c, 'B')
        c.begin_window('A', samples(), 0)
        c.damage_batch('A', [(REFS['enemy'], None)], 0.1)
        self.assertEqual(c.fields['A'].phase, 'FAIL')
        # B unaffected
        c.begin_window('B', samples(), 0.2)
        self.assertEqual(c.fields['B'].phase, 'WINDOW1')

    def test_overflow_isolation_between_fields(self):
        c = MultiFieldController(log_cap=3)
        start_field(c, 'A'); start_field(c, 'B')
        # Single batch of 4 events: 3 stored, 1 overflows → A terminal INCOMPLETE
        c.begin_window('A', samples(), 0)
        c.damage_batch('A', [(REFS['enemy'], None), (REFS['ally'], None), (REFS['hero'], None), (REFS['enemy'], None)], 0.1)
        self.assertEqual((c.fields['A'].phase, c.fields['A'].reason), ('INCOMPLETE', 'OVERFLOW'))
        self.assertEqual(c.fields['A'].overflow, 1)
        self.assertEqual(len(c.fields['A'].records), 3)
        # B with same cap: batch of 3 fits entirely, no overflow
        c.begin_window('B', samples(), 0.2)
        c.damage_batch('B', [(REFS['enemy'], None), (REFS['ally'], None), (REFS['hero'], None)], 0.3)
        self.assertEqual((c.fields['B'].phase, c.fields['B'].reason), ('FAIL', 'DAMAGE_EVENT'))
        self.assertEqual(c.fields['B'].overflow, 0)
        self.assertEqual(len(c.fields['B'].records), 3)

    def test_overflow_sets_incomplete_terminal(self):
        c = MultiFieldController(log_cap=1)
        start_field(c, 'A')
        c.begin_window('A', samples(), 0)
        c.damage_batch('A', [(REFS['enemy'], None), (REFS['ally'], None)], 0.1)
        self.assertEqual((c.fields['A'].phase, c.fields['A'].reason), ('INCOMPLETE', 'OVERFLOW'))

    # --- cleanup / removal lifecycle --------------------------------------

    def test_cleanup_all_terminal_fields(self):
        c = MultiFieldController(log_cap=16)
        start_field(c, 'A'); start_field(c, 'B')
        fa, fb = c.fields['A'], c.fields['B']
        c.begin_window('A', samples(), 0); c.end_window('A', samples(), 3)
        c.begin_window('A', samples(), 3.125); c.end_window('A', samples(), 6.125)
        self.assertEqual(fa.phase, 'PASS')
        c.begin_window('B', samples(), 0)
        c.damage_batch('B', [(REFS['enemy'], None)], 0.1)
        self.assertEqual(fb.phase, 'FAIL')
        cleaned = c.global_cleanup()
        self.assertEqual(set(cleaned), {'A', 'B'})
        self.assertTrue(fa.cleaned and fb.cleaned)
        self.assertEqual(set(fa.cleanup_attempts), set(REFS.values()))
        self.assertEqual(set(fb.cleanup_attempts), set(REFS.values()))

    def test_cleanup_before_terminal_is_noop(self):
        c = MultiFieldController(log_cap=16)
        c.add_field('A')
        c.start_field('A', True, REFS, 0)
        self.assertFalse(c._cleanup_field('A'))
        self.assertFalse(c.fields['A'].cleaned)

    def test_remove_only_terminal(self):
        c = MultiFieldController(log_cap=16)
        c.add_field('A')
        c.start_field('A', True, REFS, 0)
        self.assertFalse(c.remove_field('A'))  # not terminal
        fa = c.fields['A']
        c.begin_window('A', samples(), 0); c.end_window('A', samples(), 3)
        c.begin_window('A', samples(), 3.125); c.end_window('A', samples(), 6.125)
        self.assertTrue(c.remove_field('A'))
        self.assertNotIn('A', c.fields)

    def test_remove_non_terminal_field(self):
        c = MultiFieldController(log_cap=16)
        start_field(c, 'A')
        self.assertFalse(c.remove_field('A'))

    # --- id reuse after deletion ------------------------------------------

    def test_field_id_reuse_after_removal(self):
        c = MultiFieldController(log_cap=16)
        start_field(c, 'A')
        fa = c.fields['A']
        c.begin_window('A', samples(), 0); c.end_window('A', samples(), 3)
        c.begin_window('A', samples(), 3.125); c.end_window('A', samples(), 6.125)
        self.assertTrue(c.remove_field('A'))
        self.assertTrue(c.add_field('A'))
        new_refs = {r: Ref(r, 2) for r in ROLES}
        self.assertTrue(c.start_field('A', True, new_refs, 10))
        self.assertEqual(c.fields['A'].refs['hero'], Ref('hero', 2))

    # --- interruption outcomes --------------------------------------------

    def test_fail_field_stays_terminal_no_more_events(self):
        c = MultiFieldController(log_cap=16)
        start_field(c, 'A')
        fa = c.fields['A']
        c.begin_window('A', samples(), 0)
        c.damage_batch('A', [(REFS['enemy'], None)], 0.1)
        self.assertEqual(fa.phase, 'FAIL')
        fa.cleaned = True  # simulate cleanup
        before = fa.total_events
        c.damage_batch('A', [(REFS['enemy'], None)], 0.2)
        # phase not in allowed set → damage_batch returns early, no count
        self.assertEqual(fa.total_events, before)

    # --- clock / gap across fields -----------------------------------------

    def test_gap_too_long_in_one_field(self):
        c = MultiFieldController(log_cap=16)
        start_field(c, 'A')
        fa = c.fields['A']
        c.begin_window('A', samples(), 0); c.end_window('A', samples(), 3)
        self.assertFalse(c.begin_window('A', samples(), 3.5))
        self.assertEqual(fa.reason, 'GAP_TOO_LONG')

    def test_short_window_in_one_field(self):
        c = MultiFieldController(log_cap=16)
        start_field(c, 'A')
        fa = c.fields['A']
        c.begin_window('A', samples(), 0)
        self.assertFalse(c.end_window('A', samples(), 2.9))
        self.assertEqual(fa.reason, 'SHORT_WINDOW')

    def test_late_window_in_one_field(self):
        c = MultiFieldController(log_cap=16)
        start_field(c, 'A')
        fa = c.fields['A']
        c.begin_window('A', samples(), 0)
        self.assertFalse(c.end_window('A', samples(), 3.26))
        self.assertEqual(fa.reason, 'LATE_CALLBACK')

    def test_clock_reverse_in_gap(self):
        c = MultiFieldController(log_cap=16)
        start_field(c, 'A')
        fa = c.fields['A']
        c.begin_window('A', samples(), 0); c.end_window('A', samples(), 3)
        self.assertFalse(c.begin_window('A', samples(), 2.9))
        self.assertEqual(fa.reason, 'CLOCK_INVALID')

    # --- hp and ref validation --------------------------------------------

    def test_hp_changed_in_gap_is_fail(self):
        c = MultiFieldController(log_cap=16)
        start_field(c, 'A')
        fa = c.fields['A']
        c.begin_window('A', samples(), 0)
        c.end_window('A', samples(h=99.0), 3)
        self.assertEqual((fa.phase, fa.reason), ('FAIL', 'HP_CHANGED'))

    def test_ref_replaced_is_incomplete(self):
        c = MultiFieldController(log_cap=16)
        start_field(c, 'A')
        fa = c.fields['A']
        c.begin_window('A', samples(), 0)
        tampered = dict(samples()); tampered['ally'] = Sample(Ref('ally', 2), 5000.0)
        c.end_window('A', tampered, 3)
        self.assertEqual(fa.reason, 'REF_MISSING_OR_REPLACED')

    def test_unregistered_target_is_unknown(self):
        c = MultiFieldController(log_cap=16)
        start_field(c, 'A')
        fa = c.fields['A']
        c.begin_window('A', samples(), 0)
        c.damage_batch('A', [(Ref('intruder', 1), None)], 0.1)
        self.assertEqual((fa.phase, fa.reason), ('FAIL', 'UNKNOWN_TARGET'))

    def test_partial_batch_overflow(self):
        c = MultiFieldController(log_cap=3)
        start_field(c, 'A')
        fa = c.fields['A']
        c.begin_window('A', samples(), 0)
        c.damage_batch('A', [
            (REFS['enemy'], None), (REFS['ally'], None),
            (REFS['hero'], None), (REFS['enemy'], None),
        ], 0.1)
        self.assertEqual((fa.phase, fa.reason, fa.overflow), ('INCOMPLETE', 'OVERFLOW', 1))
        self.assertEqual(len(fa.records), 3)

    def test_empty_batch_is_noop(self):
        c = MultiFieldController(log_cap=16)
        start_field(c, 'A')
        fa = c.fields['A']
        c.begin_window('A', samples(), 0)
        c.damage_batch('A', [], 0.1)
        self.assertEqual(fa.phase, 'WINDOW1')
        self.assertEqual(fa.total_events, 0)

    def test_invalid_event_ref(self):
        c = MultiFieldController(log_cap=16)
        start_field(c, 'A')
        fa = c.fields['A']
        c.begin_window('A', samples(), 0)
        c.damage_batch('A', [(Ref(True, 1), None)], 0.1)  # bool identity invalid
        self.assertEqual(fa.phase, 'INCOMPLETE')
        self.assertEqual(fa.reason, 'EVENT_INVALID')

    # --- summary output -----------------------------------------------------

    def test_summary_structure(self):
        c = MultiFieldController(log_cap=16)
        start_field(c, 'A'); start_field(c, 'B')
        s = c.summary()
        self.assertIn('A', s['fields'])
        self.assertIn('B', s['fields'])
        self.assertEqual(s['cleaned_fields'], [])
        self.assertEqual(s['global_overflow'], 0)


class MultiFieldEdgeCases(unittest.TestCase):
    def test_add_duplicate_field_id_rejected(self):
        c = MultiFieldController()
        self.assertTrue(c.add_field('A'))
        self.assertFalse(c.add_field('A'))

    def test_add_empty_field_id_rejected(self):
        c = MultiFieldController()
        self.assertFalse(c.add_field(''))
        self.assertFalse(c.add_field(None))

    def test_remove_unknown_field_rejected(self):
        c = MultiFieldController()
        self.assertFalse(c.remove_field('ghost'))

    def test_start_unknown_field_rejected(self):
        c = MultiFieldController()
        self.assertFalse(c.start_field('ghost', True, REFS, 0))

    def test_start_non_idle_field_rejected(self):
        c = MultiFieldController(log_cap=16)
        start_field(c, 'A')
        self.assertFalse(c.start_field('A', True, REFS, 0.1))

    def test_service_advances_on_mutating_actions(self):
        c = MultiFieldController(log_cap=16)
        c.add_field('A'); c.add_field('B')
        self.assertEqual(c.field_order, ['A', 'B'])
        start_field(c, 'A', 0)
        c.service_round('A', 'begin_window', samples=samples(), at=0)
        self.assertEqual(c.field_order, ['B', 'A'])
        # cleanup on not-terminal field: returns False but is mutating action → still advances
        self.assertFalse(c.service_round('B', 'cleanup'))
        self.assertEqual(c.field_order, ['A', 'B'])


if __name__ == '__main__':
    unittest.main()
