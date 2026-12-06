import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import do_bien_the as bt  # noqa: E402
import thuat_toan_tham_chieu as tt  # noqa: E402
from tests.test_thuat_toan import anh  # noqa: E402


class TestBienThe(unittest.TestCase):
    def test_xoay_khop_hash_huong_tuong_ung(self):
        im = anh(7, (256, 256))
        b, rot, _ = bt.bien_the(im, 0.10)
        b90, _, _ = bt.bien_the(im.rotate(-90, expand=True), 0.10)  # PIL rotate âm = thuận chiều kim đồng hồ
        self.assertLessEqual(tt.hamming(rot[0], b90), 6)
        self.assertGreater(tt.hamming(b, b90), 15)

    def test_cat_vien_khop_hash_vung_giua(self):
        im = anh(11, (400, 300))
        _, _, crop = bt.bien_the(im, 0.10)
        cat, _, _ = bt.bien_the(im.crop((40, 30, 360, 270)), 0.10)
        self.assertLessEqual(tt.hamming(crop, cat), 6)

    def test_anh_nho_khong_co_hash_vien(self):
        self.assertIsNone(bt.bien_the(anh(1, (36, 36)), 0.10)[2])


if __name__ == "__main__":
    unittest.main()
