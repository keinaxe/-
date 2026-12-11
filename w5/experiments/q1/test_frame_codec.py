import random
import unittest
from frame_codec import encode, decode, FrameError

class FrameTests(unittest.TestCase):
    def test_roundtrip_with_pipe_na_and_negative(self):
        data='Q1|G|7|4|0.00|12.34|NA|-1|0|1'
        self.assertEqual(decode(encode(12,data)),(12,data))
    def test_reverse(self):
        a=encode(3,'Q1|EVENT|'+'8'*100)
        self.assertEqual(decode(list(reversed(a)))[1],'Q1|EVENT|'+'8'*100)
    def test_missing(self):
        a=encode(5,'X'*40)
        with self.assertRaises(FrameError): decode(a[:-1])
    def test_duplicate(self):
        a=encode(5,'X'*40)
        with self.assertRaises(FrameError): decode(a+[a[0]])
    def test_corruption(self):
        a=encode(5,'X'*40);a[0]=a[0][:-2]+'59'
        with self.assertRaises(FrameError): decode(a)
    def test_mixed(self):
        a=encode(5,'X'*40);b=encode(6,'X'*40);a[1]=b[1]
        with self.assertRaises(FrameError): decode(a)
    def test_limits(self):
        self.assertEqual(decode(encode(999,'x'*512)),(999,'x'*512))
        for x in ('', 'x'*513, 'я', 'x\n'):
            with self.assertRaises(FrameError): encode(0,x)
    def test_invalid_index(self):
        a=encode(1,'x'*20);a[0]=a[0].replace(' 00 02 ',' 02 02 ')
        with self.assertRaises(FrameError): decode(a)
    def test_synthetic_random(self):
        rnd=random.Random(10)
        for n in range(1,513):
            text=''.join(chr(rnd.randrange(32,127)) for _ in range(n))
            frames=encode(n%1000,text);rnd.shuffle(frames)
            self.assertEqual(decode(frames),(n%1000,text))

if __name__=='__main__': unittest.main()
