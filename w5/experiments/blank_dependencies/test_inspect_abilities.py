import struct, unittest
from inspect_abilities import parse, audit

def i(n): return struct.pack('<i',n)
def fixture(): return i(2)+i(0)+i(1)+b'ANcl'+b'TRQ1'+i(1)+b'Ncl6'+i(3)+i(1)+i(6)+b'thunderbolt\0'+bytes(4)
class TestAbilities(unittest.TestCase):
    def test_parse(self):
        a=parse(fixture())[0]; self.assertEqual((a['old'],a['new'],a['fields'][0]['level'],a['fields'][0]['value']),('ANcl','TRQ1',1,'thunderbolt'))
    def test_explicit_selection_is_isolated(self):
        self.assertEqual(parse(fixture(),targets={'TW05'}),[])
        self.assertEqual(parse(fixture(),targets={'TRQ1'})[0]['new'],'TRQ1')
        self.assertEqual(parse(fixture())[0]['new'],'TRQ1')
    def test_short(self):
        with self.assertRaises(ValueError): parse(fixture()[:-1])
    def test_version(self):
        with self.assertRaises(ValueError): parse(i(3)+fixture()[4:])
    def test_extra(self):
        with self.assertRaises(ValueError): parse(fixture()+b'x')
    def test_hash(self):
        with self.assertRaises(ValueError): audit(fixture())
if __name__ == '__main__': unittest.main()
