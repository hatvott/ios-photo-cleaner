# Hướng dẫn build PhotoCleaner trên Mac (mốc M0-b)

Cập nhật 06/12/2026 (thêm giao diện, vi/en, StoreKit cục bộ ở mục 5b). Mục tiêu M0-b: app chạy trên iPhone thật, cấp quyền ảnh, đếm đúng số ảnh/video (so với app Ảnh).
Mã trong `03_iOS` viết trên Windows, CHƯA qua compiler: lần build đầu gần như chắc có lỗi cú pháp/API, đó là việc bình thường của bước này.

## 1. Kiểm máy Mac (5 phút)
- Menu Apple > About This Mac: ghi chip (Apple M… hay Intel), bản macOS, RAM, dung lượng trống (cần ≥ 40 GB cho Xcode + Simulator).
- Xcode bản mới đòi macOS đủ mới; App Store sẽ báo nếu máy không đủ. Máy cũ không cài được Xcode mới thì báo lại để chọn cách khác (thuê Mac từ xa).

## 2. Cài công cụ (30–60 phút, chủ yếu chờ tải)
1. Cài Xcode từ App Store, mở 1 lần, đồng ý điều khoản, chọn cài nền tảng iOS (Simulator).
2. Mở Terminal, chạy: `sudo xcodebuild -license accept` và `xcodebuild -version` (ghi lại số phiên bản).
3. Cài Homebrew theo trang brew.sh, rồi: `brew install xcodegen`.
4. (Khuyến nghị) Cài Claude Code trên Mac để nó tự build, đọc lỗi và sửa tại chỗ (xem mục 6).

## 3. Chép mã sang Mac
- Giải nén file zip vào `~/Projects/iOS_Photo_Cleaner` (không để trong iCloud Drive/Desktop đồng bộ).
- Thư mục cần dùng: `03_iOS`. Thư mục `04_Do_luong` là công cụ đo bằng Python, chưa cần ở bước này.

## 4. Build và test phần lõi (không cần iPhone)
```
cd ~/Projects/iOS_Photo_Cleaner/03_iOS/Packages/PhotoCleanerCore
swift test 2>&1 | tee ~/core_test_log.txt
```
Đạt khi mọi test pass (README ghi kỳ vọng 51; số thật chỉ biết sau khi chạy). Lỗi thì giữ file `core_test_log.txt`.

## 5. Tạo project Xcode, build Simulator, chạy iPhone
```
cd ~/Projects/iOS_Photo_Cleaner/03_iOS
xcodegen generate
xcodebuild build -project PhotoCleaner.xcodeproj -scheme PhotoCleaner \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO 2>&1 | tee ~/build_log.txt
open PhotoCleaner.xcodeproj
```
Build Simulator đạt (dòng cuối `BUILD SUCCEEDED`) rồi mới chạy iPhone:
1. Xcode > Settings > Accounts: thêm Apple ID (miễn phí, tạo Personal Team).
2. Chọn target PhotoCleaner > Signing & Capabilities > Team: chọn Personal Team. Báo trùng bundle id thì đổi `com.hatvott.photocleaner` thành tên khác, ví dụ thêm `.dev`.
3. Ghi Team ID vào `project.yml` dòng `DEVELOPMENT_TEAM: ""`, vì mỗi lần chạy lại `xcodegen generate` Xcode sẽ mất Team chọn tay.
4. Cắm iPhone bằng cáp, bấm "Tin cậy" trên iPhone. Bật iPhone: Cài đặt > Quyền riêng tư & Bảo mật > Chế độ nhà phát triển, khởi động lại.
5. Chọn iPhone làm đích chạy, bấm Run. Lần đầu iPhone báo chưa tin cậy nhà phát triển: Cài đặt > Cài đặt chung > Quản lý VPN & Thiết bị > tin cậy Apple ID của mình.
6. Mở app, cấp quyền "Toàn bộ ảnh", so số ảnh/video app đếm với số ở cuối tab Thư viện trong app Ảnh.

