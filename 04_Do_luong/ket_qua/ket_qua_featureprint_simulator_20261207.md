Trạng thái: tham chiếu, đo trên Simulator CI run 47839341265 (iOS 26.2, Revision1) với bộ ảnh tổng hợp; KHÔNG đại diện iPhone. Kết luận: Vision feature print trên Simulator không phân biệt được ảnh, phải đo lại trên iPhone thật. Lập bằng [[cham_cap_featureprint.py]].

# Khoảng cách feature print trên Simulator CI theo nhãn bộ tổng hợp

Nguồn: smoke_pairs.csv.gz (# revision=1 dims=2048 anh=837). Đo trên Simulator + ảnh tổng hợp, không đại diện iPhone/ảnh thật.
Tên file không có trong manifest: 0 (vd []).

| Lớp | Số cặp | min | p10 | p50 | p90 | max |
|---|---|---|---|---|---|---|
| trung | 4095 | 0.0762 | 0.1023 | 0.1208 | 0.1470 | 0.8970 |
| giong | 30 | 0.0900 | 0.0977 | 0.1164 | 0.1326 | 0.1672 |
| am_cung | 1 | 0.1396 | 0.1396 | 0.1396 | 0.1396 | 0.1396 |
| am | 345501 | 0.0708 | 0.1021 | 0.1209 | 0.1464 | 0.9062 |

Trùng theo phép biến đổi:

| Phép | Số cặp | p50 | p90 | max |
|---|---|---|---|---|
| bien_the_voi_bien_the | 3510 | 0.1207 | 0.1472 | 0.8970 |
| bo_exif | 45 | 0.1261 | 0.1494 | 0.2150 |
| chat | 45 | 0.1187 | 0.1392 | 0.1814 |
| crop10 | 45 | 0.1182 | 0.1408 | 0.1563 |
| crop5 | 45 | 0.1238 | 0.1491 | 0.5831 |
| jpeg50 | 45 | 0.1207 | 0.1383 | 0.1463 |
| jpeg75 | 45 | 0.1251 | 0.1438 | 0.1701 |
| jpeg95 | 45 | 0.1223 | 0.1504 | 0.8891 |
| resize25 | 45 | 0.1274 | 0.1499 | 0.1853 |
| resize50 | 45 | 0.1212 | 0.1407 | 0.1628 |
| rot180 | 45 | 0.1239 | 0.1419 | 0.1497 |
| rot90 | 45 | 0.1243 | 0.1436 | 0.1811 |
| sang_giam15 | 45 | 0.1193 | 0.1421 | 0.2173 |
| sang_tang15 | 45 | 0.1178 | 0.1443 | 0.1661 |

Ngưỡng gợi ý (gán khi khoảng cách ≤ ngưỡng):

- trung (không tính xoay): không ngưỡng nào đạt P ≥ 0.98
- giong: không ngưỡng nào đạt P ≥ 0.9
- tại 0.02: trùng P nan R 0.000; giống P nan R 0.000
- tại 0.05: trùng P nan R 0.000; giống P nan R 0.000
- tại 0.1: trùng P 0.011 R 0.072; giống P 0.000 R 0.133
- tại 0.2: trùng P 0.011 R 0.989; giống P 0.000 R 1.000
- tại 0.4: trùng P 0.011 R 0.994; giống P 0.000 R 1.000
- tại 0.8: trùng P 0.011 R 0.997; giống P 0.000 R 1.000
