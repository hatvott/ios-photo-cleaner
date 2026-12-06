"""Đo P/R/F1 theo ngưỡng từ manifest, chọn ngưỡng theo precision mục tiêu.

Dùng: python -I do_pr.py --manifest m1.csv [m2.csv ...] --ra <thư mục kết quả>
        [--precision-trung 0.98] [--precision-mo 0.90] [--nguong-toi-da 40] [--seed S]

Phạm vi (Windows, chưa có Vision/feature print):
- Trùng: chỉ đo bước hash (pHash Android, pHash bỏ DC, dHash). Dương = cùng nhóm D (orig+variant);
  âm = mọi cặp còn lại trong bộ gồm cả similar/negative/screenshot. Mức cụm: gom không bắc cầu theo đại diện.
- Mờ: dương = muc_mo "ro", âm = "net"; "bien" báo riêng (tỉ lệ bị gán mờ), không tính P/R.
- Giống/burst, screenshot: cần feature print / PhotoKit, chưa đo ở đây.
Ngưỡng chọn: ngưỡng lỏng nhất (khoảng cách Hamming lớn nhất, điểm Laplacian cao nhất) mà precision >= mục tiêu
liên tục từ ngưỡng chặt nhất, tức recall cao nhất khi vẫn giữ precision. Nhãn "mờ": điểm <= ngưỡng.
"""
import argparse
import csv
import datetime
import json
import os
import sys
from collections import Counter

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import thuat_toan_tham_chieu as tt  # noqa: E402

LOAI_HOP_LE = {"orig", "variant", "blur_level", "screenshot", "negative", "similar"}
LOAI_POOL_DUP = {"orig", "variant", "negative", "similar", "screenshot"}
HASH = {"phash_android": "ph_android", "phash_swift": "ph_swift", "dhash": "dhash"}
BLUR = {"blur_android128": "blur_a128", "blur_full512": "blur_full", "blur_tile3x3_512": "blur_tile"}
MUC_HOP_LE = {"ro", "bien", "net"}


# ---------- hàm thuần (có test) ----------
def chon_nguong(bang, muc_tieu):
    """bang: [(t, tp, fp)] tăng dần theo độ lỏng. Trả t lỏng nhất mà precision >= muc_tieu
    liên tục từ đầu (bỏ qua t chưa có dự đoán nào); None nếu không đạt."""
    best = None
    for t, tp, fp in bang:
        if tp + fp == 0:
            continue
        if tp / (tp + fp) < muc_tieu:
            break
        best = t
    return best


def gom_cum(D, thu_tu, t):
    """Gom theo đại diện, không bắc cầu: thành viên chỉ so với đại diện, D[rep, x] <= t."""
    nhan = -np.ones(len(D), dtype=int)
    k = 0
    for i in thu_tu:
        if nhan[i] >= 0:
            continue
        nhan[i] = k
        nhan[(nhan < 0) & (D[i] <= t)] = k
        k += 1
    return nhan


def _cap(c):
    return c * (c - 1) // 2


def tp_fp_fn_cum(pred, truth):
    tp = sum(_cap(c) for c in Counter(zip(pred.tolist(), truth.tolist())).values())
    pp = sum(_cap(c) for c in Counter(pred.tolist()).values())
    tr = sum(_cap(c) for c in Counter(truth.tolist()).values())
    return tp, pp - tp, tr - tp


def prf(tp, fp, fn):
    p = tp / (tp + fp) if tp + fp else None
    r = tp / (tp + fn) if tp + fn else None
    f = 2 * p * r / (p + r) if p and r else (0.0 if p is not None and r is not None else None)
    return p, r, f


