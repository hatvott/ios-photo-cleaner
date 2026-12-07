"""Gắn ngày chụp EXIF (DateTimeOriginal) cho bộ ảnh tổng hợp trước khi nạp vào Simulator (chỉ dùng trong CI).

Không có ngày chụp thì simctl addmedia lấy giờ nạp, mọi ảnh cách nhau vài giây nên bước "Giống" (cửa sổ 120 giây)
coi gần như mọi ảnh là chụp liên tiếp. Ở đây mỗi cảnh cách nhau 10 phút; ảnh cùng cụm giống (giong_c<c>_<k>) và
biến thể của cùng ảnh gốc (<gốc>__<phép>) cách nhau 2 giây. Chỉ chèn khối EXIF (piexif.insert), không mã hóa lại ảnh.

Dùng: python -I gan_ngay_exif.py <thư mục ảnh>
"""
import datetime as dt
import os
import re
import sys

import piexif


def khoa(stem):
    m = re.match(r"(giong_c\d+)_\d+$", stem)
    return m.group(1) if m else stem.split("__")[0]


def main():
    goc = os.path.abspath(sys.argv[1])
    files = sorted(
        os.path.join(r, f) for r, _, fs in os.walk(goc) for f in fs if f.lower().endswith(".jpg")
    )
    bat_dau = dt.datetime(2026, 1, 1, 8, 0, 0)
    o_khoa, dem, loi = {}, {}, 0
    for p in files:
        k = khoa(os.path.splitext(os.path.basename(p))[0])
        if k not in o_khoa:
            o_khoa[k] = len(o_khoa)
        lan = dem.get(k, 0)
        dem[k] = lan + 1
        t = bat_dau + dt.timedelta(minutes=10 * o_khoa[k], seconds=2 * lan)
        s = t.strftime("%Y:%m:%d %H:%M:%S").encode()
        try:
            try:
                ex = piexif.load(p)
            except Exception:
                ex = {"0th": {}, "Exif": {}, "GPS": {}, "1st": {}, "thumbnail": None}
            ex.setdefault("Exif", {})[piexif.ExifIFD.DateTimeOriginal] = s
            ex["Exif"][piexif.ExifIFD.DateTimeDigitized] = s
            ex.setdefault("0th", {})[piexif.ImageIFD.DateTime] = s
            ex["thumbnail"] = None
            ex.pop("1st", None)
            piexif.insert(piexif.dump(ex), p)
        except Exception as e:  # ảnh lỗi thì bỏ qua, không dừng CI
            loi += 1
            print(f"loi {os.path.basename(p)}: {e}")
    print(f"gan_ngay: {len(files) - loi}/{len(files)} anh jpg, {len(o_khoa)} canh, loi={loi}")


if __name__ == "__main__":
    main()
