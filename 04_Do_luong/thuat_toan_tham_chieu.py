"""Thuật toán tham chiếu (Python) để đo độ chính xác trước khi viết Swift.

- pHash Android: ảnh -> 128x128 (bóp vuông) -> 32x32 -> DCT -> khối 8x8 CÓ hệ số DC,
  ngưỡng = trung vị 64 giá trị (PhotoAnalyzer.kt, computePHashFromBitmap).
- pHash Swift dự kiến: ảnh -> 32x32 -> DCT -> 8x8 BỎ DC (63 bit), ngưỡng = trung vị 63 giá trị.
- dHash: 9x8, so điểm kề ngang (64 bit).
- Laplacian variance: nhân [-4 tâm, 4 láng giềng] như Android, phương sai tổng thể.
  Android: 128x128 bóp vuông. Bản mới: cạnh ngắn 512 giữ tỉ lệ, toàn ảnh và 3x3 ô lấy ô nét nhất.

Giới hạn: resize dùng Pillow BILINEAR (có lọc khi thu nhỏ), Android dùng createScaledBitmap
và RGB_565 nên số tuyệt đối lệch nhẹ [Cần kiểm trên Android/Mac]. Độ DCT chuẩn hóa trực chuẩn;
khác Android một hệ số cố định, không đổi kết quả so với trung vị.
"""
import numpy as np
from PIL import Image, ImageOps

ALGORITHM_VERSION = "ref-py-0.1"
HASH_SIZE = 32
DCT_SIZE = 8
BLUR_SIZE = 128
THUMB_SHORT = 512
BILINEAR = Image.Resampling.BILINEAR


def _dct_rows(n, k):
    x = np.arange(n)
    u = np.arange(k)[:, None]
    c = np.cos((2 * x + 1) * u * np.pi / (2 * n))
    c[0] *= np.sqrt(1.0 / n)
    c[1:] *= np.sqrt(2.0 / n)
    return c


_C = _dct_rows(HASH_SIZE, DCT_SIZE)


def dct_khoi(g):
    """DCT 2D chỉ lấy khối DCT_SIZE x DCT_SIZE trên-trái; g vuông HASH_SIZE."""
    return _C @ g @ _C.T


def mo_anh(path):
    """Mở ảnh, xoay theo EXIF (như PhotoKit trả ảnh đã đứng), về RGB."""
    with Image.open(path) as im:
        return ImageOps.exif_transpose(im).convert("RGB")


def _xam(img, size=None):
    if size:
        img = img.resize(size, BILINEAR)
    return np.asarray(img.convert("L"), dtype=np.float64)


def _dong_goi(bits):
    v = 0
    for i, b in enumerate(np.asarray(bits).ravel()):
        if b:
            v |= 1 << i
    return v


def phash_android(img):
    g = _xam(img.resize((BLUR_SIZE, BLUR_SIZE), BILINEAR), (HASH_SIZE, HASH_SIZE))
    d = dct_khoi(g).ravel()
    s = np.sort(d)
    return _dong_goi(d > (s[31] + s[32]) / 2.0)


def phash_swift(img):
    d = dct_khoi(_xam(img, (HASH_SIZE, HASH_SIZE))).ravel()[1:]  # bỏ DC
    return _dong_goi(d > np.median(d))


def dhash(img):
    g = _xam(img, (9, 8))
    return _dong_goi(g[:, 1:] > g[:, :-1])


def hamming(a, b):
    return (a ^ b).bit_count()


def laplacian_map(g):
    return (-4.0 * g[1:-1, 1:-1] + g[:-2, 1:-1] + g[2:, 1:-1]
            + g[1:-1, :-2] + g[1:-1, 2:])


def thumb_canh_ngan(img, short=THUMB_SHORT):
    w, h = img.size
    s = short / min(w, h)
    return img.resize((max(1, round(w * s)), max(1, round(h * s))), BILINEAR)


def blur_android128(img):
    return float(laplacian_map(_xam(img, (BLUR_SIZE, BLUR_SIZE))).var())


def blur_full512(img):
    return float(laplacian_map(_xam(thumb_canh_ngan(img))).var())


def blur_tile3x3_512(img, n=3):
    lap = laplacian_map(_xam(thumb_canh_ngan(img)))
    h, w = lap.shape
    ys = np.linspace(0, h, n + 1).astype(int)
    xs = np.linspace(0, w, n + 1).astype(int)
    return float(max(lap[ys[i]:ys[i + 1], xs[j]:xs[j + 1]].var()
                     for i in range(n) for j in range(n)))


def dac_trung(img):
    return {
        "ph_android": phash_android(img),
        "ph_swift": phash_swift(img),
        "dhash": dhash(img),
        "blur_a128": blur_android128(img),
        "blur_full": blur_full512(img),
        "blur_tile": blur_tile3x3_512(img),
    }