# ---------- đọc dữ liệu ----------
def doc_manifest(paths):
    rows, loi = [], []
    for mp in paths:
        base = os.path.dirname(os.path.abspath(mp))
        with open(mp, encoding="utf-8-sig", newline="") as f:
            dong = (l for l in f if l.strip() and not l.lstrip().startswith("#"))
            for r in csv.DictReader(dong):
                p = os.path.normpath(os.path.join(base, r["path"].strip()))
                r = {k: (r.get(k) or "").strip() for k in ("nhom", "loai", "nguon_bien_doi", "muc_mo")} | {"path": p}
                if r["loai"] not in LOAI_HOP_LE:
                    loi.append(f"loai không hợp lệ '{r['loai']}': {p}")
                elif r["loai"] in ("orig", "variant", "similar") and not r["nhom"]:
                    loi.append(f"thiếu nhom: {p}")
                elif r["loai"] == "blur_level" and r["muc_mo"] not in MUC_HOP_LE:
                    loi.append(f"muc_mo phải là ro/bien/net: {p}")
                elif not os.path.isfile(p):
                    loi.append(f"không thấy file: {p}")
                rows.append(r)
    if loi:
        raise SystemExit("Manifest lỗi (%d), 5 đầu:\n  " % len(loi) + "\n  ".join(loi[:5]))
    return rows


def tinh_dac_trung(rows):
    ft = []
    for i, r in enumerate(rows):
        ft.append(tt.dac_trung(tt.mo_anh(r["path"])))
        if (i + 1) % 100 == 0:
            print(f"  đặc trưng {i + 1}/{len(rows)}", flush=True)
    return ft


# ---------- trùng ----------
def do_trung(rows, ft, a):
    idx = [i for i, r in enumerate(rows) if r["loai"] in LOAI_POOL_DUP]
    n = len(idx)
    loai = np.array([rows[i]["loai"] for i in idx])
    gid, truth = {}, np.empty(n, dtype=int)
    for k, i in enumerate(idx):
        r = rows[i]
        key = r["nhom"] if r["loai"] in ("orig", "variant") else f"_don{k}"
        truth[k] = gid.setdefault(key, len(gid))
    iu = np.triu_indices(n, 1)
    y = truth[iu[0]] == truth[iu[1]]
    n_duong = int(y.sum())
    order = np.random.default_rng(a.seed).permutation(n)
    goc = {rows[i]["nhom"]: k for k, i in enumerate(idx) if rows[i]["loai"] == "orig"}
    T = a.nguong_toi_da
    ket = {}
    for ten, khoa in HASH.items():
        H = np.array([ft[i][khoa] for i in idx], dtype=np.uint64)
        D = np.bitwise_count(H[:, None] ^ H[None, :]).astype(np.int16)
        d = D[iu]
        cp = np.cumsum(np.bincount(d[y], minlength=T + 1)[:T + 1])
        cn = np.cumsum(np.bincount(d[~y], minlength=T + 1)[:T + 1])
        bang = []
        for t in range(T + 1):
            tp, fp = int(cp[t]), int(cn[t])
            ctp, cfp, cfn = tp_fp_fn_cum(gom_cum(D, order, t), truth)
            bang.append(dict(t=t, tp=tp, fp=fp, fn=n_duong - tp, ctp=ctp, cfp=cfp, cfn=cfn))
        chon = chon_nguong([(b["t"], b["tp"], b["fp"]) for b in bang], a.precision_trung)
        k = dict(bang=bang, chon=chon, theo_bien_doi={}, fp_theo_loai={})
        if chon is not None:
            theo = {}
            for kk, i in enumerate(idx):
                r = rows[i]
                if r["loai"] == "variant":
                    theo.setdefault(r["nguon_bien_doi"], []).append(D[goc[r["nhom"]], kk] <= chon)
            k["theo_bien_doi"] = {op: (len(v), float(np.mean(v))) for op, v in sorted(theo.items())}
            m = (~y) & (d <= chon)
            k["fp_theo_loai"] = dict(Counter("+".join(sorted(p)) for p in zip(loai[iu[0]][m], loai[iu[1]][m])))
        ket[ten] = k
    sw = ket["phash_swift"]["bang"]
    cand = next((b["t"] for b in sw if b["tp"] / max(n_duong, 1) >= 0.99), None)
    meta = dict(n_anh=n, cap_duong=n_duong, cap_am=int((~y).sum()), nhom_trung=len(goc))
    return ket, cand, meta


