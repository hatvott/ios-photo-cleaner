"""Chấm khoảng cách feature print (Vision, đo trên Simulator CI) theo manifest bộ ảnh tổng hợp, gợi ý ngưỡng.

Đầu vào: smoke_pairs.csv(.gz) do bản DEBUG của app ghi (SmokePairDump.swift: a,b,distance theo tên file gốc,
dòng đầu "# revision=.. dims=.."), và manifest.csv của bộ tổng hợp (tao_bo_tong_hop.py).
Nhãn cặp:
  trung   = cùng nhóm Dxxxx (ảnh gốc + biến thể: nén, đổi cỡ, sáng, cắt, xoay...)
  giong   = cùng cụm Sxxxx (chụp liên tiếp, vật dịch nhẹ)
  bo_qua  = ảnh mờ cùng một ảnh gốc mo_xxx (không thuộc trùng/giống trong manifest)
  am      = mọi cặp khác (am_cung = cùng nền khác vật, cặp âm khó)
Số đo trên Simulator + bộ tổng hợp: KHÔNG đại diện iPhone/ảnh thật.

Dùng: python -I cham_cap_featureprint.py <smoke_pairs.csv.gz> <manifest.csv> [--ra ket_qua.md] [--chi-manifest] [--nguon "iPhone ..."]
  --chi-manifest: bỏ cặp có ảnh ngoài manifest (đo trên iPhone có sẵn ảnh riêng: ảnh riêng không được tính là cặp âm).
"""
import argparse
import csv
import gzip
import os
import re
import sys


def doc_manifest(path):
    m = {}
    with open(path, encoding="utf-8-sig") as f:
        for r in csv.DictReader(f):
            m[os.path.basename(r["path"])] = r
    return m


def goc_mo(name):
    g = re.match(r"(mo_\d+)", name)
    return g.group(1) if g else None


def nhan(a, b, man):
    ra, rb = man.get(a), man.get(b)
    na = ra["nhom"] if ra else ""
    nb = rb["nhom"] if rb else ""
    if na and na == nb:
        if na.startswith("D"):
            op = (rb["nguon_bien_doi"] or ra["nguon_bien_doi"]) if (ra["loai"] == "orig" or rb["loai"] == "orig") \
                else "bien_the_voi_bien_the"
            return "trung", op or "?"
        if na.startswith("S"):
            return "giong", ""
    if goc_mo(a) and goc_mo(a) == goc_mo(b):
        return "bo_qua", ""
    am_cung = bool(re.match(r"am_h(\d+)_", a) and re.match(r"am_h(\d+)_", b)
                   and re.match(r"am_h(\d+)_", a).group(1) == re.match(r"am_h(\d+)_", b).group(1))
    return "am", "am_cung" if am_cung else ""


def phan_vi(v, p):
    return v[min(len(v) - 1, int((len(v) - 1) * p))] if v else float("nan")


def chon_nguong(pos, neg, p_muc_tieu):
    """Ngưỡng lớn nhất (gán dương khi d <= t) còn đạt precision mục tiêu. Trả (t, P, R) hoặc None."""
    diem = sorted([(d, 1) for d in pos] + [(d, 0) for d in neg])
    tp = fp = 0
    tot = None
    for i, (d, y) in enumerate(diem):
        tp += y
        fp += 1 - y
        if i + 1 < len(diem) and diem[i + 1][0] == d:
            continue
        p = tp / (tp + fp)
        if p >= p_muc_tieu:
            tot = (d, p, tp / max(1, len(pos)))
    return tot


