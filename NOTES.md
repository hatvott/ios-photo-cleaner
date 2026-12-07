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

Cập nhật 07/12/2026, cuối phiên.
- Mã iOS đủ tính năng (~6.800 dòng Swift, PA_20261206_1904) đã build qua CI (Simulator) 07/12/2026; chưa chạy trên iPhone thật. Hiệu năng, quét ảnh thật vẫn ghi "cần kiểm trên thiết bị".
- Git: remote origin = github.com/hatvott/ios-photo-cleaner (riêng tư, tạo 07/12/2026 bằng thông tin đăng nhập hatvott có sẵn trong Git Credential Manager; gh CLI vẫn chỉ đăng nhập hatvosp, nên gọi API bằng `git credential fill` username=hatvott). Nhánh main đã đẩy đến 98c0aca.
- 07/12/2026: CI XANH lần đầu (run 47718609609, ~2 phút): xcodegen + build app + 76 test (51 lõi PhotoCleanerCore + 25 app trên Simulator iPhone 16) đạt. Lần 1 lỗi AppViewModel.swift:212 thiếu import PhotosUI, sửa ở 6a524a1. Log: output/2026-12/ci_log_47718609609/. CI chỉ chứng minh biên dịch + test đơn vị; quét thư viện ảnh thật, hiệu năng vẫn cần kiểm trên iPhone.
- 07/12/2026: main = a6ef8dd (fast-forward từ ci/macos, đã duyệt), CI trên main xanh run 47783591065. Commit ghi chú sau đó chỉ ở cục bộ, đẩy cùng lần push sau. Push nào cũng phải xin CAN_DUYET từng lần.
  - Workflow: macos-15, timeout 40 phút, swift test lõi → xcodegen → build-for-testing/test-without-building trên Simulator iPhone 16 → lưu log 7 ngày. Repo riêng tư nên phút macOS tính hệ số 10.
- Việc xong 06–07/12/2026:
  - 15 ảnh mô phỏng giao diện dựng từ mã (output/2026-12/giao_dien_mo_phong_20261206/, không phải ảnh chụp app thật).
  - Đo hash xoay/cắt viền trên bộ tổng hợp ([[ket_qua_bien_the_20261206]]): độ phủ lọc trùng 0,61→0,98, không thêm cặp âm ở ngưỡng 12 → đổi phashVariantMaxHamming 15→12 (thresholds.json + Thresholds.fallback; còn là giả định, đo lại trên ảnh thật).
  - Sửa nền systemGroupedBackground cho CategoryView, DeletePreviewView.
  - Kiểm sơ bộ tên "ECleanup AI": chưa có app trùng đúng tên, có tên gần là "Cleanup AI - Phone Cleaner".
- Quyết định/quy ước còn hiệu lực ([[QUYET_DINH]]): viết đủ mã trên Windows rồi test Mac một lần; CI trên repo riêng tư hatvott; miễn phí 50 ảnh/ngày + mua một lần (com.hatvott.photocleaner.unlock), không quảng cáo; tên hiển thị "ECleanup AI"; key chuỗi tiếng Anh, có bản vi.
- Bản hiện hành:
  - Mã: repo hatvott/ios-photo-cleaner (main) + nhánh ci/macos; gói zip output/2026-12/iOS_PhotoCleaner_ma_nguon_v3_20261206.zip (đã gửi Telegram; output/ không vào git).
  - [[Huong_dan_build_tren_Mac_20261206]], [[Checklist_thu_tren_Mac_v1]] (130 bước), 03_iOS/README.md (48 TODO(Mac)).
  - [[Chinh_sach_quyen_rieng_tu_v1]] (dự thảo) + ghi chú; Store/TICH_HOP.md.
  - Công cụ đo: 04_Do_luong (14/14 test Python đạt), do_bien_the.py.
- Đang chờ người dùng (chi tiết trong [[TASKS]]):
  - duyệt push nhánh ci/macos;
  - kết quả test bản v3 trên Mac (log build, swift test, số đếm ảnh);
  - email hỗ trợ + nơi đăng chính sách quyền riêng tư (StoreConfig.swift:10-13 vẫn là example.com);
  - khoảng 250 ảnh thật cho 04_Do_luong/_anh_that/; người gán nhãn; iPhone thử; Apple Developer; rà bản dịch vi.
