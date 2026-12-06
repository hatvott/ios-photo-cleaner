# Nối phần mua trong app vào PhotoCleaner

ĐÃ NỐI 06/12/2026 (Đợt 3): App tạo `StoreService`/`DeletionQuota` (PhotoCleanerApp.swift); `Groups/DeletePreviewView.swift` kiểm hạn mức và ghi nhận; `Settings/SettingsView.swift` có mở khóa/khôi phục; project.yml đã áp mục 3; chuỗi đã vào `Resources/Localizable.xcstrings`. Phần dưới giữ làm tài liệu tham chiếu.


Trạng thái 06/12/2026: mã viết trên Windows, chưa biên dịch. Chỗ chưa chắc có `TODO(Mac)`.
Quyết định chủ máy: miễn phí xóa tối đa 50 ảnh/ngày, mua một lần để bỏ giới hạn, không quảng cáo.
Product id: `StoreConfig.unlockProductId` = `com.hatvott.photocleaner.unlock`.

## Các file
- `StoreConfig.swift`: product id, hạn mức 50, URL chính sách/điều khoản (placeholder `TODO`).
- `StoreService.swift`: StoreKit 2. `@MainActor ObservableObject`.
- `DeletionQuota.swift`: bộ đếm xóa theo ngày. `@MainActor ObservableObject`.
- `PaywallView.swift`: màn mở khóa.
- `Products.storekit`: sản phẩm thử cục bộ.

## 1. Khởi tạo ở App (PhotoCleanerApp.swift)
```swift
@main
struct PhotoCleanerApp: App {
    @StateObject private var store = StoreService()      // bắt đầu nghe Transaction.updates ngay khi tạo
    @StateObject private var quota = DeletionQuota()
    ...
    var body: some Scene {
        WindowGroup {
            // ... RootView(env:) như hiện tại, thêm:
            .environmentObject(store)
            .environmentObject(quota)
            .onReceive(store.$isUnlocked) { quota.isUnlocked = $0 }   // phát ngay giá trị hiện tại, rồi mỗi lần đổi
        }
    }
}
```
Lưu ý: nếu App đang tạo `startup` bằng `switch`, đặt các modifier lên `Group { switch ... }` để áp cho cả hai nhánh.
`StoreService()` phải được tạo trên đường khởi động của app (không tạo lười ở màn Paywall), nếu không sẽ bỏ lỡ `Transaction.updates`.

## 2. Chỗ gọi DeletionQuota
Điểm xóa duy nhất hiện tại: `AppViewModel.deleteSelected()` (gọi từ `DeletePreviewView`).
- Trước khi xóa, ở `DeletePreviewView` (hoặc đầu `deleteSelected`): nếu `!quota.canDelete(count: ids.count)` thì KHÔNG gọi PhotoKit, hiện `PaywallView` bằng `.sheet`, kèm câu "còn X ảnh hôm nay" lấy từ `quota.remainingToday`.
  Gợi ý UX: cho chọn tối đa `quota.remainingToday` ảnh thay vì chặn cả lô (tùy dev UI).
- Sau khi xóa: chỉ gọi `quota.recordDeletion(count: ids.count)` khi `deleteAssets` trả `true` (sau dòng `guard done else { return false }`). Người dùng bấm Hủy ở hộp thoại hệ thống thì không tính.
- `AppViewModel` cần nhận `DeletionQuota` (truyền qua init hoặc tham số của `deleteSelected`); đây là sửa file có sẵn nên do dev UI làm.
- Mục `Settings`: thêm dòng "Unlock"/"Restore purchase" mở `PaywallView` (Apple yêu cầu có đường khôi phục giao dịch).

## 3. Thay đổi project.yml
Thay đổi dưới đây chưa áp vào `project.yml` (tránh xung đột với dev khác); dev UI áp khi sửa file đó.
```yaml
targets:
  PhotoCleaner:
    sources:
      - path: PhotoCleaner
        excludes:
          - Store/Products.storekit      # đừng đóng gói file thử vào app
          - Store/TICH_HOP.md
    # PrivacyInfo.xcprivacy nằm trong PhotoCleaner/Resources nên tự vào target (TODO(Mac): kiểm có trong Copy Bundle Resources)
    info:
      properties:
        CFBundleDisplayName: ECleanup AI                    # đổi từ "Photo Cleaner"

schemes:
  PhotoCleaner:
    run:
      storeKitConfiguration: PhotoCleaner/Store/Products.storekit   # TODO(Mac): kiểm XcodeGen phiên bản cài có khóa này; nếu không, đặt tay: Scheme > Run > Options > StoreKit Configuration
```
Tên hiển thị "ECleanup AI" đặt ở `CFBundleDisplayName`; kiểm thêm `Resources/en.lproj/InfoPlist.strings` nếu có khai tên ở đó.

## 3b. Privacy manifest
`Resources/PrivacyInfo.xcprivacy` khai UserDefaults (CA92.1), không theo dõi, không thu dữ liệu. Mỗi lần thêm API thuộc nhóm "required reason" (file timestamp, boot time, disk space, active keyboard) phải khai thêm. TODO(Mac): kiểm GRDB 6.29 có kèm privacy manifest riêng không (SDK bên thứ ba); nếu thiếu và GRDB dùng file timestamp/disk space thì bổ sung khai ở manifest của app. Kiểm bằng Xcode: Product > Archive > Generate Privacy Report.

## 4. In-App Purchase capability
- StoreKit 2 trên iOS không cần khóa trong file entitlements; capability "In-App Purchase" thêm qua Xcode (Signing & Capabilities) hoặc tự bật theo App ID. [suy luận] TODO(Mac): kiểm.
- Personal Team (miễn phí) không có đủ quyền cho IAP trên thiết bị thật [suy luận]; thử trên Simulator bằng `Products.storekit`, còn sandbox/TestFlight cần tài khoản Apple Developer trả phí. TODO(Mac): kiểm.
- App Store Connect: tạo In-App Purchase loại Non-Consumable, product id đúng `com.hatvott.photocleaner.unlock`, đặt giá, thêm ảnh chụp màn hình để duyệt. Bundle id App Store Connect phải khớp (hiện `com.hatvott.photocleaner`, chưa chốt).
- Giá trong `Products.storekit` (4.99) chỉ là số thử, chưa phải quyết định giá.

## 5. Chuỗi cần dịch (String Catalog vi/en)
Mọi chuỗi trong `PaywallView` dùng key tiếng Anh, comment tiếng Việt ngay tại chỗ. `StoreService` dùng `String(localized:comment:)` cho 2 thông báo lỗi. Hai chuỗi có tham số: `"You can delete %lld more photos today..."` và `"Unlock for %@"`.

## 6. Test
- `PhotoCleanerTests/DeletionQuotaTests.swift`: 10 ca, tiêm UserDefaults/Calendar/đồng hồ. Cần Simulator (TODO(Mac): chạy).
- `StoreService` chưa có test tự động. Thử tay trên Simulator với `Products.storekit`: mua, hủy, pending (Debug > StoreKit > Manage Transactions), hoàn tiền, khôi phục, tắt mạng.
