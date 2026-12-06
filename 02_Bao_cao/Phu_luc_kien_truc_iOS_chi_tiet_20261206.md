# Phụ lục kỹ thuật: kiến trúc iOS Photo Cleaner chi tiết

| Ngày | Người lập | Trạng thái | Gửi |
|---|---|---|---|
| 06/12/2026 | Tech Lead DEV | Dự thảo, chờ duyệt | Chủ project |

## Tóm tắt

Làm app iOS bằng Swift/SwiftUI, PhotoKit và Vision, mọi xử lý chạy trên máy. Mỗi ảnh chỉ đọc 1 thumbnail; từ thumbnail đó tính hash 64 bit, feature print và điểm nét, lưu vào SQLite (GRDB). Ảnh trùng và ảnh giống dùng hash để lọc ứng viên rồi dùng feature print để xác nhận. Ngưỡng không lấy từ Android: chốt bằng đường precision-recall trên bộ 2.000 ảnh có nhãn, và giữ làm test hồi quy. Lần quét đầu 50.000 ảnh chạy foreground; `BGProcessingTask` chỉ dành cho quét tăng dần. Mọi số hiệu năng dưới đây là mục tiêu hoặc giả định, chưa đo. Việc cần chủ quyết trước M0: Mac, thiết bị thử, tên app, mô hình kinh doanh (mục 6).

## 1. Bản Android đã chứng minh luồng, chưa chứng minh độ chính xác

Chi tiết và file:dòng ở `Tom_tat_ban_Android_20261206.md` (cùng thư mục). Điểm cần mang sang iOS:
- Luồng 4 pha, quét tăng dần, cache vector là đúng hướng; giữ nguyên ý.
- pHash ngưỡng 15/64 bit cộng union-find bắc cầu dễ gộp nhầm; ngưỡng đổi nhiều lần không có số đo.
- Độ mờ dùng 1 ngưỡng cố định (250) hiệu chuẩn trên 85 ảnh của 1 máy.
- Ảnh giống chỉ xét khi chụp cách nhau <= 120 s, nên bỏ sót ảnh giống chụp cách xa.
- Pha dựng nhóm nạp mọi dòng vào RAM và so cặp O(n²); chưa có bộ ảnh nhãn, chưa có số đo thời gian.

## 2. Kiến trúc iOS: mỗi bộ phát hiện dùng API của Apple

Tối thiểu iOS 16 (cần change token; cân nhắc theo thị phần, chưa kiểm). Tính năng iOS 18 chỉ bật bằng `#available`.

| Bộ phát hiện | Cách làm trên iOS | Khác Android | Còn phải kiểm |
|---|---|---|---|
| Trùng | Hash pHash 64 bit (bỏ hệ số DC) lọc ứng viên bằng ngưỡng rộng; xác nhận bằng `VNGenerateImageFeaturePrintRequest` + `computeDistance`; nhóm theo ảnh đại diện, không bắc cầu | Thêm bước xác nhận bằng nội dung; chặn chuỗi | Thang khoảng cách và số chiều feature print không có trong tài liệu Apple |
| Giống / burst | Ứng viên: cửa sổ thời gian (khởi đầu 120 s), cùng vị trí nếu có, `PHAsset.burstIdentifier`; xác nhận bằng feature print | Một mô hình thay hai (MobileNet + hash) | `burstIdentifier` có đủ dùng không |
| Mờ | Laplacian bằng Accelerate/vImage trên thumbnail giữ tỉ lệ, kích thước cố định; chia lưới ô, lấy điểm của ô nét nhất; bỏ qua ảnh có độ tương phản toàn ảnh rất thấp (tường, trời, đêm) | Không bóp vuông, không RGB_565, có chuẩn hóa | Chọn giữa ô nét nhất và tỉ lệ làm mờ lại bằng đường PR |
| Chụp màn hình | `PHAssetMediaSubtype.photoScreenshot` (iOS 9+) | Dùng cờ hệ thống, bỏ luật tên/cỡ | Screenshot chuyển từ app khác không có cờ |
| Rác | v1: screenshot, ảnh đen/tối phẳng (luật độ sáng); iOS 18: `VNCalculateImageAestheticsScoresRequest`, `isUtility` làm tín hiệu xếp hạng, không tự chọn | Android chỉ có APK và cache, không áp dụng được | Độ đúng của `isUtility`; thang `overallScore` |
| Video lớn | `PHAsset` loại video; dung lượng cần `PHAssetResource` | Android hỏi MediaStore size | Chưa thấy API công khai trả dung lượng [cần kiểm trên Mac] |
| Xóa | `PHAssetChangeRequest.deleteAssets` trong `performChanges` | Không tự dựng thùng rác | Hộp thoại xác nhận và Recently Deleted 30 ngày |

