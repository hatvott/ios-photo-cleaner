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
(cập nhật 13/12/2026)
- 13/12/2026 cuối: Giống tích sẵn + chọn kéo (nhấn giữ 0,25s rồi kéo, chưa tự cuộn mép); CI run 49010872508 xanh; IPA mới output/2026-12/ipa_49012605964/. Chưa thử trên iPhone. main vẫn chậm ci/macos.
- Vừa xong: kế hoạch đổi mô hình kinh doanh (xóa cơ bản miễn phí, ủng hộ 2/3/5/10/20$, Premium 19,99$ trọn đời) đủ M1–M4; Premium khóa: vuốt, lịch sử, nhắc dọn, chấm chất lượng chọn ảnh giữ (DetectionService.qualityEnabled), "Chọn tất cả/trừ ảnh Giữ" (giả định đó là "xóa hàng loạt một chạm"). Shots run 48994556880 soát đạt.
- Vừa sửa theo báo lỗi: "Select suggested" không chọn gì ở Giống/Chụp màn hình/Video lớn vì thresholds.json autoSelect=false (theo thiết kế an toàn) → nút mờ + dòng giải thích; "Scan again" chạy nhanh vì chỉ quét ảnh mới → hiện "Đã cập nhật". Chưa thử trên iPhone.
- Việc chờ người dùng:
  1. Duyệt merge main: hook chặn `git push origin ci/macos:main` dù đã /duyet; cần duyệt lại hoặc nhờ Claude Code trên máy chạy lệnh đó (CAN_DUYET đã ghi).
  2. Giống/Chụp màn hình có muốn tự tick sẵn không (đề xuất: Giống không, Chụp màn hình có thể). Cần quyết rồi đổi thresholds.json.
  3. Cài IPA 49004342640 bằng Sideloadly, gửi dòng số đo (Cài đặt > Đo đạc), ảnh màn quét, xác nhận lỗi Mờ có còn không.
  4. Khác: Apple Developer, email hỗ trợ + URL chính sách, gán nhãn bộ ảnh thật, ảnh mẫu ngưỡng feature print trên iPhone thật.
- Việc mở chờ số đo iPhone: M-C hiện kết quả sớm theo lô, đo feature print; M-D soát màn chờ (mẹo xoay) bằng ảnh thật.
- Quy ước: git hatvott, push ci/macos tự làm, lấy token từ git credential (gh mặc định hatvosp; dùng GH_TOKEN); main chỉ fast-forward khi CI đạt và người dùng duyệt; chạy job: gh workflow run ios.yml --ref ci/macos -f ipa=true|shots=true|release=true; Windows không build được, khẳng định build ghi "cần CI".
- Quyết định: không thuê bao; không dùng khóa KVC "fileSize" của PHAssetResource; product id Premium com.hatvott.photocleaner.unlock, ủng hộ ...support{2,3,5,10,20}. Chính sách quyền riêng tư hiện hành: 02_Bao_cao/Chinh_sach_quyen_rieng_tu_v2.md (dự thảo, còn [[LIEN_HE]]).
- 13/12/2026: cache điểm chất lượng (migration v4) cho bước nhóm; CI run 49067004471 xanh; IPA mới output/2026-12/ipa_49069082200/ (chưa thử trên iPhone). gh trên máy đang đăng nhập hatvosp: chạy workflow bằng GH_TOKEN lấy từ git credential của hatvott.
