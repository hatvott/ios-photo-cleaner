# PhotoCleaner (iOS) — khung mã, CHƯA BUILD

Trạng thái 06/12/2026: viết trên Windows, chưa có compiler Swift/Xcode. Chưa build, chưa chạy test, chưa đo gì.
Mọi chỗ chưa chắc đánh dấu `TODO(Mac)` trong mã. Số ngưỡng trong `thresholds.json` là tạm, chờ đo M1.

## Cấu trúc
- `project.yml` — XcodeGen (iOS 16+, SwiftUI, GRDB 6 qua SPM, bundle id `com.hatvott.photocleaner`, đổi được).
- `Packages/PhotoCleanerCore` — chỉ Foundation: pHash, độ nét, nhóm trùng/giống, ngưỡng, test. Chạy `swift test` được ngoài iOS.
- `PhotoCleaner/` — app: `Library` (PhotoKit), `Vision` (feature print), `Index` (GRDB), `Scan` (quét lô, nền),
  `Detect` (dựng nhóm), `UI`, `Resources/thresholds.json`.
- `PhotoCleanerTests/` — test chỉ mục (cần Simulator).
- `.github-workflow-ios.yml` — CI mẫu, chưa đặt vào `.github`.

## Mở trên Mac
```
brew install xcodegen
cd 03_iOS && xcodegen generate
open PhotoCleaner.xcodeproj
```
Điền Team ở Signing (Personal Team) để chạy trên iPhone thật. Simulator không chạy BGTask.

## Chạy test
- Core: `cd Packages/PhotoCleanerCore && swift test`
- App: `xcodebuild test -project PhotoCleaner.xcodeproj -scheme PhotoCleaner -destination 'platform=iOS Simulator,name=iPhone 16'`

## TODO(Mac) chính
1. Build lần đầu, sửa lỗi cú pháp/API (mã chưa qua compiler).
2. `fetchPersistentChanges` / `changeDetails(for:)`, archive `PHPersistentChangeToken`: kiểm chữ ký và hành vi.
3. Feature print: đo `elementCount`, thang khoảng cách; kiểm archive `VNFeaturePrintObservation`; thử Revision2.
4. Thumbnail `.highQualityFormat` khi tắt mạng: chất lượng, số lần callback, hướng ảnh.
5. `burstIdentifier`, ảnh iCloud và Limited Access: đo độ phủ.
6. Hiệu năng 50.000 ảnh (so cặp O(n^2), RAM, nhiệt): Instruments; chọn lô/đồng thời.
7. BGProcessingTask trên máy thật; đăng ký trong `App.init` đủ sớm chưa.
8. Chốt ngưỡng bằng bộ 2.000 ảnh có nhãn (M1); cập nhật `thresholds.json` và `algorithmVersion`.
