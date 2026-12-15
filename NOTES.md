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
(cập nhật 14/12/2026 0h15, phiên opus)
- Đang làm dở: tăng tốc quét (chủ máy báo 13/12: quét 9.000 ảnh vẫn hơi lâu). Đã làm commit e1ec8d7 (không đổi thuật toán, algorithmVersion giữ 2, không phải quét lại): ScanCoordinator.analyzeChunk chạy nối đuôi trong lượt 128 id, ghi + báo tiến độ mỗi 16 ảnh; PhotoLibraryService.fetchAssetRefs fetch PHAsset theo lô (cả FeaturePrintService.prepare); song song = số nhân trong 2–6 (máy .fair còn 2). Đo đạc thêm dòng "Mỗi ảnh: chờ ảnh … ms, tính … ms · song song · feature print mới".
- 15/12: thêm hiện sớm Chụp màn hình/Video lớn khi đang quét (commit 720ac59, CI xanh 49565909599); Thẻ nhắc Đã xóa gần đây (RecentlyDeletedTracker) đã có; IPA mới hiện hành: output/2026-12/ipa_49581193355 (trước đó ipa_49569111658/PhotoCleaner_debug_unsigned_ipa/PhotoCleaner_debug_unsigned.ipa (thay IPA 49137379154 bên dưới).
- CI test run 49137346206 xanh (gồm UI test quét). IPA hiện hành: output/2026-12/ipa_49137379154/PhotoCleaner_debug_unsigned_ipa/PhotoCleaner_debug_unsigned.ipa (đã gửi Telegram). Nhánh ci/macos đã push tới edda58d.
- Chờ người dùng: cài IPA mới, Xóa chỉ mục và quét lại 9.000 ảnh, gửi ảnh mục Cài đặt > Đo đạc. Đọc số rồi chọn bước tiếp ([[TASKS]] mục "Quét nhanh hơn"): chờ ảnh > 20 ms/ảnh thì giảm thumbnail 512 → 256–300 (tăng algorithmVersion, quét lại 1 lần, hiệu chuẩn lại ngưỡng mờ); feature print mới nhiều thì tạo feature print ngay trong pha quét; ≥ 40 ảnh/giây thì giữ. Việc mở không cần số đo: hiện Chụp màn hình/Video lớn ngay sau bước liệt kê.
- Lỗi quyền ảnh iOS 26.0: ĐÃ HẾT sau khi chủ máy khởi động lại iPhone (13/12). Nguyên nhân [suy luận]: tccd của máy kẹt sau nhiều lần cài/ký lại; mã app không lỗi. Gặp lại thì khởi động lại máy trước khi sửa mã; script 04_Do_luong/bat_log_quyen_anh.sh giữ để chẩn đoán nếu tái diễn. TASKS đã đánh [x].
- Số đo iPhone thật cũ (13/12 12:03, trước bản gom nhóm nền): gom nhóm 24 giây (chất lượng 23, feature print 1). Chưa có tốc độ quét ảnh/giây trên iPhone.
- Git/CI: git credential fill bị chặn hỏi mật khẩu → lấy token bằng `git credential-manager get` (PowerShell, đầu vào protocol/host/username=hatvott), push qua `git -c credential.helper= -c "http.extraHeader=Authorization: Basic <base64 hatvott:token>" push origin ci/macos`; GH_TOKEN cùng token cho gh (gh mặc định đăng nhập hatvosp, không đổi). Chạy: gh workflow run ios --repo hatvott/ios-photo-cleaner --ref ci/macos -f ipa=true|shots=true|release=true (không tham số = test, trùng với lần push → đừng chạy thừa). Tải IPA: gh run download <run> -n PhotoCleaner_debug_unsigned_ipa -D output/2026-12/ipa_<run>/PhotoCleaner_debug_unsigned_ipa.
- Quy ước: git hatvott, push ci/macos tự làm; main chỉ fast-forward khi CI đạt và người dùng duyệt (hook chặn `git push origin ci/macos:main`). Windows không build được, khẳng định build ghi "cần CI". Bối cảnh VHS (cá nhân). IPA debug build đã bật -O (không phải nguyên nhân chậm).
- Quyết định: không thuê bao; Premium com.hatvott.photocleaner.unlock 19,99$, ủng hộ ...support{2,3,5,10,20}; Giống tích sẵn (13/12); chỉ en+vi, không nút đổi ngôn ngữ trong app. Chính sách quyền riêng tư hiện hành: 02_Bao_cao/Chinh_sach_quyen_rieng_tu_v2.md (dự thảo, còn [[LIEN_HE]]).
- Việc chờ khác: duyệt merge main; Apple Developer, email hỗ trợ + URL chính sách; gán nhãn bộ ảnh thật; "Dung lượng app" hoãn (chờ chủ máy báo); PA_20261213_0127 (tải thumbnail màn nhóm) chưa duyệt; tự cuộn khi kéo sát mép; soát màn chờ (ảnh màn quét iPhone thật).
