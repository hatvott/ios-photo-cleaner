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
(cập nhật 12/12/2026)
- Đang làm: kế hoạch "Đổi mô hình kinh doanh" (PA_20261212_1941) trong TASKS.md. M1 (bỏ hạn mức 50 ảnh/ngày, PromptState), M2 (5 gói ủng hộ 2/3/5/10/20$, SupportView, đánh giá sau lần xóa 1, mời ủng hộ sau lần xóa 2) và phần lớn M3 (Premium 19,99$ trọn đời) đã viết mã; CI test run 48976301728 xanh.
- Đang chờ: job `shots` run 48994556880 (bấm tay: gh workflow run ios.yml --ref ci/macos -f shots=true, ~40 phút). Hai lần trước đỏ: 48986657589 (ca vuốt bị khóa Premium, đã thêm cờ DEBUG -smokePremium) và 48990242714 (video thử 720p bị bỏ qua vì M-B ước tính video <10 MB, đã đổi ci/shots.sh sang video 4K). Xong thì soát ảnh output/2026-12/shots_<run>/, rồi chạy job `ipa`, xuất IPA vào output/2026-12/, cập nhật NOTES, gửi người dùng.
- Còn mở M3: khóa Premium cho chấm chất lượng (QualityService/chooseKeeper) và "xóa hàng loạt một chạm" (chưa rõ là nút nào; vuốt, lịch sử, nhắc dọn đã khóa bằng PremiumGate xem mờ).
- Còn mở khác: M-C đo feature print, hiện kết quả sớm; M-D chụp soát màn chờ; M-E xuất IPA gửi đo.
- Quyết định: xóa cơ bản miễn phí không giới hạn; không thuê bao; ủng hộ tự nguyện (consumable); product id Premium giữ com.hatvott.photocleaner.unlock, ủng hộ com.hatvott.photocleaner.support{2,3,5,10,20}. Không dùng khóa KVC "fileSize" của PHAssetResource (rủi ro App Review).
- Quy ước: git hatvott, push ci/macos tự làm; lấy token gh từ git credential (gh mặc định đăng nhập hatvosp); main chỉ fast-forward khi CI đạt và người dùng /duyet; Windows không build được, mọi khẳng định build ghi "cần CI".
- Mã hiện hành: ci/macos (commit mới nhất sau 794d103 + sửa shots), 03_iOS/PhotoCleaner/Store/ (StoreConfig, StoreService, SupportView, PremiumGate, PaywallView). Chính sách quyền riêng tư hiện hành: 02_Bao_cao/Chinh_sach_quyen_rieng_tu_v2.md (dự thảo, còn [[LIEN_HE]]).
- Chờ người dùng: cài IPA 48833324751 bằng Sideloadly và gửi dòng số đo; Apple Developer, email hỗ trợ, URL chính sách; ảnh mẫu ngưỡng feature print trên iPhone thật; gán nhãn bộ ảnh thật.