# ---------- mờ ----------
def do_mo(rows, ft, a):
    idx = [i for i, r in enumerate(rows) if r["loai"] == "blur_level"]
    if not idx:
        return {}, {}
    muc = np.array([rows[i]["muc_mo"] for i in idx])
    pos, neg, bien = muc == "ro", muc == "net", muc == "bien"
    ket = {}
    for ten, khoa in BLUR.items():
        s = np.array([ft[i][khoa] for i in idx])
        bang = []
        for t in sorted(set(s[pos | neg].tolist())):
            m = s <= t
            tp, fp = int((m & pos).sum()), int((m & neg).sum())
            bang.append(dict(t=t, tp=tp, fp=fp, fn=int(pos.sum()) - tp, bien_mo=int((m & bien).sum())))
        chon = chon_nguong([(b["t"], b["tp"], b["fp"]) for b in bang], a.precision_mo)
        m = s <= 250.0  # ngưỡng Android (chỉ có nghĩa với thang 128x128)
        tp250, fp250 = int((m & pos).sum()), int((m & neg).sum())
        ket[ten] = dict(bang=bang, chon=chon, a250=dict(tp=tp250, fp=fp250, fn=int(pos.sum()) - tp250,
                                                        bien_mo=int((m & bien).sum())))
    return ket, dict(ro=int(pos.sum()), net=int(neg.sum()), bien=int(bien.sum()))


# ---------- ghi kết quả ----------
def _v(x):
    return "" if x is None else (round(x, 4) if isinstance(x, float) else x)


def ghi_csv(path, cot, dong):
    with open(path, "w", encoding="utf-8-sig", newline="") as f:
        w = csv.writer(f)
        w.writerow(cot)
        w.writerows([[_v(x) for x in d] for d in dong])


def ghi_bang(ra, kt, km):
    dong = []
    for ten, k in kt.items():
        for b in k["bang"]:
            dong.append([ten, b["t"], b["tp"], b["fp"], b["fn"], *prf(b["tp"], b["fp"], b["fn"]),
                         b["ctp"], b["cfp"], b["cfn"], *prf(b["ctp"], b["cfp"], b["cfn"])])
    ghi_csv(os.path.join(ra, "pr_trung_theo_nguong.csv"),
            ["method", "t_hamming_max", "tp", "fp", "fn", "precision", "recall", "f1",
             "cum_tp", "cum_fp", "cum_fn", "cum_precision", "cum_recall", "cum_f1"], dong)
    dong = [[ten, b["t"], b["tp"], b["fp"], b["fn"], *prf(b["tp"], b["fp"], b["fn"]), b["bien_mo"]]
            for ten, k in km.items() for b in k["bang"]]
    ghi_csv(os.path.join(ra, "pr_mo_theo_nguong.csv"),
            ["method", "t_diem_max", "tp", "fp", "fn", "precision", "recall", "f1", "bien_bi_gan_mo"], dong)
    dong = [[ten, op, n, rc, k["chon"]] for ten, k in kt.items()
            for op, (n, rc) in k["theo_bien_doi"].items()]
    ghi_csv(os.path.join(ra, "recall_theo_bien_doi.csv"), ["method", "bien_doi", "n", "recall", "t_da_chon"], dong)


def ve_png(path, kt, km, tong_hop):
    try:
        import matplotlib
        matplotlib.use("Agg")
        import matplotlib.pyplot as plt
    except ImportError:
        print("Không có matplotlib: bỏ qua PNG, chỉ có CSV.")
        return
    mau = ["#1f77b4", "#d55e00", "#009e73"]
    fig, ax = plt.subplots(1, 2, figsize=(11, 4.6))
    for (title, ks, a_) in (("Ảnh trùng: đường PR theo ngưỡng Hamming", kt, ax[0]),
                            ("Ảnh mờ: đường PR theo ngưỡng điểm Laplacian", km, ax[1])):
        for c, (ten, k) in zip(mau, ks.items()):
            pts = [(prf(b["tp"], b["fp"], b["fn"])) for b in k["bang"]]
            pts = [(r, p) for p, r, _ in pts if p is not None]
            if pts:
                a_.plot(*zip(*pts), color=c, lw=1.6, label=ten)
            if k["chon"] is not None:
                b = next(b for b in k["bang"] if b["t"] == k["chon"])
                p, r, _ = prf(b["tp"], b["fp"], b["fn"])
                a_.plot([r], [p], "o", color=c, ms=7)
        a_.set(xlabel="Recall", ylabel="Precision", title=title, xlim=(0, 1.02), ylim=(0, 1.02))
        a_.grid(alpha=0.25)
        a_.legend(loc="lower left", fontsize=8)
    fig.suptitle("Bộ ảnh TỔNG HỢP: không đại diện ảnh thật. Chấm tròn = ngưỡng đã chọn" if tong_hop
                 else "Chấm tròn = ngưỡng đã chọn theo precision mục tiêu", fontsize=10)
    fig.tight_layout()
    fig.savefig(path, dpi=130)
    plt.close(fig)


