import io
import os
import sys
import unittest

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import thuat_toan_tham_chieu as tt  # noqa: E402

HASHES = (tt.phash_android, tt.phash_swift, tt.dhash)
BLURS = (tt.blur_android128, tt.blur_full512, tt.blur_tile3x3_512)


def anh(seed, size=(320, 240)):
    r = np.random.default_rng(seed)
    im = Image.fromarray(r.integers(0, 256, (6, 8, 3)).astype(np.uint8)).resize(size, Image.Resampling.BICUBIC)
    d = ImageDraw.Draw(im)
    for _ in range(12):
        x, y = r.uniform(0, size[0] * 0.8), r.uniform(0, size[1] * 0.8)
        d.rectangle((x, y, x + r.uniform(20, 90), y + r.uniform(20, 90)),
                    fill=tuple(int(v) for v in r.integers(0, 256, 3)))
    return im


def jpeg(im, q):
    b = io.BytesIO()
    im.save(b, "JPEG", quality=q)
    return Image.open(io.BytesIO(b.getvalue())).convert("RGB")


class TestHash(unittest.TestCase):
    def test_cung_anh_khoang_cach_0(self):
        im = anh(1)
        for h in HASHES:
            self.assertEqual(tt.hamming(h(im), h(im.copy())), 0, h.__name__)

    def test_nen_jpeg_khoang_cach_nho_hon_anh_khac(self):
        a, b = anh(1), anh(2)
        for h in HASHES:
            gan = tt.hamming(h(a), h(jpeg(a, 75)))
            xa = tt.hamming(h(a), h(b))
            self.assertLessEqual(gan, 8, h.__name__)
            self.assertGreater(xa, gan, h.__name__)

    def test_so_bit(self):
        im = anh(3)
        self.assertLess(tt.phash_swift(im), 1 << 63)  # 63 bit
        self.assertLess(tt.phash_android(im), 1 << 64)
        self.assertEqual(tt.hamming(0b1011, 0b0001), 2)

    def test_dct_anh_phang_chi_co_dc(self):
        d = tt.dct_khoi(np.full((32, 32), 100.0))
        self.assertGreater(abs(d[0, 0]), 100)
        self.assertLess(np.abs(d.ravel()[1:]).max(), 1e-9)


class TestLaplacian(unittest.TestCase):
    def test_anh_phang_bang_0(self):
        im = Image.new("RGB", (200, 150), (90, 90, 90))
        for f in BLURS:
            self.assertEqual(f(im), 0.0, f.__name__)

    def test_mo_thap_hon_net(self):
        net = anh(4, (640, 480))
        d = ImageDraw.Draw(net)
        for i in range(0, 640, 16):  # thêm cạnh sắc
            d.line((i, 0, i, 480), fill=(255 * (i // 16 % 2),) * 3, width=1)
        mo = net.filter(ImageFilter.GaussianBlur(4))
        for f in BLURS:
            self.assertLess(f(mo), f(net), f.__name__)

    def test_o_nhat_khong_thap_hon_toan_anh_phuong_sai_tb(self):
        # ảnh chỉ nét ở 1 góc: ô nét nhất phải lớn hơn variance toàn ảnh
        im = Image.new("RGB", (600, 600), (128, 128, 128))
        d = ImageDraw.Draw(im)
        for i in range(0, 150, 4):
            d.line((i, 0, i, 150), fill=(255 * (i // 4 % 2),) * 3)
        self.assertGreater(tt.blur_tile3x3_512(im), tt.blur_full512(im))


if __name__ == "__main__":
    unittest.main()
