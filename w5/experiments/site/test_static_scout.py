import unittest
from static_scout import inventory,distances,FUNCTIONS

def fixture(line="set u = CreateUnit( p, 'zcso', 3.0, 4.0, 0.0 )"):
    return ''.join(f'function {n} takes nothing returns nothing\nlocal player p = { {"8":"Player(8)", "11":"Player(11)", "neutral-passive":"Player(PLAYER_NEUTRAL_PASSIVE)"}[owner]}\n{line}\nendfunction\n' for n,owner in FUNCTIONS.items())
class ScoutTests(unittest.TestCase):
    def test_four(self): self.assertEqual(len(inventory(fixture())),4)
    def test_distance(self): self.assertEqual(distances([('8','zcso',3.,4.)],0,0)[0][0],5)
    def test_owner_mismatch_fails_closed(self):
        with self.assertRaises(ValueError): inventory(fixture().replace("Player(8)","Player(7)"))
    def test_missing_function(self):
        with self.assertRaises(ValueError): inventory('')
    def test_unsupported_fails_closed(self):
        with self.assertRaises(ValueError): inventory(fixture("set u = CreateUnit( p, 'zcso', x, 4.0, 0.0 )"))
if __name__=='__main__': unittest.main()
