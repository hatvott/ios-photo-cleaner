# 04_Do_luong: bộ công cụ đo độ chính xác app dọn ảnh iOS

Mục đích: đo P/R/F1 của pHash, dHash, Laplacian trên ảnh có nhãn, chọn ngưỡng theo precision mục tiêu trước khi viết Swift.
Chỉ cần Python 3 + numpy + Pillow (matplotlib nếu muốn vẽ PNG). Ảnh không rời máy. Luôn chạy `python -I`.

## Chạy thử bằng bộ tổng hợp (không cần ảnh thật)
1. `python -I -m unittest` (trong thư mục này): chạy 14 test.
2. `python -I tao_bo_tong_hop.py`: sinh `_bo_tong_hop/` (150 ảnh gốc, biến thể, `manifest.csv`).
3. `python -I do_pr.py --manifest _bo_tong_hop/manifest.csv --ra ket_qua/lan_thu`: ra CSV, `pr.png`, `thresholds_de_xuat.json`.
   Tham số: `--precision-trung 0.98 --precision-mo 0.90`. Số trên bộ tổng hợp KHÔNG đại diện ảnh thật.

## Chuẩn bị ~2.000 ảnh thật (chỉ để trong `anh_that/`, đã nằm trong .gitignore, không commit)
1. Chọn 250 ảnh khác nhau vào `anh_that/dup/`; 400 ảnh nét vào `anh_that/mo_goc/`.
2. `python -I sinh_bien_the.py --goc anh_that/dup --goc-mo anh_that/mo_goc --ra anh_that/sinh --so-bien-the 2`
   (sinh biến thể trùng và 3 mức mờ nét/biên/rõ; manifest ở `anh_that/sinh/manifest_sinh.csv`).
3. Gán nhãn tay, theo `MAU_manifest.csv`, vào `anh_that/manifest_tay.csv`:
   - giống/burst (~300): cùng cảnh chụp liên tiếp, cùng `nhom` S0001, S0002...; `loai=similar`.
   - âm cứng (~400): cảnh giống nhau nhưng KHÔNG phải trùng (cùng chỗ, khác khoảnh khắc); `loai=negative`. Phải xem từng cặp: nhãn sai làm sai cả precision.
   - mờ biên: ảnh mờ nhẹ mà người xem còn phân vân; `loai=blur_level, muc_mo=bien`.
   - screenshot và rác (~200): `loai=screenshot`.
   Ảnh chưa gán nhãn không đưa vào manifest (nếu ngầm trùng ảnh khác sẽ thành cặp âm giả).
4. `python -I do_pr.py --manifest anh_that/sinh/manifest_sinh.csv anh_that/manifest_tay.csv --ra ket_qua/anh_that_<ngày>`

## Đưa ngưỡng sang app
Đọc `thresholds_de_xuat.json` (`trung.phash_swift.hammingMax`, `mo.blur_tile3x3_512.diemMax`, `algorithmVersion`), chép giá trị vào
`03_iOS/PhotoCleaner/Resources/thresholds.json` theo khóa mà Swift đọc. Chỉ chép khi `boAnhTongHop=false`, rồi chạy lại trên Mac với Swift/Vision.
Hash xoay + cắt viền (mô phỏng PhotoCleanerCore): `python -I do_bien_the.py --manifest <manifest> --ra ket_qua/<thư mục>`; kết quả bộ tổng hợp: `ket_qua/ket_qua_bien_the_20261206.md`.
Chưa đo ở đây: giống/burst và screenshot (cần feature print, PhotoKit trên Mac).
