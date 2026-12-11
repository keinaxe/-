import unittest
from classify_q1 import classify

def fixture():
    lines=['Q1|C|1|123|0.00|0.00|-500.00|800.00|-400.00|400.00|1',
           'Q1|RUN|1|0|0|0|0',
           'Q1|S|1|0|0|0|1|1|3|3|8|4|0|1|0',
           'Q1|O|1|1|1|1|1|1|1',
           'Q1|M|NA|NA|NA|NA',
           'Q1|W|1|16|-1|1.00|1.10']
    for n,f in enumerate((0,1,4,5)):
        lines.append(f'Q1|E|{n}|3|{f}|-1|-1|1.00')
    for f in range(8):
        pages={0:'1|1|1|1|1',1:'0|0|0|0|0|0|0|0',
               2:'1|1|0|0|NA|NA|NA|NA' if f in (0,1,4,5) else 'NA|NA|NA|NA|1|1|0|0',
               3:'0|0|0|0|0|0|0|0|0|0' if f in (6,7) else 'NA|NA|NA|NA|NA|0|0|0|0|0',
               4:'0|0|0|1|2|NA|NA|3|3' if f in (0,1,4,5) else ('0|0|0|1|2|2|2|3|3' if f in (2,3) else '0|0|0|1|2|0|0|3|3'),
               5:'0|0|0|0|NA|NA|NA|NA',6:'NA|NA|NA|NA|NA|NA',7:'0|0|0|0|0|0|NA|NA|3'}
        lines += [f'Q1|G|{f}|{p}|{v}' for p,v in pages.items()]
    for f in (6,7):
        for i in range(16):lines.append(f'Q1|R|{f}|{i}|1')
    return lines

class Q1Tests(unittest.TestCase):
    def test_complete_control(self):
        self.assertEqual(classify(fixture()).state,'LOG_COMPLETE_NO_NULL_MEMBER_FLAG')
    def test_removal_hook_order(self):
        a=fixture(); a[a.index('Q1|RUN|1|0|0|0|0')]='Q1|RUN|1|0|0|1|0'; a[a.index('Q1|M|NA|NA|NA|NA')]='Q1|M|1|0|123|NA'
        for f in range(8):
            old=f'Q1|G|{f}|7|0|0|0|0|0|0|NA|NA|3'
            a[a.index(old)]=f'Q1|G|{f}|7|0|0|0|0|0|0|1|NA|3'
        for f in (4,5):
            old=f'Q1|G|{f}|6|NA|NA|NA|NA|NA|NA'
            a[a.index(old)]=f'Q1|G|{f}|6|0|0|1|NA|NA|NA'
        self.assertEqual(classify(a).state,'LOG_COMPLETE_NO_NULL_MEMBER_FLAG')
    def test_unknown_read_position(self):
        a=fixture(); old='Q1|G|0|3|NA|NA|NA|NA|NA|0|0|0|0|0'
        a[a.index(old)]='Q1|G|0|3|NA|NA|NA|NA|NA|1|0|0|0|0'
        self.assertEqual(classify(a).state,'INCOMPLETE')
    def test_null_with_a_member(self):
        a=fixture(); i=a.index('Q1|G|0|1|0|0|0|0|0|0|0|0'); a[i]='Q1|G|0|1|0|0|0|0|0|0|1|0'
        self.assertEqual(classify(a).state,'OBSERVED_NULL_WITH_MEMBER')
    def test_null_with_b_member(self):
        a=fixture(); i=a.index('Q1|G|1|1|0|0|0|0|0|0|0|0'); a[i]='Q1|G|1|1|0|0|0|0|0|0|0|1'
        self.assertEqual(classify(a).state,'OBSERVED_NULL_WITH_MEMBER')
    def test_overflow(self):
        a=fixture(); i=a.index('Q1|G|6|3|0|0|0|0|0|0|0|0|0|0'); a[i]='Q1|G|6|3|0|0|0|0|1|0|0|0|0|0'
        self.assertEqual(classify(a).state,'INCOMPLETE')
    def test_timeout(self):
        a=fixture(); i=next(i for i,x in enumerate(a) if x.startswith('Q1|S|')); a[i]='Q1|S|1|0|1|1|1|1|3|3|8|4|0|1|0'
        self.assertEqual(classify(a).state,'INCOMPLETE')
    def test_missing_record(self):
        a=fixture(); a.remove('Q1|E|0|3|0|-1|-1|1.00')
        self.assertEqual(classify(a).state,'INCOMPLETE')
    def test_unfinished(self):
        self.assertEqual(classify(['Q1|ERR|NOT_DONE']).state,'INCOMPLETE')
    def test_wrong_number_of_fields(self):
        self.assertEqual(classify(['Q1|S|1|0']).state,'INVALID')
    def test_bad_index(self):
        self.assertEqual(classify(['Q1|G|8|0|1|1|1|1|1']).state,'INVALID')
    def test_bad_boolean(self):
        self.assertEqual(classify(['Q1|O|1|1|1|1|1|1|2']).state,'INVALID')
    def test_duplicate(self):
        a=fixture(); a.append(a[0]); self.assertEqual(classify(a).state,'INVALID')
    def test_ring_loss(self):
        a=fixture(); i=next(i for i,x in enumerate(a) if x.startswith('Q1|S|')); a[i]='Q1|S|1|0|0|0|257|257|3|3|8|4|0|256|1'
        self.assertEqual(classify(a).state,'INCOMPLETE')
    def test_extreme_count_is_bounded(self):
        a=fixture(); i=next(i for i,x in enumerate(a) if x.startswith('Q1|S|')); a[i]='Q1|S|1|0|0|0|2147483647|2147483647|3|3|8|2147483647|1|256|1'
        self.assertEqual(classify(a).state,'INCOMPLETE')
    def test_ref_not_freed(self):
        a=fixture(); i=a.index('Q1|R|6|0|1'); a[i]='Q1|R|6|0|0'
        self.assertEqual(classify(a).state,'INCOMPLETE')
    def test_wrong_event_group_kind(self):
        a=fixture(); a[a.index('Q1|E|0|3|0|-1|-1|1.00')]='Q1|E|0|2|0|-1|-1|1.00'
        self.assertEqual(classify(a).state,'INVALID')
    def test_seen_count_disagrees_with_events(self):
        a=fixture(); old='Q1|G|0|3|NA|NA|NA|NA|NA|0|0|0|0|0'
        a[a.index(old)]='Q1|G|0|3|NA|NA|NA|NA|NA|1|0|0|0|0'
        self.assertEqual(classify(a).state,'INCOMPLETE')
    def test_cancel_record(self):
        self.assertEqual(classify(fixture()+['Q1|CANCEL|1']).state,'INCOMPLETE')

if __name__=='__main__':unittest.main(verbosity=2)
