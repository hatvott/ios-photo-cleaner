# Phát hành App Store — rà soát và kế hoạch (22/12/2026)

Trạng thái: dự thảo, chỉ rà soát. Chưa tải lên, chưa push, chưa tạo tài khoản. Windows không build Xcode: mọi khẳng định build ghi "cần CI". Bối cảnh VHS (cá nhân), git hatvott. Nhãn: [đã kiểm: file:dòng] / [suy luận] / [đề xuất] / [tham chiếu] (từ trí nhớ hoặc nguồn ngoài, kiểm lại trước khi nộp).

## Kết luận

Chưa nộp được. Mã gần đủ, thiếu 3 nhóm: (1) tài khoản Apple Developer + ký + tải lên (chặn cứng, chỉ người dùng làm được); (2) 1 lỗi cơ học chắc chắn bị cảnh báo: khai thiếu required reason API `systemUptime`; (3) thứ pháp lý: URL chính sách, email hỗ trợ, tên pháp nhân. Ước tính từ lúc có tài khoản đến nộp duyệt: 3–5 ngày làm việc; tài khoản cá nhân thường mất 1–3 ngày xét duyệt [tham chiếu].

## 1. Hiện trạng so với yêu cầu App Store

| Hạng mục | Hiện trạng | Đánh giá |
|---|---|---|
| Bundle id | `com.hatvott.photocleaner` [đã kiểm: 03_iOS/project.yml:51]. Chưa đăng ký App ID. | Cần đăng ký (chờ tài khoản) |
| Phiên bản / build | 0.1.0 / 1 [đã kiểm: project.yml:23-24] | Đổi 1.0.0; build tăng mỗi lần tải |
| SDK tối thiểu | iOS 16.0 [đã kiểm: project.yml:9]; chỉ iPhone [project.yml:56] | Ổn, không cần ảnh iPad |
| Xcode / SDK build | CI `macos-15`, không ghim Xcode [đã kiểm: ios.yml:37]. Từ 28/04/2026 Apple đòi build bằng Xcode 26 + SDK 26 [tham chiếu: developer.apple.com/news/upcoming-requirements, truy cập 22/12/2026] | Cần kiểm `xcodebuild -version` trong log CI; nếu <26 thì ghim `xcode-select`. NOTES ghi Simulator iOS 26.2 nên khả năng đã đạt [suy luận] |
| Privacy manifest | Có `PrivacyInfo.xcprivacy`: không theo dõi, không thu dữ liệu, khai UserDefaults CA92.1 và DiskSpace 85F4.1 [đã kiểm: Resources/PrivacyInfo.xcprivacy:5-29] | **THIẾU**: mã dùng `ProcessInfo.systemUptime` ở ScanCoordinator.swift:186,356,368,427 và DetectionService.swift:205,242,292 — thuộc nhóm SystemBootTime, cần lý do 35F9.1 [tham chiếu] → bị cảnh báo ITMS-91053. Cần thêm khai. Kiểm thêm: GRDB 6.29 và SQLite có tự kèm manifest không (cần kiểm bản archive trên CI) [suy luận] |
| Mô tả quyền ảnh | `NSPhotoLibraryUsageDescription` en + vi, nói rõ xóa và không gửi đi [đã kiểm: project.yml:73, en.lproj/InfoPlist.strings:3] | Đạt. Xin quyền đọc/ghi vì có xóa |
| Quyền khác | Thông báo cục bộ (nhắc dọn, mặc định tắt) [đã kiểm: ReminderSection.swift:72]; `UIBackgroundModes: processing` + BGTask [project.yml:74-76] | Cần ghi chú review giải thích BGProcessingTask chỉ quét bù |
| Mã hóa xuất khẩu | `ITSAppUsesNonExemptEncryption: false` [đã kiểm: project.yml:70]; không thấy mã mật mã riêng, chỉ HTTPS của StoreKit | Đạt [suy luận] |
| App Privacy (nhãn) | Không có URLSession/SDK phân tích/quảng cáo trong mã app [đã kiểm: grep PhotoCleaner/*.swift, chỉ còn URL cấu hình ở StoreConfig.swift] | Đề xuất khai "Data Not Collected"; mua hàng do Apple xử lý |
| Offline / "không gửi ảnh" | Ảnh lấy với `isNetworkAccessAllowed = false` [đã kiểm: PhotoLibraryService.swift:203,398,456,507] | Mã nhất quán, **chưa kiểm lưu lượng mạng thật** nên chưa được ghi "Chỉ trên máy" ở store. Hệ quả: ảnh chỉ nằm iCloud không được quét — phải nói rõ ở mô tả/App Review notes |
| Premium / IAP | StoreKit 2; `unlock` non-consumable 19,99$ + 5 gói ủng hộ consumable 1,99/2,99/4,99/9,99/19,99$ [đã kiểm: Products.storekit:6,21,41-121; StoreConfig.swift:6-15]. Khôi phục: `AppStore.sync()` [StoreService.swift:200-206], nút ở Paywall:135 và Settings:80 | Có đủ nút khôi phục (3.1.1). Chưa có sản phẩm trên App Store Connect, giá tier thật chốt lúc tạo. Không thuê bao, nên không cần EULA/giá chu kỳ trên paywall, nhưng nên có link chính sách |
| Icon 1024 | `AppIcon-1024.png` có, lấy từ Android, "không kênh alpha" [đã kiểm: project.yml:53; file có trong AppIcon.appiconset] | Cần xác minh không alpha bằng công cụ trên CI (tôi chưa mở ảnh) |
| Xếp hạng tuổi | Chưa khai. Nội dung không nhạy cảm | Đề xuất 4+; điền bảng câu hỏi tuổi mới của Apple (bắt buộc từ đầu 2026) [tham chiếu] |
| Chính sách bảo mật | Bản `Chinh_sach_quyen_rieng_tu_v2.md` dự thảo, còn 2 chỗ `[[LIEN_HE]]` [đã kiểm: dòng 77, 147]. URL trong app vẫn `example.com/TODO-...`, link bị ẩn khi còn placeholder [đã kiểm: StoreConfig.swift:25-36] | **Chặn**: App Store Connect bắt buộc URL thật |
| Điều khoản | Dùng EULA chuẩn Apple được [tham chiếu]; URL riêng chưa có [StoreConfig.swift:27] | Đề xuất dùng EULA chuẩn, đỡ soạn |
| Hỗ trợ / Apple ID app | `supportEmail`, `appStoreID` đều rỗng [đã kiểm: StoreConfig.swift:42-43]; nút Đánh giá/Chia sẻ/Phản hồi đang ẩn | Điền sau khi có email và app id |
| Tên app | "ECleanup AI" [đã kiểm: project.yml:63]; tra iTunes Search 07/12/2026 chưa thấy trùng chính xác [đã kiểm: TASKS.md:63] | Giữ tên chỉ khi tạo app trong Connect; tên gần: "Cleanup AI..." |
| fastlane / metadata | Không có thư mục `fastlane/` trong project [đã kiểm: glob] | Phải dựng |
| Ký trên CI | ios.yml chỉ build `CODE_SIGNING_ALLOWED=NO`, xuất IPA chưa ký; job `release` đã có test lõi + kiểm không lọt mã DEBUG + smoke Release [đã kiểm: ios.yml:172-236] | Chưa có archive ký / tải lên |
| Mã Android tham chiếu | `com.dkgroup.aiphotocleaner` v1.0.13, có sẵn ASO (`.planning/store-listing/`), `docs/privacy-policy.html`, `terms.html` [đã kiểm: build.gradle.kts:76-80] | Tái dùng cấu trúc ASO và câu chữ tính năng; không chép "100% free, ads" (iOS có Premium + ủng hộ, không quảng cáo) |

## 2. Việc còn thiếu và nguy cơ bị từ chối

Thiếu để nộp:
1. Tài khoản Apple Developer (99 USD/năm [tham chiếu]). Cá nhân: tên người dùng hiện làm tên người bán, xét duyệt nhanh. Tổ chức: cần pháp nhân + số D-U-N-S, lâu hơn. CLAUDE.md ghi pháp nhân đầy đủ của VHS "chờ xác nhận" nên khuyên đăng ký cá nhân [đề xuất].
2. Hợp đồng ứng dụng trả phí + ngân hàng + thuế (Paid Apps Agreement) — bắt buộc để IAP hoạt động. Người dùng tự điền (dữ liệu nhạy cảm).
3. Ký: khuyến nghị App Store Connect API key (Issuer ID, Key ID, tệp .p8) làm GitHub secret + `xcodebuild archive -allowProvisioningUpdates -authenticationKey...` ký đám mây (Apple Distribution cloud-managed), tải bằng `fastlane pilot` hoặc `xcodebuild -exportArchive` (destination upload). Không lưu chứng chỉ trong repo. Phương án khác: fastlane match (cần repo mã hóa riêng, nặng hơn cho 1 app) [đề xuất]. Lưu ý repo hatvott đang công khai [QUYET_DINH: 12/12/2026]: chỉ để job ký chạy bằng `workflow_dispatch` trên nhánh ci/macos, không chạy trên pull request fork.
4. Job CI mới `appstore` (bấm tay): ghim Xcode 26, archive Release, ký, tải TestFlight. Phút macOS repo công khai miễn phí.
5. Metadata en + vi bằng fastlane `deliver` (tên ≤30, phụ đề ≤30, từ khóa ≤100, mô tả ≤4000, ghi chú phát hành, URL hỗ trợ/marketing/chính sách) [tham chiếu giới hạn]. Nội dung ASO: gọi `nv:brand-aso` (lấy khung từ Android).
6. Ảnh chụp màn hình: job `shots` đã chụp 16 Pro Max (1320x2868 = cỡ 6.9") [suy luận về cỡ; kiểm số điểm ảnh khi xuất]. Cần ảnh thật tiếng Việt và Anh, có dữ liệu ảnh mẫu không chứa người thật. Không cần iPad.
7. Tài khoản thử cho App Review: không cần đăng nhập; ghi chú review kèm cách có kết quả (cần thư viện có ảnh trùng), vì reviewer có thể dùng máy ít ảnh.
8. Sản phẩm IAP trên Connect (6 sản phẩm, mỗi cái có ảnh chụp màn hình review + mô tả).

Nguy cơ từ chối:
- 3.1.1 IAP: premium "xem mờ" + khóa nút là ổn nếu khôi phục hoạt động và mô tả đúng. Rủi ro: gói ủng hộ 1,99–19,99$ không mở gì — Apple cho phép "tip" [tham chiếu 3.1.1], nhưng phải nói rõ không mở khóa tính năng; màn ủng hộ tự bật sau lần xóa thứ 2 có nút "Để sau" [đã kiểm: NOTES.md:51, TASKS.md:163]. Mức: trung bình [suy luận].
- 5.1.1 Dữ liệu/quyền: thiếu URL chính sách hoặc nhãn privacy không khớp mã → từ chối chắc chắn; cần khớp "Data Not Collected" với chính sách.
- 5.1.1(ii)/xin quyền: lời xin quyền đã rõ; luồng "Limited Access" có (LimitedAccessCard). Thấp.
- 4.2 chức năng tối thiểu: app có 5 bộ phát hiện, xóa, lịch sử, vuốt — thấp.
- 2.5.1 API không công bố: nút "Mở Ảnh" dùng `photos-redirect://` [đã kiểm: DashboardView.swift:591], scheme không có tài liệu, chưa kiểm trên máy thật [NOTES.md:47]. Đề xuất bỏ nút ở bản 1.0, giữ hướng dẫn chữ [đề xuất].
- 2.1 hoàn thiện: bản nộp phải là Release, không DEBUG/Đo đạc (job `release` đã kiểm không lọt). Chưa thử trên iPhone thật (nhiều việc đo bị hủy vì không phản hồi) — nguy cơ crash không phát hiện được trên Simulator; cần ít nhất 1 vòng TestFlight trên máy thật.
- Xóa ảnh: dùng hộp thoại hệ thống và Đã xóa gần đây, mặc định có tích sẵn nhóm Giống [đã kiểm: TASKS.md:171-173]. Rủi ro người dùng xóa nhầm → đánh giá xấu hơn là bị từ chối; nên mặc định không tick ở vùng biên, giữ như hiện tại.
- 2.3 thông tin sai lệch: không hứa "AI tạo sinh"; nói "phân tích trên máy bằng Vision". Không nêu tên đối thủ, không "số 1".
- 5.1.2 / pháp lý Việt: chính sách phải nêu bên kiểm soát dữ liệu VHS; rà `nv:vn-law-check` (NĐ 356/2025) [tham chiếu]. Phân phối ở EU yêu cầu khai "trader" (hiện tên, địa chỉ, điện thoại công khai) — cá nhân cân nhắc tắt EU ở bản đầu [tham chiếu, cần chọn, mục 4].

## 3. Quy trình từ hôm nay đến nộp duyệt

| Bước | Ai | Việc | Thời gian |
|---|---|---|---|
| 0 | Người dùng | Chọn mục 4 (tài khoản, EU, tên, email, nơi đăng chính sách) | 10 phút |
| 1 | Người dùng | Đăng ký Apple Developer cá nhân (Apple ID bật 2FA, giấy tờ), trả 99$ | 15 phút + chờ 1–3 ngày |
| 1b | Agent (song song, không cần tài khoản) | Thêm khai SystemBootTime 35F9.1 vào PrivacyInfo; đổi version 1.0.0; bỏ/ẩn nút photos-redirect; đọc log CI lấy phiên bản Xcode; soạn ghi chú review; dựng `fastlane/` (Appfile, Deliverfile, metadata en/vi, release notes); gọi `nv:brand-aso` + `nv:vn-law-check` + `nv:kiem-duyet`; chốt chính sách v3 | 1 ngày |
| 2 | Người dùng | Cung cấp email hỗ trợ; duyệt đăng chính sách (GitHub Pages hatvott từ thư mục docs của repo, cần bạn duyệt vì thành nội dung công khai) | 30 phút |
| 3 | Agent | Thay URL thật trong StoreConfig/AboutConfig, push ci/macos (tự làm), CI test xanh | 0,5 ngày (CI ~15 phút/lần) |
| 4 | Người dùng | Trong App Store Connect: đăng ký App ID `com.hatvott.photocleaner`, tạo app, giữ tên, tạo API key (quyền App Manager), đặt 3 giá trị làm GitHub secret trên repo (không gửi qua chat) | 30 phút |
| 4b | Người dùng | Paid Apps Agreement, ngân hàng, thuế | 30–60 phút + chờ Apple xác nhận 1–2 ngày [tham chiếu] |
| 5 | Agent | Thêm job `appstore` (ghim Xcode 26, archive, ký đám mây, tải TestFlight); tạo 6 sản phẩm IAP bằng fastlane/ghi hướng dẫn tạo tay | 1 ngày |
| 6 | Người dùng duyệt từng lần | Duyệt tải bản build lên TestFlight (nội bộ) | 5 phút |
| 7 | Người dùng | Cài qua TestFlight (khỏi Sideloadly), quét thư viện thật, thử mua bằng sandbox, khôi phục, xóa, gửi ảnh lỗi + dòng Đo đạc | 1–3 ngày |
| 8 | Agent | Sửa lỗi, chụp ảnh store (job shots), điền metadata, `fastlane deliver` ở chế độ không nộp | 1 ngày |
| 9 | Người dùng duyệt | Nộp duyệt: gửi 1 tin gồm bản, kênh, thay đổi, kết quả kiểm, lệnh; sau đó chọn tay hay tự phát hành | 15 phút |
| 10 | Apple | Xét duyệt thường 24–48 giờ [tham chiếu] | 1–2 ngày |

Đường găng: bước 1 và 4b (chờ Apple) và bước 7 (người dùng thử trên máy thật). Khi bị từ chối: agent tự đọc lý do (fastlane chỉ đọc hoặc người dùng dán), sửa, soạn bản nộp lại.

## 4. Điểm cần người dùng chọn (kèm gợi ý)

1. Loại tài khoản: cá nhân (gợi ý) hay tổ chức. Cá nhân: tên người bán là tên thật của chủ máy.
2. Phân phối EU: gợi ý chỉ phát hành VN + các thị trường ngoài EU ở bản 1.0 để tránh khai "trader" công khai địa chỉ; mở EU sau khi có địa chỉ/số liên hệ riêng.
3. Email hỗ trợ: gợi ý email riêng cho app (không dùng email cá nhân chính) vì hiện công khai trên trang store.
4. Nơi đăng chính sách + điều khoản: gợi ý GitHub Pages hatvott; điều khoản dùng EULA chuẩn Apple.
5. Giá Premium: 19,99$ (đã duyệt 12/12/2026); chốt tier thật khi tạo sản phẩm. Gói ủng hộ: gợi ý bản 1.0 chỉ giữ 3 mức (2/5/10$) để đỡ phải tạo 5 sản phẩm và gọn màn; quyết định cũ là 5 mức — giữ hoặc rút gọn.
6. Tên hiển thị: giữ "ECleanup AI", phụ đề gợi ý "Photo Cleaner" / "Dọn ảnh trùng, mờ" (≤30 ký tự).
7. Cách phát hành sau duyệt: gợi ý chọn "phát hành thủ công" để người dùng bấm.
8. Pháp nhân điền vào chính sách (VHS): cần ghi tên đầy đủ [chờ xác nhận, LIEN_HE].
9. Nút "Mở Ảnh" (photos-redirect): gợi ý bỏ ở bản 1.0.

Nguồn ngoài đã dùng: https://developer.apple.com/news/upcoming-requirements/ (qua tìm kiếm, 22/12/2026). Các giới hạn ký tự, tên mã lý do API và thời gian duyệt là [tham chiếu], kiểm lại ở trang chính thức trước khi nộp.
