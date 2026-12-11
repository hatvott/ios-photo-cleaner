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

Cập nhật 12/12/2026 (Telegram), trước khi đổi phiên.

Đang làm dở: [[PA_20261211_2337]] sửa lag/quét chậm (đã duyệt 11/12/2026, kế hoạch trong [[TASKS]]).
- M1 sửa mã XONG, commit 8bcc152, CHƯA build/test: lô 16 ảnh, bỏ nạp trước, thumbnail phân tích chờ tối đa 8 giây (chỉ có bản kém thì bỏ sau 2 giây), số đo ScanMetrics trong mục Đo đạc, job ipa bật -O (vẫn DEBUG), test ScanMetricsTests.
- M2 (CI test, ảnh máy ảo, IPA) và M3 (đo trên iPhone) đang chờ. Ảnh chỉ trên iCloud vẫn không được phân tích, chỉ đếm riêng.
- 12/12/2026: người dùng chuyển repo sang CÔNG KHAI nên CI chạy lại; sửa 1 lỗi build; test run 48830272266 xanh; IPA mới output/2026-12/ipa_48833324751/ (đã gửi); job shots run 48834007127 chạy lâu (>25 phút), chờ ảnh soát. Còn chờ: người dùng cài IPA và gửi dòng số đo.
- Khi CI mở lại: gh workflow run ios.yml -R hatvott/ios-photo-cleaner --ref ci/macos (test), -f shots=true, soát ảnh, -f ipa=true, tải IPA vào output/2026-12/ipa_<run>/, gửi người dùng.
- Cùng chờ build: tính năng M2 (340caac, lịch sử, nhắc dọn) và M3 (dbabd8f, hướng dẫn, giới thiệu) của [[PA_20261211_2000]]. M1 của phương án đó (video, vuốt chọn) đã đạt.

Câu hỏi chờ người dùng:
- Mở lại billing ở github.com/settings/billing của hatvott rồi nhắn "chạy lại" (gợi ý), hay công khai repo (lộ mã), hay build trên Mac.
- Quét tới 176 ảnh mất bao lâu; iPhone có bật "Tối ưu hóa dung lượng iPhone" không.
- Còn chờ khác: người gán nhãn, bộ ảnh thật, tài khoản Apple Developer, email hỗ trợ, URL chính sách.

Hiện trạng trên máy người dùng: IPA 48632723149, 176/2.428 ảnh, đứng "Preparing...", lag, máy còn 4,93/127,88 GB, giao diện tiếng Anh. Nguyên nhân mới đọc từ mã, chưa đo.

Bản hiện hành:
- Mã: 03_iOS/ nhánh ci/macos (đã push), repo riêng tư hatvott/ios-photo-cleaner.
- IPA mới nhất: output/2026-12/ipa_48632723149/ (chưa có tính năng M2–M3 và bản sửa lag). Cài theo [[Huong_dan_cai_iPhone_Sideloadly_20261207]].

Quy ước:
- Tự push mọi nhánh; --force, repo công khai, phát hành vẫn hỏi. Commit chỉ ghi chú thêm [skip ci]. Phút macOS hệ số 10.
- gh mặc định là hatvosp: lấy token hatvott bằng `git credential fill` (username=hatvott), đặt GH_TOKEN, không ghi ra file.
- Nhiều tệp CRLF: sửa bằng script phải giữ kiểu xuống dòng; viết script bằng công cụ Write nếu có gạch chéo.
- Ngưỡng feature print 0,4/0,8 là giả định.

