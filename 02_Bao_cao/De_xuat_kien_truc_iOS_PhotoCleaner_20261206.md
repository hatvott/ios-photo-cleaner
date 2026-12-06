# Khuyến nghị: Swift thuần, feature print xác nhận ảnh trùng, ngưỡng chốt bằng 2.000 ảnh có nhãn

| Ngày | Người lập | Trạng thái | Gửi |
|---|---|---|---|
| 06/12/2026 | Tech Lead DEV | Dự thảo, chờ duyệt | Chủ project |

## Tóm tắt

Làm app iOS bằng Swift/SwiftUI, PhotoKit, Vision; mọi xử lý chạy trên máy. Mỗi ảnh đọc 1 thumbnail, từ đó tính hash 64 bit, feature print và điểm nét, lưu vào SQLite (GRDB). Hash lọc ứng viên, feature print xác nhận. Ngưỡng không lấy từ Android: chốt bằng đường precision-recall trên 2.000 ảnh có nhãn, giữ làm test hồi quy. Lần quét đầu chạy foreground; `BGProcessingTask` chỉ để quét bù ảnh mới khi app đóng. Mọi số hiệu năng là giả định chưa đo. Cần chủ quyết trước M0: Mac, thiết bị thử, tên app, mô hình kinh doanh.

Chi tiết kỹ thuật: [[Phu_luc_kien_truc_iOS_chi_tiet_20261206]]. Số liệu và file:dòng bản Android: [[Tom_tat_ban_Android_20261206]].

## 1. Bản Android đúng luồng, chưa chứng minh độ chính xác

- pHash 64 bit, ngưỡng Hamming 15 (23% bit), union-find bắc cầu; ngưỡng 15 được nâng không có số đo (DUP-01), chú thích ghi 10.
- Độ mờ: 1 ngưỡng cố định (250) trên ảnh 128px bóp vuông, hiệu chuẩn bằng 85 ảnh của 1 máy.
- Ảnh giống chỉ xét khi chụp cách <= 120 s; cụm cắt lát 200 ảnh nên mất cặp ở biên.
- Không có bộ ảnh có nhãn (`TESTING.md:81`); test dùng dữ liệu tổng hợp. Bộ phát hiện `BlurDetector`/`DuplicateDetector.computeHash` không nằm trên luồng quét (dùng `PhotoAnalyzer`).
- Pha dựng nhóm nạp mọi dòng vào RAM, so cặp O(n²); chưa có số đo thời gian.
- "Rác" chỉ là cache và APK, không áp dụng được trên iOS.

## 2. Kiến trúc iOS: mỗi bộ phát hiện một API Apple

Tối thiểu iOS 16 (cần change token; chưa kiểm thị phần). Tính năng iOS 18 bật bằng `#available`.

| Bộ phát hiện | Cách làm |
|---|---|
| Trùng | pHash (bỏ hệ số DC) lọc ứng viên ngưỡng rộng; xác nhận bằng `VNGenerateImageFeaturePrintRequest` + `computeDistance`; nhóm theo ảnh đại diện, không bắc cầu |
| Giống / burst | Cửa sổ thời gian (khởi đầu 120 s), vị trí nếu có, `burstIdentifier` [cần kiểm trên Mac]; xác nhận bằng feature print |
| Mờ | Laplacian (Accelerate/vImage) trên thumbnail giữ tỉ lệ, chia ô lấy ô nét nhất; bỏ qua ảnh tương phản rất thấp; thử thêm đo làm mờ lại, chọn theo đường PR |
| Chụp màn hình | `PHAssetMediaSubtype.photoScreenshot` |
| Rác | v1: screenshot, ảnh đen/tối phẳng; iOS 18: `isUtility` [cần kiểm trên Mac] chỉ làm tín hiệu xếp hạng, không tự chọn |
| Video lớn | `PHAsset` video; dung lượng cần cách khác, chưa thấy API công khai |
| Xóa | `PHAssetChangeRequest.deleteAssets`, không tự dựng thùng rác |

