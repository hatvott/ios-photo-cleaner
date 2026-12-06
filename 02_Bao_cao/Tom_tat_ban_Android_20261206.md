# Bản Android chạy trên ngưỡng chưa đo; chưa có bộ ảnh có nhãn nào

| Ngày | Người lập | Trạng thái | Gửi |
|---|---|---|---|
| 06/12/2026 | Tech Lead DEV | Dự thảo | Chủ project |

## Tóm tắt

Bản Android v1.0.13 (`app/build.gradle.kts:80`) có 5 bộ phát hiện (trùng, giống, mờ, chụp màn hình, video lớn), một bộ "rác" rất hẹp, quét 4 pha tăng dần và mô hình quảng cáo cộng mua một lần. Thuật toán đơn giản; một số lỗi đã được kiểm trên máy thật Pixel 6a (BACKLOG, BUG-TRACKER). Điểm yếu lớn nhất là độ chính xác: không có ảnh nào gán nhãn để đo precision/recall, ngưỡng trùng (15/64 bit) và mờ (250) chọn theo cảm tính hoặc theo 85 ảnh của 1 máy. Bản iOS được phép tái sử dụng toàn bộ (mã của chủ project), nhưng Kotlin/TFLite không chạy trên iOS: dùng lại luồng, ngưỡng lịch sử, tài nguyên; viết lại bằng Swift, thay thuật toán lõi và đo trước khi chốt ngưỡng.

Quy ước nhãn: [đã kiểm: file:dòng] là điều tôi đọc trực tiếp trong mã; [suy luận] là kết luận từ mã, chưa chạy thử. Đường dẫn gốc: `01_Nguon/ECleanup-AI-Photo-Cleaner/app/src/main/java/com/dkgroup/aiphotocleaner/` (viết tắt `…/`).

## Từng tính năng: thuật toán, ngưỡng, điểm yếu

