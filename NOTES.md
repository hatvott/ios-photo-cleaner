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
(cập nhật 13/12/2026, cuối ngày)
- IPA mới (gom nhóm nền + Đo đạc đa ngôn ngữ): output/2026-12/ipa_49072054270/ (run 49072054270).
- Vừa xong: cache điểm chất lượng mặt/mắt (bảng quality, migration v4, IndexStore.cachedQuality/saveQuality, QualityService song song 2 luồng; 4 luồng làm UI test CI quá giờ). Dòng "chất lượng: N giây" trong Cài đặt > Đo đạc. Bỏ 2 bước: cache feature print ảnh xoay, lưu sẵn kết quả nhóm (chờ số đo iPhone). CI run 49067004471 xanh; IPA mới output/2026-12/ipa_49069082200/PhotoCleaner_debug_unsigned_ipa/ (đã gửi, chưa thử trên iPhone). Trước đó: Giống tích sẵn, chọn kéo (chưa tự cuộn mép), IPA 49012605964.
- Số đo iPhone thật (ảnh 13/12 12:03, bản có cache nhưng có thể là lần đầu): Gom nhóm 24 giây, trong đó chất lượng 23 giây, feature print 1 giây. Chưa biết lần mở thứ hai nhanh hơn không.
- Đang chờ người dùng chọn (PA vừa trình, chưa duyệt, ghi ở docs/phuong_an/):
  1. Gom nhóm chậm: đề xuất hiện nhóm ngay bằng luật giữ ảnh cơ bản, chấm mặt/mắt nền rồi đổi ảnh giữ sau (mục tiêu 1–2 giây, chưa đo).
  2. Đa ngôn ngữ: Localizable.xcstrings đã có đủ 247 chuỗi en+vi; iPhone người dùng đặt tiếng Anh nên giao diện hiện Anh, riêng mục Đo đạc là chữ Việt cố định (DebugMeasureSection.swift) nên lệch. Đề xuất đưa vào bảng chuỗi, rà chuỗi cứng trong mã. Hỏi: chỉ en+vi hay thêm ngôn ngữ nào; có cần nút đổi ngôn ngữ trong app không (đề xuất không, iOS có sẵn).
- Việc chờ khác: duyệt merge main (hook chặn `git push origin ci/macos:main`, cần duyệt lại hoặc nhờ Claude Code trên máy); cài IPA, gửi dòng số đo và ảnh màn quét; Apple Developer, email hỗ trợ + URL chính sách, gán nhãn bộ ảnh thật, ảnh mẫu ngưỡng feature print.
- Việc mở chờ số đo iPhone: hiện kết quả sớm theo lô, tăng tốc prepare, tự cuộn khi kéo sát mép, tối ưu tải thumbnail (PA_20261213_0127 chưa làm), soát màn chờ (mẹo xoay).
- 13/12 tối: hộp thoại quyền ảnh không hiện trên iPhone iOS 26.0. Info.plist IPA giống hệt bản chạy được → lỗi ở máy/lần ký (Sideloadly đổi Apple ID lúc 17:48). Đang chờ cắm iPhone để bắt nhật ký tccd (04_Do_luong/bat_log_quyen_anh.sh). Xem [[TASKS]].
- Quy ước: git hatvott, push ci/macos tự làm. gh mặc định đăng nhập hatvosp: chạy workflow bằng GH_TOKEN lấy từ git credential của hatvott (không đổi đăng nhập gh); gh workflow run ios --ref ci/macos -f ipa=true|shots=true|release=true. main chỉ fast-forward khi CI đạt và người dùng duyệt. Windows không build được, khẳng định build ghi "cần CI". Bối cảnh VHS (cá nhân).
- Quyết định: không thuê bao; không dùng khóa KVC "fileSize" của PHAssetResource; product id Premium com.hatvott.photocleaner.unlock, ủng hộ ...support{2,3,5,10,20}; Giống tích sẵn (13/12). Chính sách quyền riêng tư hiện hành: 02_Bao_cao/Chinh_sach_quyen_rieng_tu_v2.md (dự thảo, còn [[LIEN_HE]]).