```mermaid
flowchart TD
  A[Quyền Photos] --> B[Liệt kê PHAsset: metadata]
  B --> C{Mới hoặc đã sửa?}
  C -- có --> D[Lô 200-500: 1 thumbnail/ảnh, không tải iCloud]
  D --> E[Hash + điểm nét + tương phản]
  E --> F[Ghi lô vào GRDB]
  F --> C
  C -- hết --> G[Dựng nhóm trên chỉ mục]
  G --> H[Hash lọc cặp, feature print xác nhận]
  G --> I[Mờ, screenshot, rác: truy vấn SQL]
  H --> K[Kết quả, xem trước, xóa]
  I --> K
```

Feature print tính lười (chỉ ảnh trong cặp ứng viên), lưu BLOB kèm revision và phiên bản iOS; đặt `request.revision` tường minh.

## 3. Độ chính xác: đo trước, chốt ngưỡng sau

- Bộ ảnh khoảng 2.000: trùng 700 (250 gốc + 450 biến thể sinh bằng script: nén, đổi cỡ, cắt viền, xoay, đổi sáng, kiểu WhatsApp), âm cứng 400, giống/burst 300, mờ 400 (3 mức: rõ/biên/nét), screenshot và rác 200. Nhãn trong manifest CSV/JSON. Script chạy được trên Windows; ảnh cá nhân chỉ để trên máy, CI dùng ảnh giấy phép mở.
- Độ đo: precision, recall, F1 từng loại, mức cặp và mức cụm; thêm recall của bước lọc ứng viên (mục tiêu >= 0,99). Ca "biên" của ảnh mờ báo riêng.
- Chọn ngưỡng: lấy ngưỡng nhỏ nhất đạt precision mục tiêu trên đường PR, ghi `thresholds.json` kèm phiên bản thuật toán.
- Mục tiêu đề xuất (giả định): trùng precision >= 0,98 / recall >= 0,85; giống >= 0,90 / 0,70; mờ rõ >= 0,90 / 0,60; screenshot >= 0,99 / 0,95. Chỉ tự tick loại đã đạt precision mục tiêu.
- Test hồi quy: XCTest chạy detector trên bộ ảnh, fail khi P/R tụt quá 0,01; chạy khi đổi detector và khi Xcode/iOS lên bản lớn.

## 4. Hiệu năng 50.000 ảnh: quyết định chính

- Thumbnail khoảng 512 px (giả định), `.highQualityFormat` (không dùng `.opportunistic` cho phép đo nét vì có bản `degraded`), `PHCachingImageManager` nạp trước lô kế tiếp [cần kiểm trên Mac: chất lượng thumbnail khi tắt mạng]. Không nạp ảnh gốc; `isNetworkAccessAllowed = false`, ảnh chỉ ở iCloud đánh dấu chờ và báo độ phủ.
- Lô 200-500, 2-4 tác vụ đồng thời (giả định, chốt bằng Instruments); `autoreleasepool` mỗi ảnh; dừng khi `ProcessInfo.thermalState` đạt `.serious`.
- Chỉ mục: GRDB (ghi lô 1 transaction, truy vấn theo chỉ mục, BLOB vector). SwiftData đòi iOS 17 và kém kiểm soát ghi lô [suy luận].
- So cặp: hash trong mảng `UInt64` liền khối, popcount trực tiếp (khoảng 1,25 tỷ phép; thời gian vài giây là giả định); chưa đạt thì thêm multi-index hashing. Feature print chỉ so trong cặp ứng viên.
- Tăng dần: `currentChangeToken` + `fetchPersistentChanges(since:)`; token hết hạn thì quét lại theo `localIdentifier` + `modificationDate`.
- Nền: `BGProcessingTaskRequest` (cần sạc) chỉ để quét bù ảnh mới khi app đóng, không thay lần quét đầu; Apple không nêu giới hạn thời gian nên không giả định, lưu từng lô.
- Mục tiêu (giả định, chưa đo): lần đầu <= 20 phút trên iPhone từ A14; 100 ảnh mới <= 10 s; RAM đỉnh <= 150 MB.

