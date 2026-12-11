import unittest
from scheduler_model import Field

class ModelTests(unittest.TestCase):
    def test_81_three_pulses_chunked(self):
        f = Field(1, 7); live = {(i, 1) for i in range(81)}; events = []
        for p in (1, 2, 3): f.pulse(p, sorted(live))
        calls = 0
        while f.queue:
            self.assertLessEqual(f.step(8, live, lambda *e: events.append(e)), 8)
            calls += 1
        self.assertEqual((len(events), calls, len(f.completed)), (243, 31, 243))
        self.assertEqual(len(set(events)), 243)

    def test_two_fields_independent(self):
        live = {(1, 1)}; events = []; a, b = Field(1, 7), Field(2, 7)
        a.pulse(1, live); b.pulse(1, live)
        for f in (a, b): f.step(1, live, lambda *e: events.append(e))
        self.assertEqual({e[0] for e in events}, {1, 2})

    def test_generation_removal_recreation(self):
        f = Field(1, 7); f.pulse(1, [(9, 1)]); events = []
        f.step(1, {(9, 2)}, lambda *e: events.append(e))
        f.pulse(2, [(9, 2)]); f.step(1, {(9, 2)}, lambda *e: events.append(e))
        self.assertEqual(events, [(1, 7, 2, (9, 2))])

    def test_enter_exit_snapshots(self):
        f = Field(1, 7); live = {(1, 1), (2, 1)}; events = []
        f.pulse(1, [(1, 1)]); f.pulse(2, [(2, 1)]); f.pulse(3, [])
        f.step(10, live, lambda *e: events.append(e))
        self.assertEqual([(e[2], e[3]) for e in events], [(1, (1, 1)), (2, (2, 1))])

    def test_exception_is_not_retried_but_completion_unknown(self):
        f = Field(1, 7); f.pulse(1, [(1, 1), (2, 1)]); events = []
        def fail(*event):
            events.append(event); raise RuntimeError('callback interrupted')
        with self.assertRaises(RuntimeError): f.step(2, {(1, 1), (2, 1)}, fail)
        f.step(2, {(1, 1), (2, 1)}, lambda *e: events.append(e))
        self.assertEqual(len(events), 2)
        self.assertIn((1, (1, 1)), f.attempted)
        self.assertNotIn((1, (1, 1)), f.completed)

    def test_cancel_and_duplicate_rejected(self):
        f = Field(1, 7); f.pulse(1, [(1, 1)])
        with self.assertRaises(ValueError): f.pulse(1, [])
        f.cancel(); self.assertEqual(len(f.queue), 0)
        self.assertEqual(f.step(1, {(1, 1)}, lambda *e: self.fail()), 0)

if __name__ == '__main__': unittest.main(verbosity=2)
