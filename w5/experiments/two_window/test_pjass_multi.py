"""PJass syntax/typing verification for the offline multi-field JASS sketch.

Runs pjass 1.26 with common.j and Blizzard.j on the synthetic JASS files.
This only validates JASS syntax and types — it does not execute the driver,
does not load a map, and is not a game test.
"""
import subprocess, unittest, os

PJASS = '/tmp/torvin-pjass/pjass'
COMMON = '/home/user/.cache/w5-private/common.j'
BLIZZARD = '/home/user/.cache/w5-private/Blizzard.j'
JASS_DIR = os.path.dirname(os.path.abspath(__file__))


def run_pjass(*paths):
    """Return (returncode, combined_output) from pjass."""
    proc = subprocess.run(
        [PJASS, COMMON, BLIZZARD, *paths],
        capture_output=True, text=True
    )
    return proc.returncode, proc.stdout + proc.stderr


class PjassMultiField(unittest.TestCase):
    def test_probe_parses(self):
        rc, out = run_pjass(
            os.path.join(JASS_DIR, 'offline_multi_probe.j')
        )
        self.assertEqual(rc, 0, f'pjass failed on offline_multi_probe.j:\n{out}')
        self.assertIn('Parse successful', out)

    def test_driver_parses(self):
        rc, out = run_pjass(
            os.path.join(JASS_DIR, 'offline_multi_probe.j'),
            os.path.join(JASS_DIR, 'offline_multi_driver.j')
        )
        self.assertEqual(rc, 0, f'pjass failed on driver:\n{out}')
        self.assertIn('Parse successful', out)

    def test_line_count_reasonable(self):
        rc, out = run_pjass(
            os.path.join(JASS_DIR, 'offline_multi_probe.j'),
            os.path.join(JASS_DIR, 'offline_multi_driver.j')
        )
        self.assertEqual(rc, 0)
        # Confirm both files were actually parsed (not skipped)
        self.assertIn('offline_multi_probe.j', out)
        self.assertIn('offline_multi_driver.j', out)


if __name__ == '__main__':
    unittest.main()