```mermaid
flowchart TD
  A[Quyền Photos readWrite] --> B[Liệt kê PHAsset: chỉ metadata]
  B --> C{Asset mới hoặc đã sửa so với chỉ mục?}
  C -- có --> D[Lô 200-500: 1 thumbnail/ảnh, không tải iCloud]
  D --> E[Trên cùng thumbnail: hash 64 bit + điểm nét + độ tương phản]
  E --> F[Ghi cả lô vào GRDB, 1 transaction]
  F --> C
  C -- hết --> G[Dựng nhóm trên chỉ mục, không đọc lại ảnh]
  G --> H[Trùng: hash lọc cặp, feature print xác nhận]
  G --> I[Giống: cửa sổ thời gian, feature print xác nhận]
  G --> J[Mờ, screenshot, rác: truy vấn SQL theo cột]
  H --> K[Kết quả, xem trước, xóa qua PhotoKit]
  I --> K
  J --> K
```

Feature print tính lười: chỉ cho ảnh có trong cặp ứng viên, rồi lưu BLOB Float16 để lần sau không tính lại (số chiều giả định khoảng 768 theo nguồn bên thứ ba, cần đo `elementCount` trên Mac). Lưu kèm số revision và phiên bản iOS; đổi revision thì xóa cache. Đặt `request.revision` tường minh, vì diễn đàn Apple có báo cáo so feature print khác revision cho kết quả sai [cần kiểm trên Mac].

## 3. Độ chính xác: đo trước, chốt ngưỡng sau

Bộ ảnh kiểm khoảng 2.000 ảnh, có tệp manifest nhãn (CSV/JSON: tên file, nhóm, vai trò gốc/biến thể, phép biến đổi, nhãn nét, cờ screenshot, cờ rác, người gán).

| Phần | Số ảnh | Nội dung |
|---|---|---|
| Trùng | 700 | 250 ảnh gốc + 450 biến thể sinh bằng script: nén JPEG q 40/60/80, đổi cỡ 50%/25%, cắt viền 5/10/20%, xoay EXIF, đổi sáng +-10%, HEIC sang JPEG, kiểu WhatsApp (cạnh dài 1600, q 70) |
| Âm cứng | 400 | Ảnh khác nhau nhưng dễ nhầm: tối, phẳng, tài liệu, screenshot cùng app, burst khác biểu cảm |
| Giống / burst | 300 | Khoảng 100 cụm 2-5 ảnh, người gán cụm |
| Mờ | 400 | 150 mờ (rung, lệch nét, chuyển động); 250 nét, gồm ca khó: xóa phông, đêm, tường, trời. 3 mức: mờ rõ / biên / nét |
| Screenshot và rác | 200 | 100 screenshot hệ thống, 40 đã cắt hoặc từ máy khác, 60 ảnh giống screenshot nhưng không phải |

- Script sinh biến thể và manifest chạy được trên Windows (Python/ImageMagick); chỉ bước đo cần Mac. Ảnh cá nhân chỉ để trên máy; bộ chạy trên CI dùng ảnh giấy phép mở.
- Độ đo: precision, recall, F1 theo từng loại, ở mức cặp và mức cụm (cụm lẫn ảnh lạ tính là sai). Thêm recall của bước lọc ứng viên (mục tiêu >= 0,99 số cặp thật). Ca "biên" của ảnh mờ báo riêng, không tính vào F1.
- Chọn ngưỡng: quét ngưỡng, vẽ đường PR, lấy ngưỡng nhỏ nhất đạt precision mục tiêu rồi đọc recall. Ghi vào `thresholds.json` kèm phiên bản thuật toán, kích thước thumbnail, revision feature print.
- Mục tiêu đề xuất (giả định, chưa đo): trùng precision >= 0,98 / recall >= 0,85; giống precision >= 0,90 / recall >= 0,70; mờ rõ precision >= 0,90 / recall >= 0,60; screenshot precision >= 0,99 / recall >= 0,95. Chỉ tự tick ảnh ở loại đã đạt precision mục tiêu; vùng biên không tự tick.
- Test hồi quy: một XCTest chạy detector trên bộ ảnh, so với `thresholds.json`, fail khi precision hoặc recall tụt quá 0,01 so với mục tiêu. Chạy khi đổi mã detector và sau mỗi lần Xcode/iOS lớn lên. Giá trị hash và điểm nét ghim bằng bản tham chiếu Python (golden file).

