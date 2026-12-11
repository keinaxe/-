import struct, unittest
from inspect_units import parse, audit

def i(n): return struct.pack('<i',n)
def fixture():
    return i(2)+i(0)+i(1)+b'hfoo'+b'tvDT'+i(2)+b'uaen'+i(0)+i(0)+bytes(4)+b'uabi'+i(3)+b'\0'+bytes(4)
class Tests(unittest.TestCase):
    def test_parse(self):
        o=parse(fixture()); self.assertEqual((o[0]['old'],o[0]['new'],o[0]['fields'][1]['value']),('hfoo','tvDT',''))
    def test_truncated(self):
        with self.assertRaises(ValueError): parse(fixture()[:-1])
    def test_version(self):
        with self.assertRaises(ValueError): parse(i(7)+fixture()[4:])
    def test_trailing(self):
        with self.assertRaises(ValueError): parse(fixture()+b'x')
    def test_hash_gate(self):
        with self.assertRaises(ValueError): audit(fixture())
if __name__ == '__main__': unittest.main()
