# Ghi chú nội bộ: chính sách quyền riêng tư làm được, nhưng 4 việc phải xong trước khi đăng

| Ngày | Người lập | Trạng thái | Gửi |
|---|---|---|---|
| 06/12/2026 | Pháp chế (nv:security-phapche) | Dự thảo, ý kiến pháp lý chưa qua luật sư | Chủ máy |

## Tóm tắt

- Kết luận: làm được nếu có điều kiện. Thiết kế "xử lý trên máy, không thu thập" cho phép trả lời App Privacy là "không thu thập dữ liệu" và viết chính sách ngắn.
- Điều kiện trước khi đăng: (1) điền tên nhà phát triển và email hỗ trợ; (2) kiểm Privacy manifest (dev-lead vừa tạo, mục 3.2) và bản build khớp từng câu trong chính sách; (3) có URL công khai cho chính sách và liên kết trong app; (4) chủ máy quyết chủ thể đứng tên và phạm vi nước phát hành (mục 4).
- Rủi ro chính không nằm ở chữ trong chính sách mà ở chỗ lệch giữa chính sách và hành vi app. Mọi câu "không" trong chính sách phải đúng với bản build nộp.
- Khẳng định pháp lý trong file này chưa qua luật sư. Hai chỗ nêu rõ cần luật sư hoặc cơ quan xác nhận: mục 2.3 và 2.4.

## 1. Căn cứ pháp lý (đã tra kho 06/12/2026)

| Văn bản | Điều | Nội dung dùng | Hiệu lực | Mức kiểm |
|---|---|---|---|---|
| Luật 91/2025/QH15 | 2 | Xử lý DLCN gồm thu thập, phân tích, xóa...; bên kiểm soát là bên quyết định mục đích và phương tiện | 01/01/2026 | Nguyên văn thứ cấp, chưa đối chiếu Công báo |
| Luật 91 | 3 | Nguyên tắc đúng mục đích, lưu trữ phù hợp mục đích | như trên | như trên |
| Luật 91 | 4 | Quyền chủ thể: được biết, rút đồng ý, xem, xóa, khiếu nại; khoản 5 phải thực hiện kịp thời | như trên | như trên |
| Luật 91 | 9 | Đồng ý tự nguyện, biết rõ loại dữ liệu, mục đích, bên kiểm soát; theo từng mục đích; im lặng không là đồng ý | như trên | như trên |
| Luật 91 | 20, 21, 38 | Chuyển xuyên biên giới; hồ sơ đánh giá tác động trong 60 ngày; miễn cho doanh nghiệp nhỏ, siêu nhỏ, hộ kinh doanh với 3 ngoại lệ (xử lý DLCN nhạy cảm, số lượng lớn, dịch vụ xử lý) | như trên | như trên |
| Luật 91 | 24 khoản 2 | Người đại diện thực hiện quyền của trẻ em; trẻ từ đủ 07 tuổi cần đồng ý khi công bố đời tư | như trên | như trên |
| Luật 91 | 8 | Phạt tối đa 03 tỷ đồng cho vi phạm khác (tổ chức); cá nhân bằng một nửa; xuyên biên giới tối đa 5% doanh thu | như trên | như trên |
| NĐ 356/2025/NĐ-CP | 3, 4, 6, 41, 42 | Hình ảnh cá nhân là DLCN cơ bản; sinh trắc học là nhạy cảm; đồng ý phải kiểm chứng được, không mặc định; Điều 41 hướng dẫn Điều 38; thay NĐ 13/2023 từ 01/01/2026 | 01/01/2026 | Nguyên văn Công báo số 18 (kho) |
| NĐ 392/2026/NĐ-CP | Chương VII | Sửa NĐ 356 ở Điều 17 đến 20, 25, 26; không đụng Điều 3, 4, 6, 41 | 15/11/2026 | OCR, tham chiếu |

Ghi chú: yêu cầu nhắc NĐ 13/2023. Văn bản này đã hết hiệu lực từ 01/01/2026 (NĐ 356 Điều 42), nên chính sách dựa vào Luật 91 và NĐ 356. Chưa có văn bản hướng dẫn nào riêng cho xử lý hoàn toàn trên thiết bị. Kho không có Luật Trí tuệ nhân tạo 134/2025/QH15; Vision feature print là mô hình thị giác của Apple chạy trên máy, chưa xét luật này (cần kiểm nếu app mô tả mình là "AI").

## 2. Phân tích: app chạy trên máy có phải "xử lý dữ liệu cá nhân" không

2.1. Ảnh trong thư viện có thể chứa hình ảnh cá nhân (DLCN cơ bản, NĐ 356 Điều 3) và tình cờ chứa dữ liệu nhạy cảm (ví dụ ảnh giấy tờ, kết quả khám). App không trích sinh trắc học: mã nguồn 03_iOS không có phát hiện hay nhận diện khuôn mặt (tìm "face", "VNDetectFace" ngày 06/12/2026, không thấy). Câu "không nhận diện khuôn mặt" trong chính sách đúng ở thời điểm này; thêm tính năng đó thì phải sửa chính sách.