Giới hạn Personal Team: app tự hết hạn sau 7 ngày (Run lại là dùng tiếp); không chạy TestFlight. Simulator không chạy quét nền (BGTask).

## 5b. Giao diện, ngôn ngữ, mua trong app (sau khi build sạch)
Cần Xcode 15 trở lên (String Catalog) và XcodeGen 2.38 trở lên (nhận `.xcstrings`). Kiểm bằng `xcodegen --version`.
1. Test app: `xcodebuild test -project PhotoCleaner.xcodeproj -scheme PhotoCleaner -destination 'platform=iOS Simulator,name=iPhone 16'` (gồm `DeletionQuotaTests`, `IndexStoreTests`).
2. Kiểm Copy Bundle Resources của target PhotoCleaner có đủ: `Localizable.xcstrings`, `PrivacyInfo.xcprivacy`, `en.lproj/InfoPlist.strings`, `vi.lproj/InfoPlist.strings`, `thresholds.json`; và KHÔNG có `Products.storekit`.
3. Đổi ngôn ngữ Simulator (Cài đặt > Cài đặt chung > Ngôn ngữ) sang Tiếng Việt rồi English: tên app dưới icon là "ECleanup AI", mọi chuỗi đổi theo, hộp xin quyền ảnh đúng ngôn ngữ. Chuỗi còn tiếng Anh khi máy tiếng Việt là key thiếu trong catalog: ghi lại.
4. StoreKit cục bộ: Run bằng scheme PhotoCleaner (scheme đã trỏ `Store/Products.storekit`; nếu Xcode báo không có thì Product > Scheme > Edit Scheme > Run > Options > StoreKit Configuration chọn tay). Trong app: chọn hơn 50 ảnh, bấm Xóa, thử hộp "Giới hạn miễn phí trong ngày", mở khóa bằng giao dịch thử; kiểm menu Debug > StoreKit > Manage Transactions (hoàn tiền, pending, xóa giao dịch để thử lại).
5. IAP trên thiết bị thật: Personal Team không đủ quyền cho IAP [suy luận, cần kiểm]. Thử mua chỉ làm được trên Simulator/Xcode với `Products.storekit`; sandbox và TestFlight cần tài khoản Apple Developer trả phí và sản phẩm `com.hatvott.photocleaner.unlock` tạo ở App Store Connect.
6. Quyền Limited: cấp "Chọn ảnh" lúc xin quyền, kiểm thẻ "Quyền truy cập ảnh có giới hạn", nút "Chọn thêm ảnh" mở bộ chọn của hệ thống; số "Bạn đã cho phép" khớp.
7. Chạy checklist QA màn hình (khi có) trên iPhone thật; chụp ảnh màn hình chế độ tối và cỡ chữ lớn nhất (Cài đặt > Trợ năng > Cỡ chữ).

## 6. Sửa lỗi build: 3 cách, khuyến nghị cách B
- A. Gửi `build_log.txt` (hoặc ảnh chụp danh sách lỗi) qua Telegram; bên Windows sửa rồi gửi lại file. Chậm: mỗi vòng mất vài lượt nhắn, lần đầu có thể cần 3–5 vòng.
- B. Cài Claude Code trên Mac, mở trong thư mục `03_iOS`, giao: "build theo 02_Bao_cao/Huong_dan_build_tren_Mac_20261206.md, sửa đến khi BUILD SUCCEEDED, chạy test, rồi xử lý các TODO(Mac) trong README". Nhanh nhất vì nó build, đọc lỗi, sửa liên tục.
- C. Tạo repo GitHub riêng tư trên tài khoản hatvott để Windows và Mac dùng chung mã, sau này chạy CI. Cần đăng nhập gh bằng hatvott và chủ máy duyệt tạo repo, push.

## 7. Báo lại sau khi xong
Model iPhone + bản iOS, bản Xcode, kết quả `swift test`, dòng cuối `build_log.txt`, số ảnh app đếm và số trong app Ảnh.
Có số này thì đánh dấu xong M0 và chuyển sang M1 (gán nhãn ảnh, chốt ngưỡng).
