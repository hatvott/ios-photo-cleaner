import os
import sys
import unittest

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import do_pr  # noqa: E402


class TestDoPr(unittest.TestCase):
    def test_gom_khong_bac_cau(self):
        # A-B = 5, B-C = 5, A-C = 10; ngưỡng 5, đại diện A: B vào cụm A, C ở ngoài
        D = np.array([[0, 5, 10], [5, 0, 5], [10, 5, 0]])
        self.assertEqual(do_pr.gom_cum(D, [0, 1, 2], 5).tolist(), [0, 0, 1])
        # đại diện B: A và C đều vào cụm B
        self.assertEqual(do_pr.gom_cum(D, [1, 0, 2], 5).tolist(), [0, 0, 0])

    def test_cum_tp_fp_fn(self):
        pred = np.array([0, 0, 1, 1])
        truth = np.array([0, 0, 0, 1])
        self.assertEqual(do_pr.tp_fp_fn_cum(pred, truth), (1, 1, 2))

    def test_chon_nguong(self):
        bang = [(0, 0, 0), (1, 10, 0), (2, 20, 0), (3, 30, 1), (4, 40, 30), (5, 50, 0)]
        self.assertEqual(do_pr.chon_nguong(bang, 0.95), 3)
        self.assertEqual(do_pr.chon_nguong(bang, 0.99), 2)  # dừng ở lần đầu tụt dưới mục tiêu
        self.assertIsNone(do_pr.chon_nguong([(0, 1, 5)], 0.9))

    def test_prf(self):
        self.assertEqual(do_pr.prf(8, 2, 8)[:2], (0.8, 0.5))
        self.assertIsNone(do_pr.prf(0, 0, 5)[0])


if __name__ == "__main__":
    unittest.main()
