"""Sinh bộ ảnh TỔNG HỢP (~150 ảnh gốc) chỉ để chạy thử harness.

Số đo trên bộ này KHÔNG đại diện ảnh thật: ảnh vẽ bằng gradient, hình học, chữ, nhiễu;
không có chuyển động, ánh sáng, khuôn mặt, nén của máy ảnh thật.

Dùng: python -I tao_bo_tong_hop.py [--ra _bo_tong_hop] [--seed S]
Cơ cấu gốc: 45 trùng, 40 nét (để làm mờ), 5 họ x 4 âm cứng, 10 cụm x 3 giống/burst, 15 screenshot.
"""
import argparse
import functools
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import sinh_bien_the as sb  # noqa: E402

TU = "anh nha cay bien nui xe hoa suong sang chieu pho ban moi tro ve lich hen gia ca map vui".split()
N_DUP, N_MO, N_HO, N_MOI_HO, N_CUM, N_MOI_CUM, N_SS = 45, 40, 5, 4, 10, 3, 15


@functools.lru_cache(maxsize=None)
def _font(size):
    try:
        return ImageFont.load_default(size=size)
    except TypeError:
        return ImageFont.load_default()


def mau(rng):
    return tuple(int(v) for v in rng.integers(0, 256, 3))


def spec_nen(rng, w, h):
    return dict(w=w, h=h, c1=np.array(mau(rng), float), c2=np.array(mau(rng), float),
                goc=float(rng.uniform(0, np.pi)),
                blob=rng.integers(0, 256, (6, 8, 3)).astype(np.uint8))


def spec_vat(rng, w, h, n_hinh, n_chu, to=False):
    hinh = []
    for _ in range(n_hinh):
        x0, y0 = rng.uniform(0, w * 0.85), rng.uniform(0, h * 0.85)
        dw = rng.uniform(0.15, 0.4) * w if to else rng.uniform(0.03, 0.3) * w
        dh = rng.uniform(0.15, 0.4) * h if to else rng.uniform(0.03, 0.3) * h
        hinh.append((str(rng.choice(["rect", "ellipse", "line", "poly"])), x0, y0, x0 + dw, y0 + dh,
                     mau(rng), int(rng.integers(2, 9))))
    chu = [(rng.uniform(0, w * 0.7), rng.uniform(0, h * 0.9),
            " ".join(str(t) for t in rng.choice(TU, 3)), int(rng.integers(18, 64)), mau(rng))
           for _ in range(n_chu)]
    return dict(hinh=hinh, chu=chu)


def ve(nen, vat, rng_nhieu, jit=0.0, rng_jit=None, sang=1.0, nhieu=4.0):
    w, h = nen["w"], nen["h"]
    yy, xx = np.mgrid[0:h, 0:w]
    t = xx * np.cos(nen["goc"]) + yy * np.sin(nen["goc"])
    t = ((t - t.min()) / (t.max() - t.min() + 1e-9))[..., None]
    base = nen["c1"] * (1 - t) + nen["c2"] * t
    blob = np.asarray(Image.fromarray(nen["blob"]).resize((w, h), Image.Resampling.BICUBIC), float)
    im = Image.fromarray((0.65 * base + 0.35 * blob).clip(0, 255).astype(np.uint8))
    d = ImageDraw.Draw(im)

    def lech():
        return (rng_jit.uniform(-jit, jit) * w, rng_jit.uniform(-jit, jit) * h) if jit else (0.0, 0.0)

    for kieu, x0, y0, x1, y1, col, wd in vat["hinh"]:
        ox, oy = lech()
        x0, y0, x1, y1 = x0 + ox, y0 + oy, x1 + ox, y1 + oy
        if kieu == "rect":
            d.rectangle((x0, y0, x1, y1), fill=col)
        elif kieu == "ellipse":
            d.ellipse((x0, y0, x1, y1), fill=col)
        elif kieu == "line":
            d.line((x0, y0, x1, y1), fill=col, width=wd)
        else:
            d.polygon([(x0, y1), (x1, y1), ((x0 + x1) / 2, y0)], fill=col)
    for x, y, s, sz, col in vat["chu"]:
        ox, oy = lech()
        d.text((x + ox, y + oy), s, fill=col, font=_font(sz))
    arr = np.asarray(im, float) * sang + rng_nhieu.normal(0, nhieu, (h, w, 3))
    return Image.fromarray(arr.clip(0, 255).astype(np.uint8))