| Tính năng | Thuật toán và ngưỡng | file:dòng | Điểm yếu |
|---|---|---|---|
| Trùng, tầng 1 | Gom theo (dung lượng, rộng, cao), rồi lọc lại bằng pHash cùng ngưỡng; ảnh chưa có pHash bị loại | `…/data/repository/DetectionGrouper.kt:82-93` | Bản sao nén lại đổi dung lượng nên không vào tầng này |
| Trùng, tầng 2 | pHash 64 bit: ảnh về 128x128 RGB_565, rồi 32x32 xám, DCT lấy khối 8x8, so với median. Hamming <= 15 (23,4% bit). Union-find bắc cầu, so cặp O(n²) | `…/data/ml/PhotoAnalyzer.kt:25-27,40,62,92`; `…/data/ml/DuplicateDetector.kt:36,140-146`; `DetectionGrouper.kt:121` | Ngưỡng 15 đưa vào trong commit không có số đo; đã từng device-verify ở 10, ghi "vùng sai bắt đầu từ >12" (`.planning/BACKLOG.md`, mục DUP-01). Chú thích ghi <= 10 (`DuplicateDetector.kt:25`). Bắc cầu không giới hạn đường kính cụm: A≈B≈C có thể gộp 2 ảnh khác hẳn. Ảnh tối, phẳng, tài liệu dễ gộp nhầm. Ảnh bị bóp về hình vuông. Hệ số DC nằm trong 64 bit (`DuplicateDetector.kt:252-260`) nên còn khoảng 63 bit có ích [suy luận]. Ảnh giữ lại chọn theo dung lượng lớn nhất, không xét độ nét (`DetectionGrouper.kt:126-131`) |
| Giống / burst | Ứng viên: cùng thư mục và ảnh liền kề cách <= 120 s (`BURST_WINDOW_MS`), cộng cặp khác thư mục cũng <= 120 s. Xác nhận bằng embedding MobileNetV3 small, 224px, 1024 chiều, cosine >= 0,85. Cụm cắt lát 200 ảnh. Giữ ảnh có điểm nét cao nhất | `DetectionGrouper.kt:37,49,186-230,250-300,324,340-345`; `…/data/ml/SimilarPhotoDetector.kt:36-38,198-236` | Ảnh giống nhưng chụp cách >2 phút không bao giờ thành ứng viên (mất recall). Cắt lát theo thứ tự thời gian làm mất cặp nằm ở biên lát. Ngưỡng 0,85 chưa có số đo. Vector lưu Base64 khoảng 5,5 KB/ảnh trong cột Room (`SimilarPhotoDetector.kt:170-175`). Ghi chú "~4ms/ảnh trên Pixel 6" (dòng 26) không có benchmark trong repo [suy luận] |
| Mờ | Laplacian 3x3 trên ảnh xám 128x128, phương sai < 250. Hiệu chuẩn bằng 85 ảnh trên 1 máy Pixel 6a: 250 tách sạch 8 ảnh thấp nhất | `…/data/ml/BlurDetector.kt:37-38,64,104-133`; đường chạy thật ở `PhotoAnalyzer.kt:70-87`; `.planning/bugs/BUG-TRACKER.md:99-107` | Ngưỡng cố định, không chuẩn hóa theo nội dung (tường, trời, ảnh đêm, xóa phông dễ bị chấm thấp dù không mờ) hay độ phân giải/cảm biến/nén. Chọn ngưỡng để cắt khoảng 10% thấp nhất của 1 máy, không đối chiếu nhãn người. Ảnh bóp vuông và RGB_565 làm lệch điểm [suy luận]. Chú thích ghi <50 (`BlurDetector.kt:27`), mã là 250. Nhóm mờ không có ảnh giữ (`DetectionGrouper.kt:153`) |
| Chụp màn hình | Luật trên metadata: thư mục/bucket chứa "screenshot…", tên bắt đầu "screenshot/screen_shot/screencap/screen-shot", hoặc đúng 1 trong 11 cỡ màn hình (2 chiều) và MIME png/webp | `…/data/ml/ScreenshotDetector.kt:32-75,81-98` | Chú thích ">99% chính xác" (dòng 23) không có số đo. PNG/WebP đúng cỡ màn hình nhưng không phải screenshot bị gắn nhầm; screenshot đổi tên hoặc cắt thì lọt. Danh sách cỡ cứng, iPhone chỉ có 2 cỡ cũ (dòng 73-74) |
| Rác (junk) | Chỉ 2 thứ: dung lượng cache của chính app, và file APK còn sót (MIME apk hoặc tên `*.apk`, bỏ size <= 0) | `…/data/media/JunkScanner.kt:29-41,43-84` | Không có "ảnh rác" theo nội dung (tài liệu, meme, ảnh nháp). Brief marketing ghi "System Junk" rộng hơn thực tế. iOS không có APK hay cache ngoài sandbox nên mục này phải định nghĩa lại |
| Video lớn | Truy vấn MediaStore size >= ngưỡng, mặc định 50 MB, sàn 25 MB, sắp giảm dần | `…/data/media/VideoScanner.kt:26,42-44`; `…/data/preferences/UserPreferencesRepository.kt:110-118` | Chỉ theo dung lượng; không có video trùng hay video hỏng |
| Xóa | API 30+: `createTrashRequest` (thùng rác hệ thống) hoặc `createDeleteRequest` (xóa hẳn) qua hộp thoại hệ thống; API 26-29 xóa hẳn theo `_ID` | `…/data/repository/MediaDeleteStrategy.kt:19-20,47-49` | API 26-29 không hoàn tác. Tự tick mọi ảnh trừ 1 trong nhóm trùng, nên gộp nhầm thì mất nhiều ảnh cùng lúc (`.planning/BACKLOG.md` DUP-01) |
| Quét (4 pha) | A: mở phiên. B: duyệt MediaStore theo lô 64, `DATE_MODIFIED > mốc`, phân tích tối đa 8 luồng, ghi Room. C: đối soát ảnh đã xóa (chỉ quét đầy). D: dựng nhóm trên toàn bộ ảnh | `…/data/media/MediaStoreScanner.kt:29,112-120`; `…/data/repository/PhotoRepositoryImpl.kt:121,206,245,435` | Pha D nạp mọi dòng (kể cả cột embedding) vào RAM và chạy lại sau mỗi lần quét (`PhotoRepositoryImpl.kt:245`; `PhotoDao.kt:61-62`). Tầng 2 so cặp ở 50.000 ảnh là khoảng 1,25 tỷ cặp, mã còn dùng `List<Long?>` boxed (`DuplicateDetector.kt:114-117`) [suy luận]. Spec ước 10.000 ảnh khoảng 60 s sau tối ưu; chưa thấy số đo (`docs/superpowers/specs/2026-06-27-scan-io-optimization-design.md`, mục Goals) |
| Quét nền | Foreground service `dataSync` chạy khi người dùng bấm quét hoặc khi mở app mà lần quét trước >10 phút; app ẩn vẫn quét. Nhắc dọn bằng WorkManager thứ Bảy 9h, Chủ nhật 19h | `…/data/scan/ScanForegroundService.kt:31`; `app/src/main/AndroidManifest.xml:124`; `…/presentation/home/HomeViewModel.kt:77,172-185`; `…/data/notifications/CleanupReminderScheduler.kt:30-32` | Không quét khi app không chạy, chỉ nhắc. iOS không có foreground service tương đương nên cơ chế này phải thiết kế lại |
| Kiếm tiền | AdMob: banner (Home, Kết quả, Cài đặt), interstitial, app-open, rewarded; khoảng cách giữa quảng cáo toàn màn hình mặc định 90 s (Remote Config). Mua một lần "bỏ quảng cáo" (Play Billing, không thuê bao) | `…/data/ads/AdPlacement.kt:7-30`; `…/data/config/RemoteConfigManager.kt:21`; `…/data/billing/BillingManager.kt:65-70` | Không kiểm chữ ký giao dịch phía máy (`.planning/codebase/CONCERNS.md`, mục Security). `docs/business/ad-strategy/ad-placement-guide.md:11` còn ghi thuê bao, lệch với mã |

