# Hash xoay + cắt viền: recall bước lọc trùng tăng từ 0,61 lên 0,98 trên bộ tổng hợp

Ngày đo: 06/12/2026. Bộ ảnh: `_bo_tong_hop/manifest.csv` (695 ảnh, 4.095 cặp dương, 237.070 cặp âm). Đây là ảnh tổng hợp, KHÔNG đại diện ảnh thật.
Lệnh: `python -I do_bien_the.py --manifest _bo_tong_hop/manifest.csv --ra ket_qua/bien_the_20261206`. Số gốc: `bien_the_20261206/ket_qua_bien_the.json`.
Cách tính: mô phỏng `PerceptualHash.computeVariants` + `HashMatrix.isCandidate` (PhotoCleanerCore). Hash gốc ngưỡng 15, viền bỏ 10% mỗi cạnh.

| Cách lọc | Recall cặp | Precision cặp | Cặp âm lọt | rot90 | rot180 | crop5 | crop10 |
|---|---|---|---|---|---|---|---|
| Chỉ hash gốc (≤15) | 0,611 | 0,982 | 47 | 0% | 0% | 93% | 4% |
| + biến thể ≤6 | 0,954 | 0,988 | 47 | 100% | 100% | 93% | 100% |
| + biến thể ≤10 | 0,969 | 0,988 | 47 | 100% | 100% | 96% | 100% |
| + biến thể ≤12 | 0,976 | 0,988 | 47 | 100% | 100% | 98% | 100% |
| + biến thể ≤15 | 0,978 | 0,977 | 93 | 100% | 100% | 98% | 100% |

Kết luận [đã kiểm: bien_the_20261206/ket_qua_bien_the.json]:
- So thêm hash 4 hướng xoay và hash vùng giữa bắt được toàn bộ ảnh xoay 90/180 và ảnh cắt viền 10% trong bộ tổng hợp, không thêm cặp âm nào ở ngưỡng ≤12.
- Ngưỡng biến thể 15 (giá trị cũ) làm cặp âm tăng từ 47 lên 93, chủ yếu do các biến thể của hai nhóm khác nhau khớp chéo.
- Đã đổi `phashVariantMaxHamming` từ 15 xuống 12 trong `03_iOS/PhotoCleaner/Resources/thresholds.json` và `Thresholds.fallback`. Trạng thái: giả định, chờ đo trên ảnh thật (M1).
- 47 cặp âm còn lại là ảnh chụp màn hình và ảnh giống (similar). App còn bước xác nhận bằng Vision feature print phía sau, nên những cặp này chưa chắc đã bị gộp nhầm. Cần kiểm trên Mac.

Giới hạn: Pillow BILINEAR thay cho resizeBox của Swift nên số tuyệt đối có thể lệch nhẹ. Ảnh xoay trong bộ tổng hợp là xoay đúng 90/180 độ, chưa có ảnh xoay lệch góc nhỏ.
