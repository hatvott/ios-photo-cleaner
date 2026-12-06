# ECleanup AI / PhotoCleaner (iOS) — khung mã + giao diện, CHƯA BUILD

Trạng thái 06/12/2026 (sau Đợt 1-3): viết trên Windows, chưa có compiler Swift/Xcode. Chưa build, chưa chạy test, chưa đo gì.
Mọi chỗ chưa chắc đánh dấu `TODO(Mac)` trong mã. Số ngưỡng trong `thresholds.json` là tạm, chờ đo M1.

## Cấu trúc
- `project.yml` — XcodeGen (iOS 16+, SwiftUI, GRDB 6 qua SPM, bundle id `com.hatvott.photocleaner`, đổi được).
- `Packages/PhotoCleanerCore` — chỉ Foundation: pHash, độ nét, nhóm trùng/giống, ngưỡng, test. Chạy `swift test` được ngoài iOS.
- `PhotoCleaner/` — app: `Library` (PhotoKit), `Vision` (feature print), `Index` (GRDB), `Scan` (quét lô, nền),
  `Detect` (dựng nhóm), `Store` (StoreKit 2, hạn mức, Paywall), `Resources` (thresholds.json, Localizable.xcstrings,
  PrivacyInfo.xcprivacy, en/vi.lproj/InfoPlist.strings).
- Giao diện SwiftUI (iOS 16, NavigationStack): `UI/` (RootView, AppViewModel, AssetCell, AssetThumbnailView, Formatters),
  `Onboarding/` (3 trang, xin quyền, từ chối, Limited), `Dashboard/` (tổng dung lượng, quét, độ phủ, thẻ loại, hạn mức),
  `Groups/` (danh sách theo loại, xem ảnh lớn, xem trước khi xóa), `Settings/` (mua/khôi phục, ngưỡng, quyền riêng tư, xóa chỉ mục).
- Điều hướng: RootView -> (chưa có quyền) Onboarding | (có quyền) Dashboard -> CategoryView -> PhotoViewerView; Dashboard/CategoryView -> DeletePreviewView -> PaywallView; Dashboard -> SettingsView.
- Ngôn ngữ: key tiếng Anh trong mã, bản dịch vi trong `Localizable.xcstrings` (vùng phát triển en). Thêm chuỗi mới = thêm key vào catalog.
- Hạn mức miễn phí 50 ảnh/ngày: kiểm ở `Groups/DeletePreviewView.swift`; vượt hạn mức thì cho xóa phần còn lại trong ngày (mục lớn nhất trước) hoặc mở khóa.
- `PhotoCleanerTests/` — test chỉ mục, hạn mức (cần Simulator).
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

## Đợt 1-2 (06/12/2026): đã thêm gì
- Core: hash 4 hướng xoay + hash viền cắt (`PerceptualHash.computeVariants`), `HashMatcher`, độ nét chuẩn hóa 128x128 (`BlurMetric.analyzeNormalized`),
  `SelectionPolicy` (vùng biên `borderlineMargin`, ảnh yêu thích/xoay/viền cắt/ước tính không tự chọn), luật ảnh giữ (yêu thích > độ phân giải > nét > mới hơn > dung lượng), video lớn, chụp màn hình cũ, `SizeEstimator`.
- App: migration GRDB v2, quét tiếp sau khi tắt app, quét tăng dần + token hết hạn thì liệt kê lại, độ phủ (`ScanCoverage`), hủy an toàn, tạm dừng khi vào nền, BGProcessingTask, dung lượng video/ảnh, `AppViewModel` làm API cho UI.
- `algorithmVersion` = 2 (ảnh đã quét bản 1 sẽ tự quét lại). Mọi ngưỡng trong `thresholds.json` là GIẢ ĐỊNH chưa đo.

## TODO(Mac), đánh số, gom theo file
Chưa có compiler: mục 1 là bước đầu tiên, các mục sau chỉ làm khi build sạch.

Chung
1. Build lần đầu (`xcodegen generate`, mở Xcode), sửa lỗi cú pháp/API; chạy `swift test` cho Core (kỳ vọng 51 test) và test app trên Simulator.

project.yml, .github-workflow-ios.yml
2. GRDB tag 6.29.0 có thật không; cân nhắc major 7 (cần Swift 6 toolchain).
3. Bật `SWIFT_STRICT_CONCURRENCY: complete` khi build sạch (code mới dùng `@unchecked Sendable` ở vài chỗ).
4. Điền `DEVELOPMENT_TEAM`. 5. CI: tên runner, phiên bản Xcode, tên Simulator.

Core/DuplicateGrouper.swift
6. Đo thời gian so cặp ở 50.000 ảnh (~1,25 tỉ cặp, mỗi cặp tối đa 6 popcount). Chậm thì thêm multi-index hashing hoặc tắt `matchRotations`/`matchCroppedBorders`.
7. Đo recall/precision của xoay và viền cắt trên ảnh thật; chọn `phashVariantMaxHamming` (đang 12: trên bộ tổng hợp 06/12/2026, 12 bắt đủ xoay 90/180 và cắt viền 10% mà không thêm cặp âm, 15 thì cặp âm tăng gấp đôi; xem 04_Do_luong/ket_qua/ket_qua_bien_the_20261206.md; chưa đo ảnh thật).