## Độ chính xác: chưa có thước đo

- Không có ảnh gán nhãn: `app/src/test/resources` chỉ có `robolectric.properties`, `.planning/codebase/TESTING.md:81` ghi "Fixtures: None exist" [đã kiểm].
- Test của 4 bộ phát hiện dùng dữ liệu tổng hợp: hash viết tay (`DuplicateDetectorTest.kt:221-256`), ảnh đặc và bàn cờ cho độ mờ (`PhotoAnalyzerTest.kt:67,75`), metadata giả cho chụp màn hình, vector giả cho độ giống. Test ghim hằng số đang chạy, không đo đúng/sai trên ảnh thật.
- Trạng thái test: 138 test xanh ngày 13/09/2026, sau một thời gian dài test không biên dịch được (`.planning/codebase/CONCERNS.md`, đầu file).
- `DuplicateDetector.computeHash` và `BlurDetector.computeBlurScore` không được gọi trong luồng quét; luồng quét dùng `PhotoAnalyzer` (`PhotoRepositoryImpl.kt:147`). Hai bản mã trùng nhau, chỉ dùng chung hằng số ngưỡng và `findDuplicateGroups` [đã kiểm bằng grep].
- Tài liệu lệch mã: `AGENTS.md:67` ghi ML Kit, mã dùng MediaPipe (`SimilarPhotoDetector.kt:9-12`); cột embedding ghi "comma-separated floats" (`PhotoEntity.kt:72`) nhưng thực tế Base64.

## Nguồn và trạng thái số

| Số / nội dung | Nguồn | Trạng thái |
|---|---|---|
| Ngưỡng, kích thước, thời gian, file:dòng | Mã nguồn tại `01_Nguon/ECleanup-AI-Photo-Cleaner`, đọc 06/12/2026 | Đã kiểm |
| Lịch sử ngưỡng trùng 10 / 5 / 10 / 12 / 15 | `.planning/BACKLOG.md` mục DUP-01 (trích lại từ git của repo Android, chưa chạy lại `git log`) | Tham chiếu |
| 85 ảnh Pixel 6a, p10 = 313,0 | `.planning/bugs/BUG-TRACKER.md:99-107` | Tham chiếu |
| 1,25 tỷ cặp ở 50.000 ảnh | n(n-1)/2, tự tính | Suy luận |
| Thời gian quét ước trong spec | `docs/superpowers/specs/2026-06-27-scan-io-optimization-design.md` | Giả định, chưa đo |