## 4. Hiệu năng 50.000 ảnh: giới hạn bộ nhớ và I/O ngay từ thiết kế

- Thumbnail: `requestImage` với `targetSize` khoảng 512 px cạnh dài, `.aspectFit`, `deliveryMode = .highQualityFormat`, `resizeMode = .fast`. Không dùng `.opportunistic` cho phép đo nét: nó trả bản chất lượng thấp trước (kiểm `PHImageResultIsDegradedKey`) và làm lệch điểm. Dùng `PHCachingImageManager` để nạp trước lô kế tiếp với đúng tham số đã dùng, `stopCaching` sau mỗi lô.
- Không nạp ảnh gốc, không `requestImageDataAndOrientation`. `isNetworkAccessAllowed = false` (mặc định): ảnh chỉ ở iCloud đánh dấu `pending_cloud`, báo số ảnh chưa quét, thử lại lần sau.
- Lô 200-500 ảnh (khởi đầu 256), `autoreleasepool` quanh mỗi ảnh, đồng thời 2-4 tác vụ (giả định), dừng khi `thermalState` >= `.serious`. Một thumbnail cấp cho cả ba phép tính.
- Chỉ mục: GRDB (SQLite). Lý do: ghi cả lô trong 1 transaction; truy vấn nhóm theo `creationDate` bằng chỉ mục; BLOB vector; kiểm soát migration. SwiftData đòi iOS 17, kiểm soát ghi lô và BLOB lớn kém hơn [suy luận, chưa đo]. GRDB là 1 phụ thuộc ngoài; thay bằng SQLite C API thì phải tự viết khoảng vài trăm dòng bao.
- So cặp: hash nằm trong mảng `UInt64` liền khối, so cặp trực tiếp bằng `nonzeroBitCount`: khoảng 1,25 tỷ phép ở 50.000 ảnh, giả định vài giây, cần đo ở M2. Chưa đạt thì thêm multi-index hashing. Feature print chỉ so trong cặp ứng viên, không bao giờ so tất cả. Quét tăng dần chỉ so ảnh mới với chỉ mục.
- Quét tăng dần: lưu `PHPhotoLibrary.currentChangeToken`; lần sau `fetchPersistentChanges(since:)` (iOS 16+). Lỗi `persistentChangeTokenExpired` thì quét lại đầy đủ theo `localIdentifier` + `modificationDate`. Khi app mở dùng `PHPhotoLibraryChangeObserver`. Ảnh đã sửa phải bị tính lại.
- Nền: lần đầu quét foreground (tắt khóa màn hình tự động khi đang quét, lưu từng lô để tiếp tục sau khi bị tắt). `BGProcessingTaskRequest` với `requiresExternalPower = true`, không cần mạng, để quét tăng dần ban đêm; Apple mô tả loại này cho lúc ít hoạt động như khi sạc đêm và không nêu giới hạn thời gian, nên không giả định thời lượng; phải xử lý `expirationHandler`.
- Mục tiêu (chưa đo, giả định cho M2): lần đầu 50.000 ảnh <= 20 phút trên iPhone từ A14 trở lên (khoảng 40 ảnh/giây); 100 ảnh mới <= 10 s; RAM đỉnh <= 150 MB; chỉ mục không kể cache vector <= 100 MB; độ phủ (ảnh quét được/tổng) báo thành số.

## 5. Kiểm khi chỉ có Windows: Mac là điều kiện bắt buộc cho M1 trở đi