Index/IndexStore.swift
8. Đặt `isExcludedFromBackup` và kiểm Data Protection class cho index.sqlite.
9. Migration v2 (`ALTER TABLE ADD COLUMN ... NOT NULL DEFAULT`) trên dữ liệu v1 thật với GRDB 6 (đã có test `testMigrationV2KeepsV1DataAndAddsDefaults`).

Library/PhotoLibraryService.swift
10. `burstIdentifier` có đủ để gom burst không.
11. Thumbnail `.highQualityFormat` khi tắt mạng: chất lượng, số lần callback, có bản degraded rồi không có bản cuối không (đã có timeout 30 giây chống treo; 30 giây là giả định).
12. Hướng ảnh của thumbnail (CGImage có đã đứng thẳng không): ảnh hưởng hash xoay và feature print.
13. `videoFileSize`: `requestAVAsset` với `version = .original` có trả `AVURLAsset` cho video thường; tỷ lệ video quay chậm/đã chỉnh rơi vào ước tính. KHÔNG dùng KVC "fileSize" (khóa không công bố).
14. `imageFileSize` (đếm byte qua `PHAssetResourceManager.requestData`): đo thời gian mỗi ảnh, tải I/O; kiểm chữ ký `requestData(for:options:dataReceivedHandler:completionHandler:)`.
15. Video chỉ có trên iCloud vẫn được tính vào "video lớn" bằng số ước tính; chưa có cách có tài liệu để biết video có nằm trên máy không.

Vision/FeaturePrintService.swift
16. Revision2 (iOS 17+) bằng `#available`, so P/R. 17. Archive/unarchive `VNFeaturePrintObservation` (NSSecureCoding).
18. `imageCropAndScaleOption` mặc định (centerCrop) có làm lệch ảnh dọc/ngang; thử `.scaleFill`.
19. Simulator chạy Vision bằng CPU: kiểm kết quả giống máy thật. 20. Ghi `elementType`/`elementCount` thực tế (giả định ~768 chiều Float32).
21. Hướng xoay: ảnh xoay k lần 90 độ thuận chiều kim đồng hồ ứng với `.right/.down/.left`; kiểm bằng 1 ảnh có chữ (feature print ảnh xoay thật phải gần ảnh gốc khi dùng đúng orientation).

Scan/ScanCoordinator.swift
22. Chữ ký `fetchPersistentChanges(since:)`, `changeDetails(for:)`; lỗi `PHPhotosError.persistentChangeTokenExpired`/`persistentChangeDetailsUnavailable`.
23. `for change in result` có biên dịch không (PHPersistentChangeFetchResult theo NSFastEnumeration?); nếu không dùng `enumerateChanges`.
24. Thời gian Apple giữ lịch sử thay đổi (token hết hạn sau bao lâu); archive `PHPersistentChangeToken` bằng NSSecureCoding.
25. Hiệu năng 50.000 ảnh (RAM, nhiệt, lô 200, đồng thời 3) bằng Instruments. Kiểm hủy giữa lô: request thumbnail có thật sự bị hủy và không để ảnh nào bị đánh dấu sai.

Scan/BackgroundScan.swift
26. Thử BGProcessingTask trên máy thật (lệnh debugger trong file); đăng ký trong `App.init` đủ sớm chưa; `submit()` có lỗi khi đã có yêu cầu cùng identifier không.

UI/AppViewModel.swift
27. `presentLimitedLibraryPicker(from:completionHandler:)`: chữ ký, hành vi khi người dùng không đổi gì; sau khi đổi vùng Limited, liệt kê lại có gỡ đúng ảnh bị bỏ khỏi vùng không.
28. `beginBackgroundTask` khi vào nền: có đủ thời gian ghi lô đang chạy; tự tiếp tục khi quay lại.
29. Ngưỡng và thang điểm: chốt lại `blurCandidateBelow` (250), `duplicateMaxDistance`, `similarMaxDistance`, `borderlineMargin` (0,25) bằng bộ 2.000 ảnh có nhãn (M1) rồi tăng `algorithmVersion`.