def _r(x):
    return None if x is None else round(x, 4)


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawTextHelpFormatter)
    ap.add_argument("--manifest", nargs="+", required=True)
    ap.add_argument("--ra", required=True)
    ap.add_argument("--precision-trung", type=float, default=0.98)
    ap.add_argument("--precision-mo", type=float, default=0.90)
    ap.add_argument("--nguong-toi-da", type=int, default=40)
    ap.add_argument("--seed", type=int, default=20261206)
    a = ap.parse_args()
    os.makedirs(a.ra, exist_ok=True)
    rows = doc_manifest(a.manifest)
    tong_hop = any(os.path.isfile(os.path.join(os.path.dirname(os.path.abspath(m)), ".tong_hop"))
                   for m in a.manifest)
    print(f"{len(rows)} ảnh; tính đặc trưng...")
    ft = tinh_dac_trung(rows)
    kt, cand, meta = do_trung(rows, ft, a)
    km, meta_mo = do_mo(rows, ft, a)
    ghi_bang(a.ra, kt, km)
    ve_png(os.path.join(a.ra, "pr.png"), kt, km, tong_hop)

    def tai(k, t):
        b = next(b for b in k["bang"] if b["t"] == t)
        p, r, f = prf(b["tp"], b["fp"], b["fn"])
        cp, cr, cf = prf(b["ctp"], b["cfp"], b["cfn"])
        return dict(precision=_r(p), recall=_r(r), f1=_r(f), cumPrecision=_r(cp), cumRecall=_r(cr), cumF1=_r(cf))

    out = {
        "algorithmVersion": tt.ALGORITHM_VERSION,
        "ngay": datetime.date.today().strftime("%d/%m/%Y"),
        "kichCoBoAnh": dict(tong=len(rows), theoLoai=dict(Counter(r["loai"] for r in rows)),
                            trung=meta, mo=meta_mo),
        "boAnhTongHop": tong_hop,
        "ghiChu": ("Chưa phải ngưỡng chính thức: bộ ảnh tổng hợp, chỉ để chạy thử harness." if tong_hop else
                   "Ngưỡng đề xuất từ bản tham chiếu Python; chốt chính thức sau khi chạy lại trên Mac với Swift/Vision."),
        "precisionMucTieu": dict(trung=a.precision_trung, mo=a.precision_mo),
        "trung": {ten: dict(hammingMax=k["chon"], **(tai(k, k["chon"]) if k["chon"] is not None else {}),
                            fpTheoLoai=k["fp_theo_loai"]) for ten, k in kt.items()},
        "androidHamming15": tai(kt["phash_android"], 15) if a.nguong_toi_da >= 15 else None,
        "ungVienPhashSwift": dict(hammingMaxDatRecall099=cand, mucTieu=0.99),
        "mo": {ten: dict(diemMax=k["chon"], bienBiGanMo=(next(b["bien_mo"] for b in k["bang"] if b["t"] == k["chon"])
                                                         if k["chon"] is not None else None),
                         **({k2: _r(v) for k2, v in zip(("precision", "recall", "f1"), prf(
                             *[next(b for b in k["bang"] if b["t"] == k["chon"])[x] for x in ("tp", "fp", "fn")]))}
                            if k["chon"] is not None else {}),
                         android250=dict(zip(("precision", "recall", "f1"), map(_r, prf(
                             k["a250"]["tp"], k["a250"]["fp"], k["a250"]["fn"]))), bienBiGanMo=k["a250"]["bien_mo"]))
               for ten, k in km.items()},
    }
    with open(os.path.join(a.ra, "thresholds_de_xuat.json"), "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=2)
    print(json.dumps(out, ensure_ascii=False, indent=1))


if __name__ == "__main__":
    main()