- Windows làm được ngay: bộ nhãn, script sinh biến thể, bản tham chiếu Python của hash và điểm nét, tài liệu.
- Mac (Xcode, Instruments: Time Profiler, Allocations): build, chạy Simulator, nạp ảnh vào Simulator (`xcrun simctl addmedia`, chưa kiểm). Simulator có thể khác thiết bị về tốc độ và kết quả Vision [cần kiểm trên Mac], nên số P/R và thời gian chốt trên thiết bị thật.
- CI macOS: GitHub Actions runner `macos-15` hoặc `macos-26` (arm64, theo danh sách runner-images); Xcode Cloud có 25 giờ tính toán/tháng kèm gói Developer. CI chạy build, test đơn vị, test hồi quy ngưỡng trên bộ ảnh giấy phép mở. Chi phí runner cho repo private và cách bật Xcode Cloud chưa kiểm.
- Thiết bị thật: 1 iPhone dành riêng, nạp thư viện thử 50.000 ảnh (2.000 ảnh gốc nhân bản, đổi ngày chụp) qua Mac; thêm 1 máy đời cũ (A12-A13) để thử trường hợp xấu.
- Đo: `XCTest` metrics (`XCTClockMetric`, `XCTCPUMetric`, `XCTMemoryMetric`) kèm `os_signpost` theo từng pha, đặt baseline sau M2.

## 6. Mốc, việc cần chủ quyết, rủi ro

Công dưới đây là [Giả định] cho 1 dev toàn thời gian, tổng khoảng 13 tuần.

| Mốc | Việc | Tiêu chí xong | Công |
|---|---|---|---|
| M0 | Có Mac, Xcode, thiết bị; dựng project; xin quyền Photos | Bản chạy trên iPhone thật, đếm đúng số `PHAsset` | 1 tuần |
| M1 | Bộ 2.000 ảnh nhãn, harness đo, prototype 4 bộ phát hiện | Có P/R/F1 từng loại; ngưỡng v1 chốt từ đường PR; đạt mục tiêu mục 3 hoặc ghi rõ phần lệch | 3 tuần |
| M2 | Pipeline quét: GRDB, lô, change token, resume | Đo trên máy thật lần đầu, tăng dần, RAM, nhiệt; đạt mục tiêu mục 4 hoặc có quyết định điều chỉnh; kill giữa chừng vẫn tiếp tục được | 3 tuần |
| M3 | SwiftUI: Home, quét, kết quả, xem nhóm, xóa; xử lý Limited Access; `BGProcessingTask` | Luồng quét, chọn, xóa chạy trên máy thật; thử 3 khổ máy; VoiceOver cơ bản | 4 tuần |
| M4 | Phát hành thử: TestFlight, thanh toán theo mô hình đã chốt, privacy policy và nhãn quyền riêng tư, nộp App Review | Build TestFlight có tester ngoài; không crash trong luồng chính | 2 tuần |

Việc cần chủ quyết:

| Việc | Phương án gợi ý |
|---|---|
| Máy build | Mac Apple silicon, RAM >= 16 GB, mua hoặc mượn; chưa chắc theo đuổi thì thuê Mac từ xa theo giờ cho M0-M1. CI chỉ build và test |
| Apple Developer Program | 99 USD/năm. Chạy máy thật bằng Personal Team ở M0-M2; đăng ký trước M4. Chọn tài khoản cá nhân hay tổ chức theo tên nhà phát hành Android hiện tại |
| Thiết bị thử | 1 iPhone iOS mới, bộ nhớ >= 128 GB, dành riêng; thêm 1 máy đời cũ nếu có |
| Tên app | Dùng lại "ECleanup AI" để tái dùng thương hiệu và privacy policy, sau khi kiểm tên trên App Store |
| Mô hình kinh doanh | Miễn phí có giới hạn + mua một lần (non-consumable), không quảng cáo ở bản đầu: không thêm SDK quảng cáo, giữ lời hứa không gửi ảnh ra ngoài [suy luận]. Phương án thay: giữ AdMob như Android, cần hộp thoại đồng ý theo dõi |
| Người gán nhãn | Chủ máy gán 2.000 ảnh; 1 người thứ hai gán lại 300 ảnh để đo mức đồng thuận |

Rủi ro chính:
1. Thang khoảng cách feature print không có tài liệu và có thể đổi theo revision hoặc iOS. Giảm bằng ghim revision, lưu phiên bản cùng cache, chạy lại test hồi quy khi iOS lên bản lớn.
2. Không có đường quét nền chắc chắn: lần đầu 50.000 ảnh phải foreground, có thể hàng chục phút. Giảm bằng quét theo lô có thể tiếp tục và hiển thị tiến độ.
3. Ảnh chỉ ở iCloud (Optimize Storage) và Limited Access làm thư viện quét thiếu. Giảm bằng đo và hiển thị độ phủ.
4. Chưa có Mac nên chưa đo được gì; Simulator không thay thiết bị thật. Giảm bằng M0 làm trước mọi việc khác.
5. Gộp nhầm ảnh làm mất ảnh người dùng. Giảm bằng precision cao, không tự tick vùng biên, xem trước, dựa vào Recently Deleted của hệ thống.