2.2. Về chữ, app có "xử lý" ảnh theo Điều 2 khoản 6 (phân tích, tổng hợp). Nhưng nhà phát triển không nhận, không truy cập, không lưu dữ liệu nào ngoài máy người dùng. Cách đọc thận trọng: coi nhà phát triển là bên quyết định mục đích và phương tiện (Điều 2 khoản 7) về thiết kế, vì vậy vẫn thông báo minh bạch (Điều 4 khoản 1 điểm a) và dựa vào hộp thoại cấp quyền của iOS làm hình thức đồng ý kiểm chứng được (Điều 9 khoản 3; NĐ 356 Điều 6). [Suy luận]

2.3. Hồ sơ đánh giá tác động (Luật 91 Điều 21, nộp trong 60 ngày kể từ ngày đầu xử lý): nếu nhà phát triển là bên kiểm soát thì có nghĩa vụ. Điều 38 miễn cho doanh nghiệp nhỏ, khởi nghiệp, hộ kinh doanh, doanh nghiệp siêu nhỏ, nhưng không nhắc "cá nhân", và có ngoại lệ "số lượng lớn chủ thể" (NĐ 356 Điều 41: từ 100 nghìn chủ thể trở lên). Chưa có hướng dẫn cho trường hợp cá nhân làm app chạy hoàn toàn trên máy. Cần luật sư hoặc cơ quan chuyên trách (Bộ Công an) xác nhận trước khi phát hành rộng ở Việt Nam. [Cần kiểm]

2.4. Chuyển xuyên biên giới (Điều 20): app không gửi dữ liệu ra ngoài máy nên không phát sinh từ phía app. Ảnh iCloud, thanh toán StoreKit do Apple xử lý theo quan hệ giữa người dùng và Apple; Điều 20 khoản 6 điểm c miễn khi chủ thể tự chuyển. Điều 20 khoản 1 điểm c ("dùng nền tảng ở ngoài lãnh thổ để xử lý DLCN thu thập tại Việt Nam") chưa có hướng dẫn về việc phân phối qua App Store; cần luật sư xác nhận cùng mục 2.3. [Suy luận]

2.5. Trẻ em (Điều 24): app không chủ động thu dữ liệu và đối tượng là phổ thông, nên chính sách chỉ nêu không thu dữ liệu của ai kể cả trẻ em. Không cần cơ chế đồng ý của cha mẹ khi không thu dữ liệu. Phát sinh nếu sau này thêm tài khoản hoặc gửi dữ liệu. [Suy luận]

2.6. Phạt: mức tối đa tại Điều 8 chỉ để biết quy mô. Mức phạt cụ thể từng hành vi nằm ở NĐ 330/2026 (kho có, không tra trong việc này). Rủi ro thực tế thấp khi app không thu dữ liệu, cao nếu chính sách nói "không thu" mà bản build lại gửi dữ liệu đi.

## 3. Đối chiếu yêu cầu Apple

