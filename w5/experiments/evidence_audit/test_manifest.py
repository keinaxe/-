import hashlib,tempfile,unittest
from pathlib import Path
from check_manifest import check
class AuditTests(unittest.TestCase):
    def test_matching_and_mismatched_files(self):
        with tempfile.TemporaryDirectory() as d:
            p=Path(d);(p/'a').write_bytes(b'original');(p/'b').write_bytes(b'changed')
            h=hashlib.sha256(b'original').hexdigest()
            r=check(p,p,{'a':('repo','a',h),'b':('qa','b',h)})
            self.assertEqual(r['a']['status'],'MATCH');self.assertEqual(r['b']['status'],'MISMATCH')
    def test_missing_is_not_success(self):
        with tempfile.TemporaryDirectory() as d:self.assertEqual(check(d,d,{'x':('qa','missing','0'*64)})['x']['status'],'MISSING')
    def test_directory_is_unreadable(self):
        with tempfile.TemporaryDirectory() as d:self.assertEqual(check(d,d,{'x':('qa','.','0'*64)})['x']['status'],'UNREADABLE')
    def test_exact_bytes_including_empty(self):
        with tempfile.TemporaryDirectory() as d:
            p=Path(d);(p/'empty').write_bytes(b'');h=hashlib.sha256(b'').hexdigest()
            self.assertEqual(check(p,p,{'x':('repo','empty',h)})['x']['status'],'MATCH')
if __name__=='__main__':unittest.main()