def ve_screenshot(rng):
    w, h = 585, 1266
    toi = rng.random() < 0.4
    bg = (18, 18, 20) if toi else (245, 245, 247)
    fg = (235, 235, 240) if toi else (30, 30, 34)
    xam = (140, 140, 150)
    acc = mau(rng)
    im = Image.new("RGB", (w, h), bg)
    d = ImageDraw.Draw(im)
    d.text((24, 12), "9:41", fill=fg, font=_font(20))
    d.rectangle((w - 70, 14, w - 24, 30), outline=fg, width=2)
    d.rectangle((0, 44, w, 130), fill=acc)
    d.text((24, 70), " ".join(str(t) for t in rng.choice(TU, 2)), fill=(255, 255, 255), font=_font(34))
    for i in range(int(rng.integers(8, 14))):
        y = 150 + i * 82
        d.ellipse((24, y + 8, 76, y + 60), fill=mau(rng))
        d.text((96, y + 6), " ".join(str(t) for t in rng.choice(TU, 3)), fill=fg, font=_font(24))
        d.text((96, y + 38), " ".join(str(t) for t in rng.choice(TU, 4)), fill=xam, font=_font(18))
        d.line((96, y + 76, w, y + 76), fill=xam, width=1)
    d.rectangle((0, h - 90, w, h), fill=bg, outline=xam)
    for i in range(5):
        d.ellipse((50 + i * 108, h - 70, 90 + i * 108, h - 30), fill=acc if i == 0 else xam)
    return im


def luu_jpg(im, path):
    ex = Image.Exif()
    ex[0x010F] = "OSP-TongHop"  # có metadata để phép bo_exif có nghĩa
    im.save(path, "JPEG", quality=92, exif=ex)


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawTextHelpFormatter)
    ap.add_argument("--ra", default=os.path.join(os.path.dirname(os.path.abspath(__file__)), "_bo_tong_hop"))
    ap.add_argument("--seed", type=int, default=20261206)
    a = ap.parse_args()
    base = os.path.abspath(a.ra)
    sub = {k: os.path.join(base, k) for k in ("goc_dup", "goc_mo", "am_cung", "giong", "screenshot")}
    for p in sub.values():
        os.makedirs(p, exist_ok=True)

    def rg(*k):
        return np.random.default_rng([a.seed, *k])

    def kho(r):
        return (1024, 768) if r.random() < 0.7 else (768, 1024)

    for i in range(N_DUP):
        r = rg(1, i)
        w, h = kho(r)
        luu_jpg(ve(spec_nen(r, w, h), spec_vat(r, w, h, int(r.integers(12, 21)), int(r.integers(3, 7))), r),
                os.path.join(sub["goc_dup"], f"dup_{i:03d}.jpg"))
    for i in range(N_MO):
        r = rg(2, i)
        w, h = kho(r)
        luu_jpg(ve(spec_nen(r, w, h), spec_vat(r, w, h, int(r.integers(15, 26)), int(r.integers(5, 9))), r),
                os.path.join(sub["goc_mo"], f"mo_{i:03d}.jpg"))

    rows = []
    for f in range(N_HO):  # âm cứng: cùng nền, khác vật thể
        r0 = rg(3, f, 0)
        w, h = kho(r0)
        nen = spec_nen(r0, w, h)
        for k in range(N_MOI_HO):
            r = rg(3, f, k + 1)
            dst = os.path.join(sub["am_cung"], f"am_h{f}_{k}.jpg")
            luu_jpg(ve(nen, spec_vat(r, w, h, int(r.integers(4, 8)), 1, to=True), r), dst)
            rows.append(dict(path=sb.rel(dst, base), nhom="", loai="negative",
                             nguon_bien_doi="cung_nen_khac_vat", muc_mo=""))
    for c in range(N_CUM):  # giống/burst: cùng cảnh, vật dịch nhẹ, sáng lệch nhẹ
        r0 = rg(4, c, 0)
        w, h = kho(r0)
        nen = spec_nen(r0, w, h)
        vat = spec_vat(r0, w, h, int(r0.integers(8, 14)), int(r0.integers(2, 5)), to=True)
        for k in range(N_MOI_CUM):
            r = rg(4, c, k + 1)
            dst = os.path.join(sub["giong"], f"giong_c{c}_{k}.jpg")
            luu_jpg(ve(nen, vat, r, jit=0.015 * k, rng_jit=r, sang=(1.0, 0.97, 1.03)[k]), dst)
            rows.append(dict(path=sb.rel(dst, base), nhom=f"S{c + 1:04d}", loai="similar",
                             nguon_bien_doi="burst_dich_nhe", muc_mo=""))
    for i in range(N_SS):
        dst = os.path.join(sub["screenshot"], f"ss_{i:02d}.png")
        ve_screenshot(rg(5, i)).save(dst)
        rows.append(dict(path=sb.rel(dst, base), nhom="", loai="screenshot",
                         nguon_bien_doi="ui_tong_hop", muc_mo=""))

    rows = (sb.sinh_dup(sub["goc_dup"], os.path.join(base, "bien_the"), base, a.seed)
            + sb.sinh_mo(sub["goc_mo"], os.path.join(base, "mo"), base) + rows)
    sb.ghi_manifest(rows, os.path.join(base, "manifest.csv"))
    with open(os.path.join(base, ".tong_hop"), "w", encoding="utf-8") as f:
        f.write("Bộ ảnh tổng hợp: số đo không đại diện ảnh thật.\n")
    n_goc = N_DUP + N_MO + N_HO * N_MOI_HO + N_CUM * N_MOI_CUM + N_SS
    print(f"{n_goc} ảnh gốc, {len(rows)} dòng manifest tại {base}")


if __name__ == "__main__":
    main()
