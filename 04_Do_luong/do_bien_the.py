"""Đo bước lọc ứng viên trùng khi thêm hash 4 hướng xoay + hash vùng giữa (cắt viền), mô phỏng
PhotoCleanerCore (PerceptualHash.computeVariants + HashMatrix.isCandidate trong GroupModels.swift).

Dùng: python -I do_bien_the.py --manifest _bo_tong_hop/manifest.csv --ra ket_qua/<thư mục>
        [--nguong 15] [--nguong-bien-the 6,8,10,12,15] [--vien 0.10]

So hai cách: chỉ hash gốc (khoảng cách trực tiếp <= nguong) và hash gốc + biến thể
(thêm: base_i với 3 hướng xoay của j, crop_i với base_j, base_i với crop_j, ngưỡng nguong-bien-the).
Đây là bước LỌC ỨNG VIÊN: app còn xác nhận bằng Vision feature print, nên cặp âm lọt qua đây
chưa phải là gộp nhầm; số ở đây cho biết tải thêm lên bước xác nhận và độ phủ (recall) tối đa.
Giới hạn: Pillow BILINEAR thay cho resizeBox của Swift; số tuyệt đối lệch nhẹ [cần kiểm trên Mac].
"""
import argparse
import json
import os
import sys
from collections import Counter

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import do_pr  # noqa: E402
import thuat_toan_tham_chieu as tt  # noqa: E402

SIDE = tt.HASH_SIZE


def _hash_ma_tran(m):
    d = tt.dct_khoi(m).ravel()
    ac = d[1:]
    med = np.sort(ac)[len(ac) // 2]  # như Swift: acSorted[count/2]
    bits = np.zeros(64, dtype=bool)
    bits[1:] = ac > med
    return tt._dong_goi(bits)


def bien_the(img, vien):
    g = tt._xam(img, (SIDE, SIDE))
    hs, m = [], g
    for _ in range(4):
        hs.append(_hash_ma_tran(m))
        m = np.rot90(m, -1)  # thuận chiều kim đồng hồ
    w, h = img.size
    ix, iy = int(w * vien), int(h * vien)
    crop = None
    if w - 2 * ix >= SIDE and h - 2 * iy >= SIDE:
        crop = _hash_ma_tran(tt._xam(img.crop((ix, iy, w - ix, h - iy)), (SIDE, SIDE)))
    return hs[0], hs[1:], crop


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--manifest", nargs="+", required=True)
    ap.add_argument("--ra", required=True)
    ap.add_argument("--nguong", type=int, default=15)
    ap.add_argument("--nguong-bien-the", default="6,8,10,12,15")
    ap.add_argument("--vien", type=float, default=0.10)
    a = ap.parse_args()
    rows = do_pr.doc_manifest(a.manifest)
    idx = [i for i, r in enumerate(rows) if r["loai"] in do_pr.LOAI_POOL_DUP]
    n = len(idx)
    B, R, C, hasC = np.zeros(n, np.uint64), np.zeros((n, 3), np.uint64), np.zeros(n, np.uint64), np.zeros(n, bool)
    for k, i in enumerate(idx):
        with Image.open(rows[i]["path"]) as im:
            b, r, c = bien_the(im.convert("RGB"), a.vien)
        B[k], R[k] = b, r
        if c is not None:
            C[k], hasC[k] = c, True
    gid, truth = {}, np.empty(n, int)
    for k, i in enumerate(idx):
        r = rows[i]
        key = r["nhom"] if r["loai"] in ("orig", "variant") else f"_don{k}"
        truth[k] = gid.setdefault(key, len(gid))
    ham = lambda x, y: np.bitwise_count(x ^ y).astype(np.int16)  # noqa: E731
    D = ham(B[:, None], B[None, :])
    Drot = np.min(np.stack([ham(B[:, None], R[None, :, q]) for q in range(3)]), axis=0)
    big = np.int16(99)
    Dc1 = np.where(hasC[:, None], ham(C[:, None], B[None, :]), big)
    Dc2 = np.where(hasC[None, :], ham(B[:, None], C[None, :]), big)
    Dv = np.minimum(np.minimum(Drot, Drot.T), np.minimum(np.minimum(Dc1, Dc2), np.minimum(Dc1.T, Dc2.T)))
    iu = np.triu_indices(n, 1)
    y = truth[iu[0]] == truth[iu[1]]
    goc = {rows[i]["nhom"]: k for k, i in enumerate(idx) if rows[i]["loai"] == "orig"}
    loai = np.array([rows[i]["loai"] for i in idx])

    def tom_tat(mask_ung_vien):
        m = mask_ung_vien[iu]
        tp, fp = int((m & y).sum()), int((m & ~y).sum())
        theo = {}
        for kk, i in enumerate(idx):
            r = rows[i]
            if r["loai"] == "variant":
                theo.setdefault(r["nguon_bien_doi"], []).append(bool(mask_ung_vien[goc[r["nhom"]], kk]))
        fpl = Counter("+".join(sorted(p)) for p in zip(loai[iu[0]][m & ~y], loai[iu[1]][m & ~y]))
        return dict(tp=tp, fp=fp, recall=tp / max(int(y.sum()), 1), precision=tp / max(tp + fp, 1),
                    theo_bien_doi={k: round(float(np.mean(v)), 3) for k, v in sorted(theo.items())},
                    fp_theo_loai=dict(fpl))

    ket = {"n_anh": n, "cap_duong": int(y.sum()), "cap_am": int((~y).sum()), "nguong": a.nguong, "vien": a.vien,
           "chi_hash_goc": tom_tat(D <= a.nguong), "co_bien_the": {}}
    for tv in [int(x) for x in a.nguong_bien_the.split(",")]:
        ket["co_bien_the"][str(tv)] = tom_tat((D <= a.nguong) | (Dv <= tv))
    os.makedirs(a.ra, exist_ok=True)
    with open(os.path.join(a.ra, "ket_qua_bien_the.json"), "w", encoding="utf-8") as f:
        json.dump(ket, f, ensure_ascii=False, indent=2)
    print(json.dumps(ket, ensure_ascii=False, indent=1))


if __name__ == "__main__":
    main()
