import unittest
from unittest.mock import patch
import cast_ability_summary as summary
class SummaryTests(unittest.TestCase):
    def test_rejects_wrong_hash_without_parsing(self):
        with patch.object(summary.abilities,'parse') as parse:
            with self.assertRaises(ValueError):summary.summarize(b'not expected')
            parse.assert_not_called()
    def test_does_not_change_targets_if_parser_fails(self):
        old=summary.abilities.TARGETS
        with patch.object(summary.hashlib,'sha256') as sha, patch.object(summary.abilities,'parse',side_effect=ValueError):
            sha.return_value.hexdigest.return_value=summary.EXPECTED
            with self.assertRaises(ValueError):summary.summarize(b'fake')
        self.assertIs(summary.abilities.TARGETS,old)
    def test_declared_levels_ambiguity_is_not_inferred(self):
        records=[dict(new=i,old='ANcl',table='custom',count=1,fields=[dict(field='alev',level=0,column=0,type=0,value=20)]) for i in sorted(summary.TARGETS)]
        with patch.object(summary.hashlib,'sha256') as sha, patch.object(summary.abilities,'parse',return_value=records):
            sha.return_value.hexdigest.return_value=summary.EXPECTED
            self.assertTrue(all(r['declared_levels']==20 for r in summary.summarize(b'fake')))
            records[0]['fields'].append(records[0]['fields'][0].copy())
            self.assertIsNone(summary.summarize(b'fake')[0]['declared_levels'])
    def test_output_drops_field_values_and_rejects_duplicates(self):
        records=[dict(new=i,old='ANcl',table='custom',count=1,fields=[dict(field='test',level=1,column=0,type=3,value='private')]) for i in sorted(summary.TARGETS)]
        with patch.object(summary.hashlib,'sha256') as sha, patch.object(summary.abilities,'parse',return_value=records):
            sha.return_value.hexdigest.return_value=summary.EXPECTED
            self.assertNotIn('private',str(summary.summarize(b'fake')))
            summary.abilities.parse.assert_called_once_with(b'fake', targets=summary.TARGETS)
            records[0]['new']=records[1]['new']
            with self.assertRaises(ValueError):summary.summarize(b'fake')
if __name__=='__main__':unittest.main()