def pr_tai(pos, neg, t):
    tp = sum(d <= t for d in pos)
    fp = sum(d <= t for d in neg)
    return (tp / (tp + fp) if tp + fp else float("nan")), tp / max(1, len(pos))


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    ap = argparse.ArgumentParser()
    ap.add_argument("pairs")
    ap.add_argument("manifest")
    ap.add_argument("--ra")
    ap.add_argument("--chi-manifest", action="store_true")
    ap.add_argument("--nguon", default="Simulator CI")
    a = ap.parse_args()
    man = doc_manifest(a.manifest)
    mo = gzip.open if a.pairs.endswith(".gz") else open
    lop = {"trung": [], "giong": [], "am": [], "am_cung": []}
    theo_op = {}
    dau = ""
    khong_nhan = set()
    with mo(a.pairs, "rt", encoding="utf-8") as f:
        for line in f:
            if line.startswith("#"):
                dau = line.strip()
                continue
            if line.startswith("a,b,"):
                continue
            x, y, d = line.rstrip("\n").split(",")
            d = float(d)
            ngoai = False
            for n in (x, y):
                if n not in man and not goc_mo(n):
                    khong_nhan.add(n)
                    ngoai = True
            if ngoai and a.chi_manifest:
                continue
            k, phu = nhan(x, y, man)
            if k == "bo_qua":
                continue
            lop[k].append(d)
            if k == "trung":
                theo_op.setdefault(phu, []).append(d)
            if phu == "am_cung":
                lop["am_cung"].append(d)
    for v in list(lop.values()) + list(theo_op.values()):
        v.sort()

    L = [f"# Khoảng cách feature print trên {a.nguon} theo nhãn bộ tổng hợp", "",
         f"Nguồn: {os.path.basename(a.pairs)} ({dau}). Đo trên {a.nguon} + ảnh tổng hợp, chưa phải ảnh thật.",
         f"Tên file không có trong manifest: {len(khong_nhan)} (vd {sorted(khong_nhan)[:3]})"
         + ("; đã bỏ mọi cặp có ảnh này." if a.chi_manifest else "; tính là cặp âm."), "",
         "| Lớp | Số cặp | min | p10 | p50 | p90 | max |", "|---|---|---|---|---|---|---|"]
    for k in ("trung", "giong", "am_cung", "am"):
        v = lop[k]
        L.append(f"| {k} | {len(v)} | " + " | ".join(f"{phan_vi(v, p):.4f}" for p in (0, .1, .5, .9, 1)) + " |")
    L += ["", "Trùng theo phép biến đổi:", "", "| Phép | Số cặp | p50 | p90 | max |", "|---|---|---|---|---|"]
    for op, v in sorted(theo_op.items()):
        L.append(f"| {op} | {len(v)} | {phan_vi(v, .5):.4f} | {phan_vi(v, .9):.4f} | {v[-1]:.4f} |")

    # Trùng: âm = cặp âm + cặp giống (giống không được gán là trùng). Bỏ xoay khỏi dương (xoay xác nhận riêng).
    pos_dup = [d for op, v in theo_op.items() if not op.startswith("xoay") and not op.startswith("rot") for d in v]
    neg_dup = lop["am"] + lop["giong"]
    L += ["", "Ngưỡng gợi ý (gán khi khoảng cách ≤ ngưỡng):", ""]
    for ten, pos, neg, muc in (("trung (không tính xoay)", pos_dup, neg_dup, 0.98),
                               ("giong", lop["giong"], lop["am"], 0.90)):
        r = chon_nguong(sorted(pos), sorted(neg), muc)
        if r:
            L.append(f"- {ten}: ngưỡng {r[0]:.4f} đạt P {r[1]:.3f} / R {r[2]:.3f} (mục tiêu P ≥ {muc})")
        else:
            L.append(f"- {ten}: không ngưỡng nào đạt P ≥ {muc}")
    for t in (0.02, 0.05, 0.1, 0.2, 0.4, 0.8):
        p1, r1 = pr_tai(pos_dup, neg_dup, t)
        p2, r2 = pr_tai(lop["giong"], lop["am"], t)
        L.append(f"- tại {t}: trùng P {p1:.3f} R {r1:.3f}; giống P {p2:.3f} R {r2:.3f}")
    txt = "\n".join(L) + "\n"
    print(txt)
    if a.ra:
        with open(a.ra, "w", encoding="utf-8") as f:
            f.write(txt)


if __name__ == "__main__":
    main()
