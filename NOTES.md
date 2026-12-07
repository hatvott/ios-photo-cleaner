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

Cập nhật 07/12/2026 (cuối phiên, Telegram).
- Mã iOS ~7.000 dòng Swift. Repo riêng tư hatvott/ios-photo-cleaner: main = 69ce311; ci/macos = bản rà mã 07/12 (CI xanh run 47850134641).
- CHỜ DUYỆT: fast-forward main lên ci/macos — `git -c credential.interactive=never push origin ci/macos:main` (hook chặn push main; dòng chờ trong [[TASKS]]). Duyệt xong thì chạy đúng lệnh đó, sửa dòng TASKS thành [x].
- Quy ước: TỰ push mọi nhánh không hỏi (trừ main bị hook chặn → ghi CAN_DUYET; --force, repo mới/công khai, phát hành vẫn hỏi) — [[QUYET_DINH]], CLAUDE.md.
- GitHub API: gh CLI chỉ có hatvosp (404 với repo này); lấy token bằng `git credential fill` (username=hatvott), không ghi token ra file. Artifact CI tải về output/2026-12/ci_<run>/ (không vào git).
- CI ~10–20 phút macOS/lần, hệ số 10 vào hạn mức Free 2.000 phút/tháng; 07/12/2026 đã chạy ~10 lần. Commit chỉ sửa .md không chạy CI (paths-ignore).
- XONG 07/12/2026 lỗi Trùng 0/Giống 0 (commit 516eb30..9b2bb2f): run 47841789624 Simulator Trùng 96 nhóm, Giống 37, Mờ 32, 28 test + UI test đạt, quét 30 giây.
  - Lỗi 1: ngưỡng 0,4/0,8 theo thang chuẩn hóa nhưng computeDistance Revision1 thang khác. Giờ FeaturePrintService tự chuẩn hóa vector, khoảng cách Euclid thang 0–2; Revision2 khi iOS 17+ và qua bước thử (revisionWorks), không thì Revision1.
  - Lỗi 2: Vision trên Simulator không phân biệt ảnh (Revision2 trả vector hằng, "fopen failed for data file"; Revision1 ảnh nén lại cách gốc 0,12 = ảnh khác hẳn). Kết quả chấm 351.000 cặp: [[ket_qua_featureprint_simulator_20261207]].
  - FeaturePrintService.isUsable kiểm bằng ảnh tự vẽ (cùng cảnh lệch sáng phải < nửa cảnh khác); sai → DetectionService chỉ dùng pHash: trùng Hamming ≤ 6, giống ≤ 15 trong cửa sổ 120 giây, không so xoay, KHÔNG tự tick (số đo Python bộ tổng hợp: trùng P 0,988 / R 0,854).
  - 96 nhóm > 45 bộ trùng thật: chế độ pHash không so xoay/cắt 10%, gộp ảnh mờ nhẹ, ảnh liên tiếp [suy luận, chưa đếm từng nhóm].
- Công cụ chẩn đoán (chỉ bản DEBUG, khi có -smokeAutoScan): log "SMOKE nhom ..." (ứng viên, phân bố khoảng cách, số nhóm, chế độ); SmokePairDump ghi smoke_pairs.csv mọi cặp (chỉ khi dùng feature print); ci/smoke_sim.sh chép ra artifact smoke/ cùng manifest.csv. Chấm: `python -I 04_Do_luong/cham_cap_featureprint.py smoke_pairs.csv.gz manifest.csv`.
- Bộ ảnh CI có ngày chụp EXIF (ci/gan_ngay_exif.py, piexif): mỗi cảnh cách 10 phút, cùng cụm/biến thể cách 2 giây. Simulator có sẵn 6 ảnh mẫu năm cũ (861 = 855 + 6).
- File test mới: 03_iOS/PhotoCleanerTests/FeaturePrintDistanceTests.swift (in SMOKE_FP vào xcodebuild-test.log; Simulator mà Vision hỏng thì XCTSkip).
- XONG 07/12/2026 rà toàn bộ mã: sửa 43 lỗi (10 nghiêm trọng), CI run 47850134641 xanh, 0 nhóm lẫn nhãn; luật chọn ảnh giữ mới = yêu thích → độ phân giải → bậc nét log2 → dung lượng → mới hơn. Tổng hợp + việc còn mở: output/2026-12/ra_soat_ma_20261207/00_Tong_hop.md. Smoke CI ghi smoke_groups.txt (danh sách nhóm) để chấm theo manifest.
- Việc kế tiếp: (1) chờ duyệt main (ci/macos đã qua 69ce311); (2) đo Revision2 trên iPhone thật để chốt ngưỡng 0,4/0,8 (đang giả định) — cần cách cài app.
- CHỜ NGƯỜI DÙNG: chọn cách cài lên iPhone thật (TASKS): A Sideloadly + IPA chưa ký từ CI (miễn phí, 7 ngày), B Apple Developer ~99 USD/năm + TestFlight, C Mac + Xcode. Gợi ý A trước, B khi phát hành. Các câu chờ khác (thiết bị thử, người gán nhãn, bộ ảnh thật, tài khoản Apple, email hỗ trợ) xem [[TASKS]].