Nguồn đọc ngày 06/12/2026: App Store Review Guidelines (https://developer.apple.com/app-store/review/guidelines/; công cụ đọc được 100.000 trong 114.387 ký tự, mục 5.1 nằm trong phần đã đọc), App Privacy details (https://developer.apple.com/app-store/app-privacy-details/), Manage app privacy (https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-privacy/).

| Yêu cầu Apple | Nội dung (trích ý từ trang) | Chính sách đáp ứng ở | Việc còn lại |
|---|---|---|---|
| 5.1.1(i) | Có liên kết chính sách trong App Store Connect và trong app; nêu dữ liệu thu thập và cách dùng; nêu cách lưu giữ, xóa; cách rút đồng ý và yêu cầu xóa | Mục 1, 3, 5, 9 | Thêm liên kết trong màn Cài đặt của app (dev) |
| 5.1.1(ii) | Chuỗi mô tả quyền (purpose string) phải mô tả đầy đủ việc dùng dữ liệu | Mục 2 khớp NSPhotoLibraryUsageDescription trong project.yml dòng 57 | Rà lại hai bản vi, en khi hoàn thiện |
| 5.1.1(iii) | Chỉ xin dữ liệu cần cho chức năng; ưu tiên bộ chọn ngoài tiến trình thay vì quyền Ảnh đầy đủ | Mục 2 giải thích quyền | Có thể bị hỏi khi duyệt: chuẩn bị ghi chú cho App Review rằng quét toàn thư viện là chức năng cốt lõi và đã hỗ trợ quyền một phần |
| 5.1.2(iv), (v), (vi) | Không dựng cơ sở dữ liệu từ Ảnh để dùng riêng hoặc bán; không liên hệ người từ dữ liệu Ảnh; dữ liệu từ API ảnh không dùng cho quảng cáo, khai thác theo mức sử dụng | Mục 5 | Không phải sửa. Chỉ mục cục bộ phục vụ quét lại, không rời máy |
| Điều khoản App Privacy | "Collect" là truyền dữ liệu ra khỏi máy để nhà phát triển hoặc đối tác truy cập lâu hơn mức cần phục vụ yêu cầu theo thời gian thực; xử lý chỉ trên máy không là thu thập | Tóm tắt, mục 5 | Xem mục 3.1 |
| Tránh nói sai | Chủ ứng dụng phải giữ câu trả lời App Privacy đúng, cập nhật khi đổi hành vi | Mục 10 | Mỗi lần thêm SDK hay gửi dữ liệu: sửa cả chính sách và App Privacy |

### 3.1. Gợi ý trả lời App Privacy trên App Store Connect

Trả lời: "No, we do not collect data from this app" (câu chữ trên trang Apple; không dùng cụm "Data Not Collected"). Khi chọn câu này không phải trả lời tiếp.

| Câu hỏi | Gợi ý | Lý do và điều kiện |
|---|---|---|
| Có thu thập dữ liệu từ app không | Không | Xử lý chỉ trên máy không là "collect" (Apple, App Privacy details). Đúng khi bản build không gửi gì ra ngoài |
| Photos or Videos | Không thu thập | Chỉ đọc và xử lý trên máy |
| Purchase History / Payment Info | Không thu thập | Apple: thông tin thanh toán nhập ngoài app và nhà phát triển không truy cập thì không phải khai. Với lịch sử mua qua StoreKit 2: trang Apple không nói rõ; kiểm giao dịch xác thực trên máy, không gửi máy chủ nên gợi ý "không" [Cần kiểm trên App Store Connect khi nộp] |
| Diagnostics, Usage Data | Không thu thập | Bản build chỉ dùng Logger cục bộ (BackgroundScan.swift:11). Không có MetricKit, Crashlytics, Firebase (tìm trong 03_iOS ngày 06/12/2026). Dữ liệu Apple tự thu qua App Analytics, Apple nói nhà phát triển không phải khai phần Apple thu |
| Tracking | Không | NSPrivacyTracking = false; không SDK quảng cáo |
| Identifiers, Contact Info, Location, Browsing... | Không thu thập | App không có tài khoản. Tìm 03_iOS ngày 06/12/2026: không có URLSession, URLRequest, Network framework; StoreKit chỉ ở Store/StoreService.swift, đọc Transaction.currentEntitlements trên máy. Kiểm lại ở bản nộp |
| Privacy Policy URL | Bắt buộc điền | Apple: bắt buộc cho app iOS |

### 3.2. Privacy manifest

Tệp 03_iOS/PhotoCleaner/Resources/PrivacyInfo.xcprivacy đã có (dev-lead tạo trong lúc làm việc này; lúc tìm đầu phiên chưa có). Nội dung đọc ngày 06/12/2026: NSPrivacyTracking = false; NSPrivacyTrackingDomains rỗng; NSPrivacyCollectedDataTypes rỗng; NSPrivacyAccessedAPITypes khai UserDefaults, lý do CA92.1. Khớp chính sách và câu trả lời App Privacy. Còn phải kiểm: tệp đã nằm trong target app (project.yml); nhóm timestamp tệp và dung lượng đĩa có bị gọi bởi mã app hoặc GRDB không. [Cần kiểm] Hai trang Apple về manifest (documentation/bundleresources/privacy-manifest-files và describing-use-of-required-reason-api) khi đọc chỉ trả về tiêu đề, không có nội dung; tên khóa và mã lý do trên lấy từ hiểu biết sẵn có, phải đối chiếu trang Apple hoặc báo cáo build của Xcode trên Mac. Lưu ý: kiểm tra manifest của gói GRDB phiên bản được ghim.

## 4. Điểm còn mở và việc chủ máy cần quyết

| # | Việc | Ai | Hạn gợi ý |
|---|---|---|---|
| 1 | Điền `[[LIEN_HE]]` ở hai phần: tên nhà phát triển (tên cá nhân hay tên thương hiệu) và một email hỗ trợ dùng chung, không dùng email cá nhân hằng ngày | Chủ máy | Trước M4 |
| 2 | Chủ thể đứng tên: cá nhân hay pháp nhân. Ảnh hưởng mục 2.3 (Điều 38) và tên người bán trên App Store. Chính sách không nêu tên OSP | Chủ máy; luật sư xác nhận nếu phát hành rộng ở Việt Nam | Trước nộp App Review |
| 3 | Nơi đăng URL chính sách, công khai, không cần đăng nhập (trang web riêng hoặc GitHub Pages của hatvott). Đăng và tạo repo chỉ khi chủ máy duyệt từng lần | Chủ máy | Trước M4 |
| 4 | Bỏ hay giữ câu về sao lưu: thiết kế nói chỉ mục loại khỏi sao lưu iCloud, nhưng mã còn `TODO(Mac)` đặt isExcludedFromBackup (IndexStore.swift:51). Bản v1 không có câu này; chỉ thêm khi mã đã làm và kiểm trên máy | Dev, sau khi build trên Mac | M2 |
| 5 | Phạm vi nước phát hành. Phát hành toàn cầu thì người dùng EU/Anh có thể áp dụng luật nước họ; chính sách này chưa phân tích GDPR vì app không thu dữ liệu, chỉ ghi chú rủi ro thấp. [Suy luận] | Chủ máy | Trước nộp App Review |
| 6 | Xếp hạng độ tuổi và nhóm đối tượng (không chọn Kids Category). Chính sách đã viết phù hợp đối tượng phổ thông | Chủ máy | Khi nộp |
| 7 | Cam kết "không quảng cáo, không SDK" gắn chặt với mô hình đã duyệt (miễn phí xóa 50 ảnh mỗi ngày và mua một lần). Nếu quay lại AdMob (phương án thay), phải viết lại chính sách, App Privacy, manifest và thêm cơ chế đồng ý theo dõi | Chủ máy, pháp chế | Khi đổi mô hình |
| 8 | Luật sư soát bản chính thức, nhất là mục 2.3, 2.4, và câu "trả lời trong thời hạn pháp luật quy định" ở mục 9 | Chủ máy mời luật sư | Trước đăng |
| 9 | Liên kết chính sách trong Cài đặt của app và hai bản ngôn ngữ vi, en | Dev | M3, M4 |
| 10 | Đối chiếu Luật 91 với Công báo (hiện dùng nguyên văn thứ cấp) và xem có văn bản sửa đổi mới sau 06/12/2026 | Pháp chế | Trước đăng |

## 5. Câu trong chính sách và cách kiểm trước khi đăng

| Câu cam kết | Kiểm bằng |
|---|---|
| Không gửi ảnh, bản thu nhỏ, kết quả ra ngoài; không có máy chủ | Rà mã: không có gọi mạng; chạy bản build với công cụ giám sát mạng trên Mac [cần kiểm trên Mac/CI] |
| Không nhận diện khuôn mặt | Tìm mã Vision request ở bản nộp |
| Gỡ app xóa hết dữ liệu | Kiểm không ghi ra Keychain hay thư mục dùng chung |
| Ảnh xóa vào "Đã xóa gần đây", 30 ngày | Do iOS quản lý; mã dùng `PHAssetChangeRequest.deleteAssets` (đề xuất kiến trúc); thời hạn 30 ngày là quy tắc hiện hành của iOS, chưa kiểm trang Apple trong việc này [Cần kiểm] |
| Chỉ lưu danh sách: mã ảnh, mã băm, đặc trưng, độ nét, ngày chụp, cài đặt, bộ đếm | Đối chiếu IndexStore.swift:60 trở xuống khi mã chốt |

## Nguồn và trạng thái số

| Nội dung | Nguồn | Trạng thái |
|---|---|---|
| Luật 91/2025/QH15 | 00_Kho_tri_thuc/Phap_luat/Luat_91_2025.md và _nguyen_van/Luat_91_2025_nguyenvan.md (luatminhkhue.vn, tải 05/12/2026) | Tham chiếu, chưa đối chiếu Công báo |
| NĐ 356/2025/NĐ-CP | ND_356_2025.md và nguyên văn Công báo số 18 (kho) | Kiểm chứng nguyên văn |
| NĐ 392/2026/NĐ-CP | ND_392_2026.md (OCR) | Tham chiếu |
| Hành vi app (không máy chủ, chỉ mục, UserDefaults, StoreKit) | Lời giao việc 06/12/2026; NOTES.md; TASKS.md dòng 27; mã 03_iOS chưa build | Thiết kế đã duyệt, chưa kiểm trên Mac |
| Apple: Review Guidelines 5.1 | https://developer.apple.com/app-store/review/guidelines/ (truy cập 06/12/2026) | Kiểm chứng |
| Apple: App Privacy details | https://developer.apple.com/app-store/app-privacy-details/ (06/12/2026) | Kiểm chứng |
| Apple: Manage app privacy | https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-privacy/ (06/12/2026) | Kiểm chứng |
| Apple: Privacy manifest, required reason API | https://developer.apple.com/documentation/bundleresources/privacy-manifest-files (06/12/2026, trang không trả nội dung) | Cần kiểm |

Skill đã dùng: không (tra kho và đọc nguồn trực tiếp).
