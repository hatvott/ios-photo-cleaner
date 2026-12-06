# NOTES — 22.iOS_Photo_Cleaner

Cập nhật: 06/12/2026

## Mục tiêu và trạng thái

- Mục tiêu cuối: app iOS dọn ảnh (trùng, giống, mờ, chụp màn hình, video lớn) chạy hoàn toàn trên máy, chính xác cao, quét được thư viện 50.000+ ảnh, phát hành App Store.
- Project cá nhân, git dùng tài khoản hatvott ([[QUYET_DINH]]). Được tái sử dụng toàn bộ bản Android ECleanup v1.0.13 (`01_Nguon/ECleanup-AI-Photo-Cleaner`): Kotlin/TFLite không chạy trên iOS nên dùng lại luồng 4 pha, ngưỡng lịch sử, tài nguyên, tài liệu; viết lại bằng Swift.
- 06/12/2026: đề xuất kiến trúc đã duyệt ("Triển đi"). Đã có khung mã iOS (03_iOS, chưa build) và bộ công cụ đo (04_Do_luong, chạy được trên Windows). Git cục bộ, tác giả hatvott, chưa remote. Bước chặn: cần Mac + iPhone để build (M0-b).

## File hiện hành

- 06/12/2026 tối: mã đủ tính năng (PA_20261206_1904) ~6.800 dòng Swift, chưa build; gói mới output/2026-12/iOS_PhotoCleaner_ma_nguon_v2_20261206.zip; checklist [[Checklist_thu_tren_Mac_v1]]; chính sách [[Chinh_sach_quyen_rieng_tu_v1]] (dự thảo); 48 TODO(Mac) trong 03_iOS/README.md. Chủ máy sẽ test một lần trên Mac.
- Hướng dẫn build trên Mac (M0-b): [[Huong_dan_build_tren_Mac_20261206]]; gói mã gửi Telegram: output/2026-12/iOS_PhotoCleaner_ma_nguon_20261206.zip
- Báo cáo đề xuất (2–3 trang): [[De_xuat_kien_truc_iOS_PhotoCleaner_20261206]] (02_Bao_cao/)
- Phụ lục kỹ thuật (API Apple, nguồn): [[Phu_luc_kien_truc_iOS_chi_tiet_20261206]]
- Tóm tắt bản Android có file:dòng: [[Tom_tat_ban_Android_20261206]]
- Việc và mốc: [[TASKS]]. Phương án đã duyệt: [[PA_20261206_1726]]
- Mã iOS: 03_iOS/README.md (cách mở trên Mac, TODO(Mac)). Công cụ đo: 04_Do_luong/README.md; kết quả thử: [[ket_qua_bo_tong_hop_20261206]]

## Bản Android làm gì (gốc mã: app/src/main/java/com/dkgroup/aiphotocleaner/)

- Trùng: pHash 64 bit (128px → 32x32 xám → DCT 8x8), Hamming ≤ 15, union-find, so cặp O(n²). Nguồn: data/ml/PhotoAnalyzer.kt:25-27, DuplicateDetector.kt:36. Yếu: 15/64 bit dễ gộp nhầm; chú thích dòng 25 ghi ≤10; ngưỡng được nâng lên mà không có số đo.
- Giống (chụp liên tiếp): cùng thư mục, cách ≤ 120 giây, xác nhận bằng MobileNetV3 small 224px, cosine ≥ 0,85, mỗi cụm tối đa 200 ảnh. Nguồn: DetectionGrouper.kt:37,49; SimilarPhotoDetector.kt:36-38. Yếu: ảnh giống nhau chụp cách xa không được xét; 0,85 chưa đo.
- Mờ: phương sai Laplacian trên ảnh xám 128x128, < 250 là mờ. Nguồn: BlurDetector.kt:37-38, PhotoAnalyzer.kt:70-87. Yếu: ngưỡng cố định, chỉ hiệu chuẩn bằng 85 ảnh.
- Chụp màn hình: luật theo thư mục, tên file, kích thước màn hình (11 cỡ) và MIME png/webp. Nguồn: ScreenshotDetector.kt:32-98. Câu "> 99%" trong mã không có số đo kèm theo. iOS có sẵn cờ `photoScreenshot`.
- Rác: chỉ là cache của app và APK còn sót (JunkScanner.kt), không lọc ảnh rác theo nội dung, không áp dụng được trên iOS.
- Video lớn: lọc theo dung lượng ≥ 50 MB (VideoScanner.kt:26).
- Xóa: chuyển vào thùng rác 30 ngày qua hộp thoại hệ thống. Mặc định tick mọi ảnh trong nhóm trừ 1, nên gộp nhầm là mất ảnh.
- Quét: 4 pha, lô 64, quét tăng dần theo DATE_MODIFIED, tối đa 8 luồng, chạy bằng foreground service. Pha cuối nạp toàn bộ dòng vào RAM.
- Kiếm tiền: AdMob và mua một lần để tắt quảng cáo.
- Đo lường: chưa có bộ ảnh có nhãn, chưa đo precision/recall (TESTING.md:81 ghi "Fixtures: None exist").

## Hướng iOS (đã duyệt 06/12/2026)

