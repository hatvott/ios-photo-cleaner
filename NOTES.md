# NOTES — 22.iOS_Photo_Cleaner

Cập nhật: 31/12/2026

## Mục tiêu và trạng thái

- Mục tiêu cuối: app iOS dọn ảnh (trùng, giống, mờ, chụp màn hình, video lớn) chạy hoàn toàn trên máy, chính xác cao, quét được thư viện 50.000+ ảnh, phát hành App Store.
- Project cá nhân, git dùng tài khoản hatvott ([[QUYET_DINH]]). Được tái sử dụng toàn bộ bản Android ECleanup v1.0.13 (`01_Nguon/ECleanup-AI-Photo-Cleaner`): Kotlin/TFLite không chạy trên iOS nên dùng lại luồng 4 pha, ngưỡng lịch sử, tài nguyên, tài liệu; viết lại bằng Swift.
- 06/12/2026: đề xuất kiến trúc đã duyệt ("Triển đi"). Đã có khung mã iOS (03_iOS, đã build qua CI) và bộ công cụ đo (04_Do_luong, chạy được trên Windows). Remote hatvott/ios-photo-cleaner, build bằng CI macOS (nhánh ci/macos); app đã đổi tên Picgon. Bước hiện tại: nộp duyệt App Store 1.0, đo trên iPhone qua TestFlight.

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
(cập nhật 27/12/2026, phiên VS Code)
- Mục tiêu hiện tại: đưa Picgon (bundle com.vhs.picgon) lên App Store. Bản 1.0.0 đã tải lên App Store Connect/TestFlight 27/12 (run 52051804846, UPLOAD SUCCEEDED, Delivery UUID 6fc9d288…). Bản ghi app trên App Store Connect đã có.
- CI: ios.yml trên nhánh ci/macos; job testflight chạy tay `gh workflow run ios.yml --ref ci/macos -f testflight=true`; job iap (commit 415e1e5) tạo sản phẩm IAP bằng khóa API, chưa chạy. GitHub Secrets hatvott/ios-photo-cleaner có APPLE_TEAM_ID, ASC_ISSUER_ID, ASC_KEY_ID, ASC_KEY_P8 (không chép giá trị).
- Đã xong: đổi tên Picgon toàn bộ (24/12, CI 51123846446 xanh); fastlane + metadata en/vi, bỏ nút "Mở Ảnh" (23/12); PrivacyInfo + phiên bản 1.0.0.
- Chờ người dùng: (1) bật tester nội bộ TestFlight khi Apple xử lý xong build, cài trên iPhone thật, báo kết quả mua Sandbox; (2) xác nhận Paid Apps Agreement, ngân hàng, thuế để chạy job iap tạo 6 sản phẩm; (3) URL chính sách bảo mật thật (StoreConfig.swift:25, đề xuất GitHub Pages hatvott), email hỗ trợ, tên pháp nhân VHS; (4) tự tra nhãn hiệu Picgon (chưa tra WIPO, Cục SHTT, tên miền); EU: gợi ý bỏ ở bản đầu.
- Còn thiếu trước khi nộp duyệt: ảnh store, App Privacy, nộp duyệt (hỏi người dùng trước bước nộp). Báo cáo: [[Phat_hanh_AppStore_20261222]], [[Dat_ten_app_20261223]].
- Git: tự push ci/macos; người dùng KHÔNG duyệt fast-forward main (20/12), không push main.
- Việc mở cũ: thẻ "Đã xóa gần đây" (đã code, chờ đo trên máy), số đo feature print.
- Quy ước: không ghi Co-Authored-By; Windows không build Xcode, mọi khẳng định build ghi "cần kiểm trên CI/Mac".

31/12/2026 — Đã review: nv:kiem-duyet — CHƯA ĐẠT (0/6 mục tiêu đạt: chưa nộp duyệt App Store, chưa đo trên iPhone; đã sửa lỗi tài liệu)
31/12/2026 — Đã review: nv:kiem-duyet — CHƯA ĐẠT (0/9 nhóm tiêu chí: chưa nộp duyệt App Store, chưa đo trên iPhone, chưa có lint trong CI)
31/12/2026 — Đã review: nv:kiem-duyet — CHƯA ĐẠT (0/8 nhóm tiêu chí: chưa nộp duyệt, chưa đo iPhone thật, test run 52991208449 chưa xong lúc kiểm)
31/12/2026 — Đã review: nv:kiem-duyet — CHƯA ĐẠT (lint + test đạt thật; mục tiêu cuối và M0–M4 chưa đạt: chưa nộp duyệt, chưa đo iPhone thật)
31/12/2026 — Đã review: nv:kiem-duyet — CHƯA ĐẠT (lint + test đạt; mục tiêu cuối, M0–M4, đo BRD-1/2 chưa đạt: chờ người dùng nộp duyệt và cài TestFlight)
