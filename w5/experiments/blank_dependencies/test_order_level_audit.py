import unittest
from unittest.mock import patch
import order_level_audit as a
def make():
    return [{'new':i,'fields':[{'field':'Ncl6','level':n,'column':6,'type':3,'value':'sensitive'} for n in a.LEVELS]} for i in a.IDS]
class LevelAudit(unittest.TestCase):
    def test_all_equal_and_no_order_values_emitted(self):
        result=a.compare(make()); self.assertEqual(len(result),20)
        self.assertTrue(all(x['same_explicit_value_groups']==[list(a.IDS)] and not x['incomplete'] for x in result))
        self.assertNotIn('sensitive',str(result))
    def test_distinct_one_level_does_not_affect_others(self):
        rs=make();rs[0]['fields'][9]['value']='different'
        result=a.compare(rs);self.assertEqual(result[9]['same_explicit_value_groups'],[list(a.IDS[1:])]);self.assertEqual(result[8]['same_explicit_value_groups'],[list(a.IDS)])
    def test_missing_one_level_never_means_complete(self):
        rs=make();rs[0]['fields'].pop(5);self.assertEqual(a.compare(rs)[5]['incomplete'],['TW01'])
    def test_duplicate_field_and_wrong_type_are_incomplete(self):
        rs=make();rs[0]['fields'].append(dict(rs[0]['fields'][0]));rs[1]['fields'][0]['type']=0
        self.assertEqual(a.compare(rs)[0]['incomplete'],['TW01','TW02'])
    def test_missing_or_duplicate_object(self):
        rs=make();rs.pop();self.assertTrue(all(x['incomplete']==['TW05'] for x in a.compare(rs)))
        with self.assertRaises(ValueError):a.compare(rs+[rs[0]])
    def test_hash_refuses_parse(self):
        with patch.object(a.inspect_abilities,'parse') as p:
            with self.assertRaises(ValueError):a.summarize(b'wrong')
            p.assert_not_called()
if __name__=='__main__':unittest.main()
