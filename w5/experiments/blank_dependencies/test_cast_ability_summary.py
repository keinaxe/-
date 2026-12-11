import unittest
from unittest.mock import patch
import cast_ability_summary as summary
class SummaryTests(unittest.TestCase):
    def test_rejects_wrong_hash_without_parsing(self):
        with patch.object(summary.abilities,'parse') as parse:
            with self.assertRaises(ValueError):summary.summarize(b'not expected')
            parse.assert_not_called()
    def test_restores_targets_if_parser_fails(self):
        old=summary.abilities.TARGETS
        with patch.object(summary.hashlib,'sha256') as sha, patch.object(summary.abilities,'parse',side_effect=ValueError):
            sha.return_value.hexdigest.return_value=summary.EXPECTED
            with self.assertRaises(ValueError):summary.summarize(b'fake')
        self.assertIs(summary.abilities.TARGETS,old)
    def test_output_drops_field_values_and_rejects_duplicates(self):
        records=[dict(new=i,old='ANcl',table='custom',count=1,fields=[dict(level=1,value='private')]) for i in sorted(summary.TARGETS)]
        with patch.object(summary.hashlib,'sha256') as sha, patch.object(summary.abilities,'parse',return_value=records):
            sha.return_value.hexdigest.return_value=summary.EXPECTED
            self.assertNotIn('private',str(summary.summarize(b'fake')))
            records[0]['new']=records[1]['new']
            with self.assertRaises(ValueError):summary.summarize(b'fake')
if __name__=='__main__':unittest.main()
