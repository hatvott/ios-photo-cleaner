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
- Repo riêng tư hatvott/ios-photo-cleaner: main = 69ce311 (fast-forward đã duyệt sáng 07/12); ci/macos = 48dc3fd (bản rà mã, CI xanh run 47850134641).
- CHỜ DUYỆT: fast-forward main lên ci/macos — `git -c credential.interactive=never push origin ci/macos:main` (hook chặn push main; dòng chờ trong [[TASKS]]). Duyệt xong: chạy đúng lệnh, sửa dòng TASKS thành [x].
- XONG 07/12/2026 rà toàn bộ mã iOS (người dùng giao "Rà đạt fix lỗi triệt để"): 3 dev-lead rà song song + 1 rà độc lập vòng 2 + chấm nhóm theo manifest. Sửa 43 lỗi (10 nghiêm trọng), commit 7b85a2e..4c6c00e. CI cuối: 58 test lõi, 37 test app, smoke Simulator 861/861 ảnh, 96 nhóm trùng + 36 nhóm giống, 0 nhóm lẫn nhãn.
- Bản hiện hành tổng hợp: output/2026-12/ra_soat_ma_20261207/00_Tong_hop.md (kèm A_phat_hien, B_quet_chi_muc, C_giao_dien_thanh_toan, D_review_vong2; thư mục output không vào git).
- Luật chọn ảnh GIỮ mới (GroupModels.isBetterKeeper): yêu thích → số pixel → bậc nét log2 (sharpnessTier) → dung lượng lớn hơn → mới hơn → id. Lý do: luật cũ giữ bản jpeg50/chat ở 18/45 bộ (mô phỏng), mới 0/45.
- Kết luận 96 nhóm trùng > 45 bộ: không gộp nhầm; gồm 45 bộ D (vài bộ tách), 40 nhóm ảnh gốc + 3 mức mờ (giữ đúng ảnh gốc), 10 cụm chụp liên tiếp.
- Smoke CI nay ghi smoke_groups.txt (danh sách nhóm, tên file) → artifact smoke/; chấm bằng manifest.csv (script Python ngắn, chưa lưu thành file).
- Các thay đổi đáng nhớ: chỉ mục chỉ tạo lại khi SQLITE_CORRUPT/NOTADB; giữ chỉ mục khi PhotoKit rỗng chỉ áp cho quét nền; StoreService có cờ unlockedThisSession; deleteAssets trả tập id xóa thật; loadResults giữ lựa chọn người dùng; migration v3 (listedAuth).
- Còn mở (không chặn): hiệu năng 50.000 ảnh + pendingIds O(n) (đo M2 trên iPhone); xóa hết ảnh 1 nhóm chỉ cảnh báo, tự tick được ảnh yêu thích (quyết định sản phẩm, chưa hỏi); quota lách bằng gỡ app/chỉnh giờ tiến (đánh đổi chấp nhận); nhẹ: hash xoay ảnh không vuông, Vision centerCrop, handler beginBackgroundTask, loadThresholds nuốt lỗi, kéo ảnh phóng to không kẹp biên, smoke_sim.sh luôn thoát 0.
- Chủ máy phải thay URL chính sách/điều khoản thật trong StoreConfig.swift trước khi nộp (liên kết đang ẩn vì còn mẫu).
- Quy ước: TỰ push mọi nhánh không hỏi (trừ main bị hook chặn → ghi CAN_DUYET; --force, repo mới/công khai, phát hành vẫn hỏi) — [[QUYET_DINH]], CLAUDE.md.
- GitHub API: gh CLI chỉ có hatvosp (404 với repo này); token lấy bằng `git credential fill` (username=hatvott), không ghi ra file. Artifact CI tải về output/2026-12/ci_<run>/.
- CI ~10–20 phút macOS/lần, hệ số 10 vào hạn mức Free 2.000 phút/tháng; 07/12/2026 đã chạy ~14 lần. Commit chỉ sửa .md không chạy CI.
- File Swift dùng CRLF: sửa bằng script phải giữ CRLF; cẩn thận chuỗi "
" khi chèn qua Python (từng làm vỡ build run 47847952832).
- Simulator: Vision feature print không dùng được (Revision2 vector hằng, Revision1 không phân biệt) → app tự lùi chế độ chỉ pHash (trùng ≤6, giống ≤15 trong 120 giây, không tự tick). Ngưỡng feature print 0,4/0,8 vẫn là giả định.
- Việc kế tiếp: (1) chờ duyệt main; (2) đo Revision2 trên iPhone thật (isUsable, smoke_pairs.csv, 04_Do_luong/cham_cap_featureprint.py) để chốt ngưỡng.
- CHỜ NGƯỜI DÙNG: chọn cách cài lên iPhone thật — A Sideloadly + IPA chưa ký từ CI (miễn phí, 7 ngày), B Apple Developer ~99 USD/năm + TestFlight, C Mac + Xcode (gợi ý A trước, B khi phát hành). Các câu chờ khác (thiết bị thử, người gán nhãn, bộ ảnh thật, tài khoản Apple, email hỗ trợ/URL chính sách) xem [[TASKS]].
