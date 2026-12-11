import unittest
from unittest.mock import patch
import order_overlap_summary as s
def record(ident,value='private'):
    return {'new':ident,'fields':[{'field':'Ncl6','level':1,'column':6,'type':3,'value':value}]}
class Tests(unittest.TestCase):
    def test_equal_only_and_no_strings_leaked(self):
        rs=[record(i,'same' if i in ('TW01','TW05') else i+'-secret') for i in sorted(s.TARGETS)]
        r=s.compare(rs);self.assertEqual(r['same_explicit_value_groups'],[['TW01','TW05']]);self.assertEqual(r['incomplete'],[])
        self.assertNotIn('secret',str(r));self.assertNotIn("'same'",str(r))
    def test_missing_and_ambiguous_are_incomplete(self):
        rs=[record(i) for i in sorted(s.TARGETS) if i!='TV15']
        rs[0]['fields'].append(dict(rs[0]['fields'][0]))
        result=s.compare(rs);self.assertIn('TV15',result['incomplete']);self.assertIn(rs[0]['new'],result['incomplete'])
    def test_wrong_type_empty_and_column_are_incomplete(self):
        rs=[record('TW05')];rs[0]['fields'][0]['value']=''
        self.assertIn('TW05',s.compare(rs)['incomplete'])
        rs[0]['fields'][0].update(value='x',column=0)
        self.assertIn('TW05',s.compare(rs)['incomplete'])
    def test_duplicate_objects_rejected(self):
        with self.assertRaises(ValueError):s.compare([record('TW05'),record('TW05')])
    def test_wrong_hash_never_parsed(self):
        with patch.object(s.inspect_abilities,'parse') as p:
            with self.assertRaises(ValueError):s.summarize(b'bad')
            p.assert_not_called()
if __name__=='__main__':unittest.main()
