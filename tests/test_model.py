import random
import unittest
from fractions import Fraction
from model.posit import (decode,direct_value,encode,multiply,add,dot,
                         product_units,positive_table,pow2,Quire,Q_MAX,NAR)


class DecoderTests(unittest.TestCase):
    def test_directed(self):
        cases={0:0,0x4000:1,0x4800:2,0x3800:Fraction(1,2),0xc000:-1,
               1:pow2(-56),0x7fff:pow2(56),0x7ffe:pow2(52),0x7ffd:pow2(50),
               2:pow2(-52),3:pow2(-50)}
        for u,v in cases.items(): self.assertEqual(decode(u).value,v,hex(u))
        self.assertIsNone(decode(NAR).value)

    def test_all_encodings_against_direct_signed_formula(self):
        zeros=nars=0
        for u in range(65536):
            d=decode(u)
            self.assertEqual(d.value,direct_value(u),hex(u))
            zeros+=d.is_zero;nars+=d.is_nar
            if not(d.is_zero or d.is_nar):
                self.assertTrue(2048<=d.significand<=4095)
                self.assertTrue(0<=d.fraction_width<=11)
                self.assertTrue(-56<=d.scale<=56)
                self.assertEqual(d.value,-decode((-u)&0xffff).value)
        self.assertEqual((zeros,nars),(1,1))

    def test_monotone(self):
        values=[direct_value(u) for u in list(range(0x8001,65536))+list(range(0x8000))]
        self.assertTrue(all(a<b for a,b in zip(values,values[1:])))

    def test_bad_input(self):
        for u in [-1,65536,1.5]:
            with self.assertRaises(ValueError): decode(u)


class EncoderTests(unittest.TestCase):
    def test_exhaustive_roundtrip_both_modes(self):
        for u in range(65536):
            for mode in ('rne','posit2022'):
                self.assertEqual(encode(direct_value(u),mode),u,(hex(u),mode))

    def test_every_positive_rounding_boundary_both_modes(self):
        table=positive_table()
        for lo in range(0x7fff):
            hi=lo+1
            for mode in ('rne','posit2022'):
                if lo==0 and mode=='posit2022':continue
                t=(table[lo]+table[hi])/2 if mode=='rne' else direct_value((lo<<1)|1,17)
                eps=min(t-table[lo],table[hi]-t)/4
                even=lo if lo%2==0 else hi
                for x,expected in [(t-eps,lo),(t,even),(t+eps,hi)]:
                    self.assertEqual(encode(x,mode),expected,(lo,mode,x))
                    self.assertEqual(encode(-x,mode),(-expected)&0xffff)

    def test_extremes_and_mode_difference(self):
        self.assertEqual(encode(pow2(-58),'rne'),0)
        self.assertEqual(encode(pow2(-58),'posit2022'),1)
        self.assertEqual(encode(pow2(100)),0x7fff)
        self.assertEqual(encode(5*pow2(52),'rne'),0x7ffe)
        self.assertEqual(encode(5*pow2(52),'posit2022'),0x7fff)
        with self.assertRaises(TypeError):encode(0.1)


class ArithmeticTests(unittest.TestCase):
    def test_identities_for_all_encodings(self):
        for u in range(65536):
            self.assertEqual(multiply(u,0x4000),u)
            self.assertEqual(multiply(u,0),NAR if u==NAR else 0)
            self.assertEqual(add(u,(-u)&0xffff),NAR if u==NAR else 0)

    def test_product_grid_and_segment_proof(self):
        rng=random.Random(0x5017)
        for _ in range(20000):
            a,b=(rng.randrange(65536) for _ in range(2))
            da,db=decode(a),decode(b)
            if da.is_nar or db.is_nar:continue
            p=da.significand*db.significand
            al,ah=da.significand&63,da.significand>>6
            bl,bh=db.significand&63,db.significand>>6
            self.assertEqual(p,al*bl+((al*bh+ah*bl)<<6)+(ah*bh<<12))
            shift=da.scale+db.scale+90
            reconstructed=p<<shift if shift>=0 else p>>-shift
            self.assertEqual(abs(product_units(a,b)),reconstructed)
            if shift<0:self.assertEqual(p&((1<<-shift)-1),0)

    def test_quire_control_nar_and_overflow(self):
        q=Quire();q.step(0x4000,0x4000)
        self.assertEqual(q.units,1<<112)
        q.step(NAR,0,valid=False);self.assertFalse(q.nar)
        q.step(0x4000,0x4000,subtract=True);self.assertEqual(q.units,0)
        q.step(NAR,0);self.assertTrue(q.nar)
        q.step(0x4000,0x4000);self.assertEqual(q.to_posit(),NAR)
        q.step(NAR,0,clear=True);self.assertEqual(q.raw,0)
        for start,sub in [(Q_MAX,False),(-Q_MAX,True)]:
            q=Quire(start);q.step(1,1,subtract=sub)
            self.assertTrue(q.overflow);self.assertEqual(q.raw,1<<255)

    def test_fused_cancellation_preserves_small_term(self):
        pairs=[(0x7fff,0x7fff),(0x4000,0x4000),(0x8001,0x7fff)]
        self.assertEqual(dot(pairs),0x4000)
        self.assertNotEqual(add(add(multiply(*pairs[0]),multiply(*pairs[1])),multiply(*pairs[2])),0x4000)

    def test_random_dot_exact_fraction(self):
        rng=random.Random(2022)
        for _ in range(300):
            pairs=[(rng.randrange(65536),rng.randrange(65536)) for _ in range(32)]
            total=Fraction(0)
            for a,b in pairs:
                x,y=direct_value(a),direct_value(b)
                if x is None or y is None:total=None;break
                total+=x*y
            for mode in ('rne','posit2022'):self.assertEqual(dot(pairs,mode),encode(total,mode))

if __name__=='__main__':unittest.main(verbosity=2)
