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
- Mã iOS (~6.800 dòng Swift) đã build qua CI macOS: run 47718609609 trên ci/macos và run 47783591065 trên main đều xanh; 76 test đạt (51 lõi PhotoCleanerCore + 25 app trên Simulator iPhone 16). Lần 1 lỗi AppViewModel.swift:212 thiếu `import PhotosUI`, sửa ở 6a524a1. Chưa chạy trên iPhone thật; hiệu năng và quét ảnh thật ghi "cần kiểm trên thiết bị".
- Git: repo riêng tư github.com/hatvott/ios-photo-cleaner. gh CLI chỉ đăng nhập hatvosp, nên gọi API bằng token lấy từ `git credential fill` (username=hatvott), không ghi token ra file. main = a6ef8dd (fast-forward từ ci/macos, đã duyệt). Hook chặn push: push nào cũng phải xin CAN_DUYET từng lần và chạy lệnh push RIÊNG, không ghép với lệnh khác.
- CI tốn khoảng 2 phút macOS mỗi lần (repo riêng tư tính hệ số 10, hạn mức Free 2.000 phút/tháng). Không gắn thẻ thì hết hạn mức chỉ dừng, không trừ tiền; người dùng nên tự kiểm ở Settings > Billing.
- XONG 07/12/2026, M0-b-sim (cách thay tạm khi chưa có Mac): chạy app trên Simulator trong CI.
  - Dùng ci/smoke_sim.sh: tạo ảnh tổng hợp bằng 04_Do_luong/tao_bo_tong_hop.py (855 file), nạp bằng simctl addmedia, cấp quyền ảnh, mở app với cờ DEBUG `-smokeAutoScan` (DashboardView.task, quét ngay lần đầu), chụp 3 màn hình, đếm dòng bảng assets trong index.sqlite so với số file.
  - Lần 1 (run 47795932071, xanh): app mở được, không crash, nhưng dừng ở màn chào vì `simctl privacy grant photos` không có tác dụng; chỉ mục 0 dòng. Ảnh chụp app thật đầu tiên: output/2026-12/ci_smoke_47795932071/smoke/.
  - Lần 2 (run 47797473386): simctl/TCC.db không cấp được quyền ảnh trên iOS 26.2. Lần 3-4: UI test SmokeUITests bấm "Allow Full Access" được. Lần 4 (run 47827358057, daaeed3) ĐẠT: quét 861/861, nhóm xong sau 231s; Dashboard mờ 32 ảnh, nhưng Trùng 0, Giống 0 → việc mới trong TASKS. Ảnh: output/2026-12/ci_smoke_47827358057/smoke/.
  - Nếu cách 2 vẫn không được: cách 3 là thêm target UI test (XCUITest) bấm Continue và nút Cho phép của hộp thoại quyền.
  - Đạt khi số dòng assets bằng số file nạp vào và có ảnh chụp Dashboard sau khi quét. Xong thì xin duyệt fast-forward ci/macos vào main.
- Commit cục bộ chưa đẩy, sẽ đi cùng lần push tới: 3027aa4, acf5485, e74dba1 (TASKS/NOTES); 9b3f225 đã đẩy.
- Tên app: tra iTunes Search API (US, VN) ngày 07/12/2026, không có app tên "ECleanup"; tên gần là "Cleanup AI - Phone Cleaner" (Maxima Apps). Bước giữ tên trong App Store Connect cần tài khoản Apple Developer.
- Quyết định và quy ước còn hiệu lực ([[QUYET_DINH]]):
  - viết đủ mã trên Windows rồi test Mac một lần;
  - CI chạy trên repo riêng tư hatvott;
  - miễn phí 50 ảnh/ngày, mua một lần để mở khóa (com.hatvott.photocleaner.unlock), không quảng cáo;
  - tên hiển thị "ECleanup AI"; key chuỗi tiếng Anh, có bản vi.
- Bản hiện hành:
  - Mã: repo hatvott/ios-photo-cleaner (main a6ef8dd, ci/macos đã push, xem git log). Workflow: .github/workflows/ios.yml.
  - Log CI: output/2026-12/ci_log_47718259587/, ci_log_47718609609/, ci_smoke_47795932071/ (output/ không vào git).
  - Tài liệu: [[Huong_dan_build_tren_Mac_20261206]], [[Checklist_thu_tren_Mac_v1]], 03_iOS/README.md (TODO(Mac)), [[Chinh_sach_quyen_rieng_tu_v1]] (dự thảo).
  - Công cụ đo: 04_Do_luong.
- Đang chờ người dùng (chi tiết trong [[TASKS]]):
  - duyệt push c308e19;
  - kết quả test trên Mac/iPhone;
  - iPhone dùng để thử;
  - email hỗ trợ và nơi đăng chính sách quyền riêng tư (StoreConfig.swift vẫn là example.com);
  - khoảng 250 ảnh thật và người gán nhãn;
  - tài khoản Apple Developer;
  - rà bản dịch vi.