## 5. Kiểm khi chỉ có Windows

Windows làm được: bộ nhãn, script sinh biến thể, bản tham chiếu Python, tài liệu. Từ M1 bắt buộc có Mac (Xcode, Instruments, Simulator). CI: GitHub Actions `macos-15`/`macos-26` hoặc Xcode Cloud (25 giờ/tháng kèm gói Developer, theo developer.apple.com/xcode-cloud/). Thiết bị thật nạp thư viện 50.000 ảnh để chốt số P/R và thời gian; đo bằng XCTest metrics và `os_signpost`.

## 6. Mốc, rủi ro, việc cần chủ quyết

Công là giả định, 1 dev toàn thời gian, khoảng 13 tuần.

| Mốc | Việc | Tiêu chí xong |
|---|---|---|
| M0, 1 tuần | Mac, Xcode, thiết bị, quyền Photos | Chạy trên iPhone thật, đếm đúng `PHAsset` |
| M1, 3 tuần | Bộ ảnh nhãn, harness đo, prototype detector | Có P/R/F1 từng loại, ngưỡng v1 từ đường PR |
| M2, 3 tuần | Pipeline quét: GRDB, lô, change token, resume | Đo trên máy thật đạt mục tiêu hoặc có quyết định điều chỉnh |
| M3, 4 tuần | SwiftUI, xóa, Limited Access, `BGProcessingTask` | Quét, chọn, xóa chạy trên máy thật, 3 khổ máy |
| M4, 2 tuần | TestFlight, thanh toán, privacy, App Review | Tester ngoài, luồng chính không crash |

Rủi ro chính:
1. Thang khoảng cách feature print không có tài liệu, có thể đổi theo revision/iOS: ghim revision, chạy lại test hồi quy.
2. Không có quét nền chắc chắn: lần đầu foreground, có thể hàng chục phút; quét theo lô, tiếp tục được.
3. Ảnh iCloud và Limited Access làm quét thiếu: đo và hiển thị độ phủ.
4. Chưa có Mac nên chưa đo được gì: làm M0 trước.
5. Gộp nhầm làm mất ảnh: precision cao, không tự tick vùng biên, xem trước, Recently Deleted.

Việc cần chủ quyết:

| Việc | Phương án gợi ý |
|---|---|
| Máy build | Mac Apple silicon, RAM >= 16 GB; chưa chắc thì thuê Mac từ xa cho M0-M1 |
| Apple Developer | 99 USD/năm; Personal Team ở M0-M2, đăng ký trước M4 |
| Thiết bị thử | 1 iPhone iOS mới >= 128 GB dành riêng; thêm 1 máy đời cũ |
| Tên app | Dùng lại "ECleanup AI" sau khi kiểm tên trên App Store |
| Mô hình kinh doanh | Miễn phí có giới hạn + mua một lần, không quảng cáo bản đầu; phương án thay: giữ AdMob |
| Người gán nhãn | Chủ máy gán 2.000 ảnh, 1 người gán lại 300 để đo đồng thuận |

## Nguồn và trạng thái số

Truy cập 06/12/2026. Danh sách đầy đủ và các điểm [cần kiểm trên Mac]: [[Phu_luc_kien_truc_iOS_chi_tiet_20261206]].

- developer.apple.com/documentation/vision/vngenerateimagefeatureprintrequest
- developer.apple.com/documentation/vision/vnfeatureprintobservation/computedistance(_:to:)
- developer.apple.com/documentation/photos/phphotolibrary/fetchpersistentchanges(since:)
- developer.apple.com/documentation/photos/phimagerequestoptions/isnetworkaccessallowed
- developer.apple.com/documentation/backgroundtasks/bgprocessingtaskrequest
- developer.apple.com/documentation/photos/phassetmediasubtype/photoscreenshot
- developer.apple.com/programs/whats-included/ (99 USD/năm)
- github.com/actions/runner-images (runner macOS)
- developer.apple.com/xcode-cloud/ (25 giờ/tháng)

Mọi số P/R mục tiêu, thời gian, RAM, công là giả định, chưa đo.