- Trùng: hash nhanh để lọc ứng viên, xác nhận bằng Vision feature print. Giống: feature print kết hợp cửa sổ thời gian. Mờ: Laplacian bằng Accelerate trên thumbnail cỡ chuẩn. Chụp màn hình: cờ PhotoKit.
- Quét theo lô, chỉ dùng thumbnail từ PHImageManager, không tải ảnh từ iCloud, chỉ mục lưu bằng SQLite/GRDB, quét tăng dần bằng PHPersistentChangeToken, BGProcessingTask chỉ để quét bù ảnh mới khi app đóng (lần quét đầu chạy khi app mở).
- Chốt ngưỡng bằng bộ 2.000 ảnh có nhãn và đường PR trước khi làm giao diện.
- Kiểm: cần Mac Apple silicon và iPhone thật; CI macOS chỉ dùng để build và test.
- Đo trên bộ tổng hợp (không đại diện ảnh thật): pHash ngưỡng 15 đạt P 0,98 / R 0,61; thêm hash xoay + vùng giữa (ngưỡng biến thể 12) lên R 0,98, không thêm cặp âm ([[ket_qua_bien_the_20261206]]). Ngưỡng mờ 250 chỉ đúng thang 128x128.

## Bối cảnh gần nhất

Cập nhật 06/12/2026, cuối phiên.
- Đã xong phương án [[PA_20261206_1904]] (hoàn thiện mã trên Windows, 5 đợt): ~6.800 dòng Swift trong 03_iOS, CHƯA build, 75 hàm test chưa chạy.
  - Lõi: hash 4 hướng xoay + hash vùng giữa (cắt viền), mờ chuẩn hóa 128x128, video lớn, chụp màn hình cũ, SelectionPolicy (vùng biên 0,25 không tự tick).
  - Quét: tiếp sau khi tắt app, quét tăng dần (change token), độ phủ iCloud/Limited, hủy, BGTask.
  - UI: Onboarding, Dashboard, Groups (Category, Viewer, DeletePreview), Settings; StoreKit 2 (Store/), hạn mức 50 ảnh/ngày; vi/en (Localizable.xcstrings).
  - Review chéo ĐẠT có điều kiện, đã sửa 5 lỗi (SWIFT_VERSION 5.0, Text(Text), "Chọn tất cả" tick ảnh giữ/yêu thích, kiểm lại yêu thích trước khi xóa, GRDB cho target test). 48 TODO(Mac) trong 03_iOS/README.md.
- Đã gửi chủ máy qua Telegram: zip v2, hướng dẫn build, checklist. Chủ máy sẽ test MỘT LẦN trên Mac (đã có Mac, chưa biết chip/macOS).
- 07/12/2026: đã commit cục bộ 1406ffa (toàn bộ mã đủ tính năng + đo biến thể); 07/12/2026: remote origin = github.com/hatvott/ios-photo-cleaner (riêng tư), main đã đẩy; nhánh ci/macos có workflow CI, chưa đẩy.
- Quyết định/quy ước mới (06/12/2026, xem [[QUYET_DINH]]):
  - Viết đủ mã trên Windows trước, test Mac một lần sau.
  - Kiểm compile: CI macOS trên repo riêng tư hatvott (đã duyệt hướng, chưa làm vì gh chỉ đăng nhập hatvosp).
  - Kinh doanh: miễn phí 50 ảnh/ngày + mua một lần (product id com.hatvott.photocleaner.unlock, giá 4.99 trong Products.storekit chỉ là số thử), không quảng cáo.
  - Tên hiển thị "ECleanup AI"; ngôn ngữ gốc của mã là en (key tiếng Anh), máy tiếng Việt hiện tiếng Việt.
- Bản hiện hành:
  - Mã: output/2026-12/iOS_PhotoCleaner_ma_nguon_v3_20261206.zip (= trạng thái thư mục hiện tại; v3 thêm ngưỡng biến thể 12, sửa nền 2 màn, công cụ đo xoay/cắt viền); hướng dẫn mã + TODO: 03_iOS/README.md.
  - [[Huong_dan_build_tren_Mac_20261206]], [[Checklist_thu_tren_Mac_v1]] (130 bước).
  - [[Chinh_sach_quyen_rieng_tu_v1]] (dự thảo) + [[Chinh_sach_quyen_rieng_tu_v1_ghichu]] (căn cứ: Luật 91/2025, NĐ 356/2025; còn mở chủ thể đứng tên cá nhân).
  - Store/TICH_HOP.md (cách nối StoreKit).
- Việc kế tiếp: chờ kết quả test Mac (log build, swift test, số đếm ảnh) rồi sửa lỗi; khi có gh hatvott thì xin duyệt tạo repo + push + CI.
- Đang chờ người dùng (chi tiết trong [[TASKS]]):
  - kết quả test trên Mac theo checklist;
  - đăng nhập gh bằng hatvott để chạy CI (A-a);
  - email hỗ trợ + nơi đăng chính sách quyền riêng tư (gợi ý: email riêng, GitHub Pages hatvott);
  - rà bản dịch tiếng Việt khi test; iPhone thử; Apple Developer; người gán nhãn; ~250 ảnh thật cho 04_Do_luong/_anh_that/.