## Nguồn và trạng thái số

Mọi URL truy cập 06/12/2026. Nội dung lấy từ trang tài liệu Apple; điều trang không nêu thì ghi [cần kiểm trên Mac].

| Nội dung | Nguồn | Trạng thái |
|---|---|---|
| `computeDistance`, iOS 13+; không nêu thang đo | developer.apple.com/documentation/vision/vnfeatureprintobservation/computedistance(_:to:) | Đã kiểm trên trang |
| Feature print request, iOS 13+; trang chỉ liệt kê revision 1 | developer.apple.com/documentation/vision/vngenerateimagefeatureprintrequest | Đã kiểm trên trang; revision 2 [cần kiểm trên Mac] |
| Khoảng cách Euclid, 768 chiều, lỗi so khác revision | Diễn đàn Apple (developer.apple.com/forums/thread/732876) và bài Medium; không phải tài liệu Apple | Tham chiếu bên thứ ba [cần kiểm trên Mac] |
| `VNCalculateImageAestheticsScoresRequest` iOS 18+; `isUtility` là "ảnh không nhất thiết kém nhưng ít nội dung đáng nhớ"; thang `overallScore` không nêu | developer.apple.com/documentation/vision/vncalculateimageaestheticsscoresrequest; .../vnimageaestheticsscoresobservation | Đã kiểm trên trang; độ đúng [cần kiểm trên Mac] |
| `fetchPersistentChanges(since:)` iOS 16+, lỗi `persistentChangeTokenExpired`, `currentChangeToken` | developer.apple.com/documentation/photos/phphotolibrary/fetchpersistentchanges(since:) | Đã kiểm trên trang; thời gian lưu lịch sử không nêu |
| `isNetworkAccessAllowed` mặc định false, `PHImageResultIsInCloudKey` | developer.apple.com/documentation/photos/phimagerequestoptions/isnetworkaccessallowed | Đã kiểm trên trang; ảnh thumbnail cục bộ khi Optimize Storage [cần kiểm trên Mac] |
| `PHCachingImageManager`: tham số nạp trước phải khớp tham số yêu cầu | developer.apple.com/documentation/photos/phcachingimagemanager | Đã kiểm trên trang |
| `photoScreenshot`, iOS 9+ | developer.apple.com/documentation/photos/phassetmediasubtype/photoscreenshot | Đã kiểm trên trang |
| `deleteAssets(_:)` trong `performChanges`; hộp thoại xác nhận, Recently Deleted không nêu | developer.apple.com/documentation/photos/phassetchangerequest/deleteassets(_:) | Đã kiểm trên trang; phần còn lại [cần kiểm trên Mac] |
| `requestAuthorization(for:handler:)` iOS 14+; trạng thái limited không nêu trên trang | developer.apple.com/documentation/photos/phphotolibrary/requestauthorization(for:handler:) | Đã kiểm trên trang; Limited Access [cần kiểm trên Mac] |
| `BGProcessingTaskRequest`: `requiresExternalPower`, `requiresNetworkConnectivity`; không nêu giới hạn thời gian; khoá Info.plist không nêu | developer.apple.com/documentation/backgroundtasks/bgprocessingtaskrequest; .../bgtaskscheduler; .../choosing-background-strategies-for-your-app | Đã kiểm trên trang; giới hạn thời gian, khóa Info.plist, GPU/ANE khi chạy nền [cần kiểm trên Mac] |
| 99 USD/năm | developer.apple.com/programs/whats-included/ | Đã kiểm trên trang |
| Xcode Cloud: 25 giờ/tháng kèm gói Developer | developer.apple.com/xcode-cloud/ | Đã kiểm trên trang |
| Runner `macos-15`, `macos-26` (arm64) | github.com/actions/runner-images | Đã kiểm trên trang; giá cho repo private [cần kiểm] |
| Mọi số P/R mục tiêu, thời gian, RAM, công, 1,25 tỷ phép | Tự đề xuất / n(n-1)/2 | Giả định, chưa đo |
| `PHAsset.burstIdentifier`, dung lượng video, `simctl addmedia`, XCTMetric, GRDB (giấy phép, phiên bản) | Chưa tra | [cần kiểm trên Mac] |
