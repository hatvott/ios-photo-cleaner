"""Sinh biến thể ảnh trùng và ảnh mờ có nhãn, ghi manifest CSV.

Dùng:
  python -I sinh_bien_the.py --goc <thư mục ảnh gốc> --ra <thư mục đầu ra>
         [--goc-mo <thư mục ảnh nét để làm mờ>] [--so-bien-the N] [--seed S]

Mỗi ảnh gốc được 1 nhóm D0001.. và N biến thể chọn ngẫu nhiên có seed từ 13 phép
(N=0: dùng đủ 13). Phép "bo_exif" là tái mã hóa q95 không metadata (mọi biến thể đều
không mang EXIF). Phép "chat" chỉ thu nhỏ khi cạnh dài > 1600 (app chat không phóng to).
Ảnh mờ: Gaussian sigma theo tỉ lệ cạnh ngắn (nhỏ=nét, vừa=biên, lớn=rõ) để không phụ thuộc độ phân giải.
Ảnh gốc không bị sửa hay sao chép; manifest ghi đường dẫn tương đối so với vị trí file manifest.
"""
import argparse
import csv
import os
import sys
import random

from PIL import Image, ImageEnhance, ImageFilter, ImageOps

EXT = {".jpg", ".jpeg", ".png", ".bmp", ".webp"}
OPS = ["jpeg95", "jpeg75", "jpeg50", "resize50", "resize25", "crop5", "crop10",
       "rot90", "rot180", "sang_tang15", "sang_giam15", "chat", "bo_exif"]
MUC_MO = (("net", 0.001), ("bien", 0.0026), ("ro", 0.006))  # sigma = tỉ lệ x cạnh ngắn
COT = ["path", "nhom", "loai", "nguon_bien_doi", "muc_mo"]
LANCZOS = Image.Resampling.LANCZOS


def liet_ke(thu_muc):
    return sorted(os.path.join(thu_muc, f) for f in os.listdir(thu_muc)
                  if os.path.splitext(f)[1].lower() in EXT)


def mo_rgb(path):
    with Image.open(path) as im:
        return ImageOps.exif_transpose(im).convert("RGB")


def rel(p, base):
    try:
        return os.path.relpath(p, base).replace("\\", "/")
    except ValueError:  # khác ổ đĩa
        return os.path.abspath(p).replace("\\", "/")


def bien_doi(op, img):
    """Trả (ảnh, chất lượng JPEG)."""
    w, h = img.size
    if op.startswith("jpeg"):
        return img, int(op[4:])
    if op.startswith("resize"):
        k = int(op[6:]) / 100
        return img.resize((max(1, round(w * k)), max(1, round(h * k))), LANCZOS), 95
    if op.startswith("crop"):
        p = int(op[4:]) / 100
        dx, dy = round(w * p), round(h * p)
        return img.crop((dx, dy, w - dx, h - dy)), 95
    if op == "rot90":
        return img.transpose(Image.Transpose.ROTATE_90), 95
    if op == "rot180":
        return img.transpose(Image.Transpose.ROTATE_180), 95
    if op in ("sang_tang15", "sang_giam15"):
        return ImageEnhance.Brightness(img).enhance(1.15 if op == "sang_tang15" else 0.85), 95
    if op == "chat":
        if max(w, h) > 1600:
            k = 1600 / max(w, h)
            img = img.resize((round(w * k), round(h * k)), LANCZOS)
        return img, 70
    if op == "bo_exif":
        return img, 95
    raise ValueError(op)


def sinh_dup(goc_dir, ra_dir, base, seed, so_bien_the=0):
    """Trả danh sách dòng manifest (orig + variant)."""
    rng = random.Random(seed)
    os.makedirs(ra_dir, exist_ok=True)
    rows = []
    for k, p in enumerate(liet_ke(goc_dir), 1):
        nhom = f"D{k:04d}"
        rows.append(dict(path=rel(p, base), nhom=nhom, loai="orig", nguon_bien_doi="", muc_mo=""))
        img = mo_rgb(p)
        ops = OPS if so_bien_the <= 0 else rng.sample(OPS, min(so_bien_the, len(OPS)))
        stem = os.path.splitext(os.path.basename(p))[0]
        for op in ops:
            out, q = bien_doi(op, img)
            dst = os.path.join(ra_dir, f"{stem}__{op}.jpg")
            out.save(dst, "JPEG", quality=q)
            rows.append(dict(path=rel(dst, base), nhom=nhom, loai="variant",
                             nguon_bien_doi=op, muc_mo=""))
    return rows


def sinh_mo(goc_mo_dir, ra_dir, base):
    os.makedirs(ra_dir, exist_ok=True)
    rows = []
    for p in liet_ke(goc_mo_dir):
        img = mo_rgb(p)
        short = min(img.size)
        stem = os.path.splitext(os.path.basename(p))[0]
        for muc, frac in MUC_MO:
            sigma = frac * short
            dst = os.path.join(ra_dir, f"{stem}__mo_{muc}.jpg")
            img.filter(ImageFilter.GaussianBlur(sigma)).save(dst, "JPEG", quality=95)
            rows.append(dict(path=rel(dst, base), nhom="", loai="blur_level",
                             nguon_bien_doi=f"gauss:sigma={sigma:.2f}", muc_mo=muc))
    return rows


def ghi_manifest(rows, path):
    with open(path, "w", encoding="utf-8-sig", newline="") as f:
        w = csv.DictWriter(f, fieldnames=COT)
        w.writeheader()
        w.writerows(rows)


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawTextHelpFormatter)
    ap.add_argument("--goc", required=True, help="thư mục ảnh gốc (ảnh trùng)")
    ap.add_argument("--ra", required=True, help="thư mục đầu ra")
    ap.add_argument("--goc-mo", help="thư mục ảnh nét để sinh 3 mức mờ")
    ap.add_argument("--so-bien-the", type=int, default=0, help="biến thể mỗi ảnh gốc, 0 = đủ 13")
    ap.add_argument("--seed", type=int, default=20261206)
    ap.add_argument("--manifest", help="mặc định <ra>/manifest_sinh.csv")
    a = ap.parse_args()
    man = a.manifest or os.path.join(a.ra, "manifest_sinh.csv")
    os.makedirs(a.ra, exist_ok=True)
    base = os.path.dirname(os.path.abspath(man))
    rows = sinh_dup(a.goc, os.path.join(a.ra, "bien_the"), base, a.seed, a.so_bien_the)
    if a.goc_mo:
        rows += sinh_mo(a.goc_mo, os.path.join(a.ra, "mo"), base)
    ghi_manifest(rows, man)
    print(f"Đã ghi {len(rows)} dòng vào {man}")


if __name__ == "__main__":
    main()
