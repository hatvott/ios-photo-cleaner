# Harness đo chạy xong trên bộ tổng hợp; pHash bỏ DC ngang pHash Android, xoay và cắt 10% làm hụt recall

| Ngày | Người lập | Trạng thái | Gửi ai |
|---|---|---|---|
| 06/12/2026 | Dev lead | Dự thảo, [đo trên bộ tổng hợp] | Chủ máy |

## Tóm tắt

Số dưới đây chỉ chứng minh harness chạy đúng từ đầu đến cuối. Chúng KHÔNG đại diện ảnh thật: bộ gồm 150 ảnh gốc vẽ bằng gradient, hình khối, chữ, nhiễu; 815 ảnh sau khi sinh biến thể. Ngưỡng đề xuất chưa phải ngưỡng chính thức. Bộ ảnh thật 2.000 ảnh của chủ máy và lần chạy lại trên Mac mới cho số dùng được. Mọi phép đo dùng bản Python tham chiếu, chưa phải Swift/Vision.

## Trùng: pHash bỏ DC và pHash Android cho kết quả gần như nhau [đo trên bộ tổng hợp]

Precision mục tiêu 0,98; 695 ảnh, 4.095 cặp dương, 237.070 cặp âm. Ngưỡng là Hamming lớn nhất còn giữ precision.

| Thuật toán | Hamming chọn | Precision | Recall | F1 | Cụm: P / R |
|---|---|---|---|---|---|
| pHash Android (có DC), ngưỡng Android 15 | 15 | 0,9805 | 0,6139 | 0,7551 | 0,9794 / 0,6151 |
| pHash bỏ DC (Swift dự kiến) | 15 | 0,9816 | 0,6115 | 0,7535 | 0,9839 / 0,6125 |
| dHash | 4 | 0,9803 | 0,5116 | 0,6723 | 0,9803 / 0,5116 |

Recall theo phép biến đổi (pHash bỏ DC, Hamming 15): jpeg 95/75/50, resize 50%/25%, sáng ±15%, kiểu chat, gỡ EXIF đều 100%; cắt 5% đạt 93%; cắt 10% đạt 4%; xoay 90 và 180 đạt 0%. Recall lọc ứng viên 0,99 chỉ đạt khi Hamming ≤ 38, mức không còn lọc được gì.

## Mờ: chuẩn 512 chia ô cho cùng P/R với 128 bóp vuông, nhưng thang điểm khác hẳn [đo trên bộ tổng hợp]

Precision mục tiêu 0,90; 40 ảnh "rõ" (dương), 40 "nét" (âm), 40 "biên" báo riêng. Gán mờ khi điểm ≤ ngưỡng.

| Thuật toán | Ngưỡng chọn | Precision | Recall | Biên bị gán mờ | Ngưỡng 250: P / R / biên |
|---|---|---|---|---|---|
| Laplacian 128x128 bóp vuông (Android) | 176,9 | 0,909 | 1,00 | 21/40 | 0,667 / 1,00 / 37 |
| Laplacian 512 toàn ảnh | 38,0 | 0,909 | 1,00 | 40/40 | 0,500 / 1,00 / 40 |
| Laplacian 512 chia ô 3x3, ô nét nhất | 64,9 | 0,909 | 1,00 | 40/40 | 0,506 / 1,00 / 40 |

Ngưỡng 250 chỉ có nghĩa với thang 128x128; dùng lại trên thang 512 sai hoàn toàn.

## Nhận xét

1. Harness chạy đủ: sinh bộ, sinh biến thể, đặc trưng, P/R mức cặp và cụm, chọn ngưỡng, JSON, PNG. Test 11/11 đạt.
2. Cặp âm sai (47 ở pHash bỏ DC: 30 burst, 16 screenshot, 1 cặp biến thể) gần hết là burst (30) và screenshot tổng hợp giống nhau (16): đúng chỗ bước xác nhận feature print phải xử lý. Bước này chưa đo được trên Windows.
3. pHash không chịu xoay và cắt ≥10%. Nếu muốn bắt các ca này cần so thêm hash của 4 hướng xoay hoặc đặc trưng khác; nên quyết sau khi có ảnh thật, vì ảnh trùng thật hiếm khi bị xoay pixel.
4. Ảnh mờ tổng hợp tách quá sạch (recall 1,00 ở mọi bản) nên chưa so được ba cách đo; ca "biên" ngoài đời mới là chỗ phân biệt. [Suy luận]
5. Việc tiếp: chủ máy chuẩn bị ảnh thật và nhãn tay theo README; chưa cần đổi kiến trúc.

## Nguồn và trạng thái số

Sinh từ `tao_bo_tong_hop.py`, `do_pr.py` (seed 20261206), file gốc: `ket_qua/bo_tong_hop_20261206/` (`thresholds_de_xuat.json`, CSV, `pr.png`). Resize Pillow BILINEAR khác Android `createScaledBitmap`: số tuyệt đối [cần kiểm trên Android/Mac]. Giống/burst và screenshot chưa đo (cần feature print và PhotoKit).