Đợt 3 (giao diện, vi/en, mua trong app). Cần Xcode 15+ và XcodeGen 2.38+ (String Catalog)
30. Build sạch toàn bộ phần giao diện mới (chưa có compiler): sửa lỗi cú pháp/kiểu trong Onboarding, Dashboard, Groups, Settings, UI.
31. `@StateObject` với lớp `@MainActor` (StoreService, DeletionQuota) ở `PhotoCleanerApp` biên dịch sạch ở Swift 5.9.
32. Chuỗi: `String(localized: "…\(x)…")` và `Text("…\(x)…")` sinh đúng key (`%lld`, `%@`) khớp catalog; đổi ngôn ngữ Simulator vi/en kiểm không còn chuỗi tiếng Anh sót; biến thể số nhiều en (one/other) hiển thị đúng.
33. project.yml: XcodeGen nhận `.xcstrings`, `.lproj`, `PrivacyInfo.xcprivacy` vào Copy Bundle Resources; khóa `storeKitConfiguration` của scheme; Info.plist sinh ra có `CFBundleShortVersionString`/`CFBundleVersion` (màn Cài đặt đọc hai khóa này).
34. Tên hiển thị "ECleanup AI" lấy từ `InfoPlist.strings`; kiểm tên dưới icon ở cả hai ngôn ngữ.
35. Cử chỉ xem ảnh lớn (`PhotoViewerView`): chụm/kéo/chạm đôi trong `TabView` kiểu page có tranh cử chỉ với vuốt chuyển ảnh không; `MagnificationGesture` bị đánh dấu lỗi thời từ iOS 17 (chỉ cảnh báo, deployment 16).
36. Hiệu năng danh sách lớn: `CategoryView` với hàng nghìn nhóm (LazyVStack + LazyVGrid), `AppViewModel.totalReclaimable`/`summary(for:)` tính lại mỗi lần body (O(số mục)); đo ở thư viện 50.000 ảnh.
37. Thứ tự khởi động: `DashboardView.task` và `scenePhaseChanged(.active)` cùng gọi `startScan()` lần đầu mở app; kiểm không quét đôi, kết quả được dựng sau khi mở app.
38. Quyền Limited: thẻ giải thích + `presentLimitedPicker` (xem mục 27); số "Bạn đã cho phép" khớp số mục được cấp.
39. Hạn mức: kiểm giờ nửa đêm (màn hình không tự vẽ lại), `store.didCheckEntitlements` chờ trước khi chặn, xóa một phần theo mục lớn nhất, ghi nhận chỉ khi PhotoKit báo xóa thành công.
40. Giao diện: ảnh chụp chế độ tối, cỡ chữ lớn nhất (AX5), VoiceOver (nhãn ô ảnh, hành động "Xem ảnh lớn", giá trị đã chọn); `.safeAreaInset` + `.bar` trên Dashboard/CategoryView/DeletePreview.
41. `StoreConfig.privacyPolicyURL`/`termsOfUseURL` còn placeholder: thay URL thật trước khi nộp App Store.
42. IAP: Personal Team không đủ quyền trên máy thật [suy luận]; thử StoreKit cục bộ trên Simulator, sandbox/TestFlight cần tài khoản Developer trả phí.
43. Cài đặt đổi ngưỡng video/tuổi ảnh chụp màn hình dựng lại kết quả và đặt lại lựa chọn về gợi ý; kiểm trải nghiệm khi đang quét.

Review chéo 06/12/2026 (người không viết mã; chưa có compiler). Đã sửa: `SWIFT_VERSION` "5.9" -> "5.0" (Xcode chỉ nhận 4.0/4.2/5.0/6.0), `Text(phaseText)` ở Dashboard (Text không có init nhận Text), "Chọn tất cả" không còn chọn ảnh giữ của nhóm khác và ảnh yêu thích. Các mục dưới là nghi ngờ chưa chắc, chưa sửa.
44. `PhotoCleanerTests` import GRDB: đã thêm `- package: GRDB` vào dependencies của target test (06/12/2026); nếu mà báo trùng ký hiệu/lớp thì bỏ dependency và dùng `IndexStore` qua API của app (không import GRDB trong test).
45. Cô lập actor trong View (Xcode 15): hàm không phải `body` của View gọi đối tượng `@MainActor` (`DeletePreviewView.tapDelete/run` gọi `store`, `quota`, `model`; `PaywallView`, `SettingsView`). Xcode 16+ coi `View` là `@MainActor` nên không lỗi; nếu build bằng Xcode 15 mà báo "main actor-isolated ... in a synchronous nonisolated context" thì thêm `@MainActor` lên các struct View đó (và `@MainActor init(env:)` cho `RootView`).
46. `IndexStore.videosNeedingSize`: closure `map` trả tuple không nhãn `(id, duration, w, h)` gán sang kiểu có nhãn; nếu báo lỗi chuyển kiểu thì thêm kiểu trả về tường minh cho closure.
47. Kết quả cũ không dựng lại khi quét tăng dần chỉ đổi metadata: người dùng đặt ảnh yêu thích trong app Ảnh rồi quay lại thì `CleanupItem.isFavorite` và lựa chọn (đã tick) vẫn là bản cũ cho tới khi dựng lại. Đã chặn ở bước xóa (06/12/2026): `AppViewModel.delete(ids:)` đọc lại `PHAsset.isFavorite`, ảnh mới thành yêu thích bị bỏ khỏi lần xóa và bỏ chọn. Còn lại: hiển thị vẫn cũ cho tới khi dựng lại; kiểm trên máy thật.
48. `DeletePreviewView`: nhóm bị chọn hết (kể cả ảnh giữ) chỉ cảnh báo, không chặn nút Xóa. Cân nhắc chặn cứng hoặc thêm bước xác nhận riêng khi `fullySelectedGroupIds` không rỗng.
