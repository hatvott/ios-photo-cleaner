# Checklist thử ECleanup AI trên Mac + iPhone (v1)

Trạng thái: dự thảo, 06/12/2026. Mã chưa build; chưa có kết quả nào. Mọi dòng để trống, người thử điền "Đạt" hoặc "Không" sau dấu —.
Nguồn: `Huong_dan_build_tren_Mac_20261206.md`, `03_iOS/README.md` (43 TODO(Mac)), `Store/TICH_HOP.md`, chuỗi trong `Localizable.xcstrings` (bản vi). Chuỗi trong ngoặc kép là chữ hiện trên màn hình bản tiếng Việt.

Cách điền: viết Đạt hoặc Không thay cho "Đạt/Không". Dòng "Không" ghi thêm 1 câu thấy gì, chụp ảnh màn hình. Dòng không làm được ghi "chưa kiểm" và lý do. `[TODO n]` là số TODO(Mac) trong README.

Lưu ý: đợt này chỉ thử một lần, nên làm theo thứ tự. Build lỗi ở Bước 4 thì dừng, gửi `build_log.txt` cho dev rồi mới làm tiếp.


## Giai đoạn 0 — Build trên Mac (Terminal)

- Bước 1 — `cd 03_iOS/Packages/PhotoCleanerCore && swift test 2>&1 | tee ~/core_test_log.txt` → mọi test pass; ghi số test (kỳ vọng 51) [TODO 1] — Đạt/Không
- Bước 2 — `xcodegen --version` → từ 2.38 trở lên; `xcodegen generate` không báo lỗi [TODO 33] — Đạt/Không
- Bước 3 — Xcode tải được GRDB (tag 6.29.0) khi resolve package → không báo lỗi tải gói [TODO 2] — Đạt/Không
- Bước 4 — `xcodebuild build ... -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO` → dòng cuối `BUILD SUCCEEDED`; lỗi thì giữ `build_log.txt` [TODO 1, 30, 31] — Đạt/Không
- Bước 5 — Target PhotoCleaner > Build Phases > Copy Bundle Resources → có `Localizable.xcstrings`, `PrivacyInfo.xcprivacy`, `en.lproj/InfoPlist.strings`, `vi.lproj/InfoPlist.strings`, `thresholds.json`; KHÔNG có `Products.storekit` [TODO 33] — Đạt/Không
- Bước 6 — Scheme PhotoCleaner > Run > Options → StoreKit Configuration trỏ `Store/Products.storekit`; không có thì chọn tay [TODO 33] — Đạt/Không
- Bước 7 — `xcodebuild test ... -destination 'platform=iOS Simulator,name=iPhone 16'` → `DeletionQuotaTests` (10 ca) và `IndexStoreTests` pass, gồm `testMigrationV2KeepsV1DataAndAddsDefaults` [TODO 1, 9, 39] — Đạt/Không
- Bước 8 — Ghi số cảnh báo biên dịch (concurrency, `MagnificationGesture` lỗi thời) vào log gửi dev → chỉ ghi nhận, không tính lỗi [TODO 3, 35] — Đạt/Không

## Giai đoạn 1 — Simulator (iPhone 16, tiếng Việt)

Chuẩn bị: kéo ảnh vào cửa sổ Simulator (có vài cặp ảnh giống hệt, 1 ảnh chụp màn hình, 1 video, thêm 60 ảnh bất kỳ để thử hạn mức). Chụp ảnh màn hình khi lỗi.

*Màn Giới thiệu và Xin quyền*

- Bước 9 — Gỡ app, Run mới, máy tiếng Việt → trang 1 "Giải phóng dung lượng iPhone", nút "Tiếp tục", chấm trang — Đạt/Không
- Bước 10 — Bấm "Tiếp tục" → trang 2 "Riêng tư ngay từ thiết kế"; vuốt ngang cũng đổi trang — Đạt/Không
- Bước 11 — Bấm "Tiếp tục" lần nữa → trang 3 "Cho phép truy cập ảnh", nút "Cho phép truy cập ảnh", nút "Tiếp tục" biến mất — Đạt/Không
- Bước 12 — Thoát app khi đang ở trang 3, mở lại → vào thẳng trang 3, không xem lại trang 1-2 — Đạt/Không
- Bước 13 — Màn hình chính iOS → tên dưới icon là "ECleanup AI" [TODO 34] — Đạt/Không
- Bước 14 — Bấm "Cho phép truy cập ảnh" → hộp hệ thống tiếng Việt, nội dung "Ứng dụng cần truy cập thư viện ảnh để tìm ảnh trùng..." [TODO 34] — Đạt/Không
- Bước 15 — Chọn "Không cho phép" → trang 3 hiện "Quyền truy cập ảnh đang tắt. Hãy bật trong Cài đặt, mục Ảnh." và nút "Mở Cài đặt" — Đạt/Không
- Bước 16 — Bấm "Mở Cài đặt" → mở trang cài đặt của app; bật "Toàn bộ ảnh" rồi quay lại app → tự vào Dashboard, không phải khởi động lại — Đạt/Không

## Dashboard (Simulator)

- Bước 17 — Vừa có quyền, chưa quét → tiêu đề "ECleanup AI", biểu tượng bánh răng, dòng "Quét thư viện để tìm ảnh trùng, ảnh mờ...", dòng "Lần quét đầu có thể mất nhiều thời gian...", nút "Bắt đầu quét"; chưa có thanh "Xem lại và xóa" — Đạt/Không
- Bước 18 — Mở app khi đã cấp quyền, chưa quét lần nào → không tự quét [TODO 37] — Đạt/Không
- Bước 19 — Bấm "Bắt đầu quét" → "Đang chuẩn bị…" rồi "Đang quét ảnh…", thanh tiến độ, "Đã quét: x/y ảnh", nút "Dừng quét"; có thể có "Đang đo dung lượng video…" — Đạt/Không
- Bước 20 — Bấm "Dừng quét" giữa chừng → "Đã dừng quét. Tiến độ được giữ lại.", nút đổi thành "Quét tiếp" — Đạt/Không
- Bước 21 — Bấm "Quét tiếp" → số "Đã quét" tiếp tục từ mức cũ, không về 0 — Đạt/Không
- Bước 22 — Chờ quét xong → "Đang gom nhóm kết quả…" rồi hiện "Có thể giải phóng" kèm số dung lượng; nút đổi thành "Quét lại"; dòng "Lần quét đầy đủ gần nhất: …" — Đạt/Không
- Bước 23 — Mục "Có thể dọn" → đủ 6 thẻ: Ảnh trùng, Ảnh giống nhau, Ảnh mờ, Ảnh chụp màn hình, Ảnh chụp màn hình cũ, Video lớn; thẻ có kết quả hiện "N nhóm" (trùng, giống) / "N ảnh" / "N video" và dung lượng; thẻ trống hiện "Không có", xám, không bấm được — Đạt/Không
- Bước 24 — Cuối mục có dòng "Ảnh sát ngưỡng, ảnh yêu thích và bản cắt/xoay không bao giờ được tự chọn." — Đạt/Không
- Bước 25 — Mục "Độ phủ" → "Ảnh đã quét x / y"; chưa có iCloud/lỗi đọc thì không hiện "Chỉ có trên iCloud, chưa quét" và "Không đọc được" — Đạt/Không
- Bước 26 — Có video hoặc mục chưa đo dung lượng → số ghi "Khoảng …" và dòng "Một số dung lượng chỉ là ước tính cho đến khi đo xong." [TODO 13, 14] — Đạt/Không
- Bước 27 — Cuối Dashboard (bản chưa mua) → "Bản miễn phí: còn 50/50 lượt xóa hôm nay", nút "Mở khóa dọn không giới hạn" mở Paywall, dòng "Giới hạn ngày chỉ tính ảnh xóa bằng app này." — Đạt/Không
- Bước 28 — Kill app sau khi quét xong, mở lại → kết quả dựng lại sau vài giây, không quét đôi (không thấy tiến độ chạy hai lần) [TODO 37] — Đạt/Không
- Bước 29 — Trong lúc quét, bấm "Cài đặt" rồi quay lại → tiến độ vẫn chạy, nút vẫn là "Dừng quét" — Đạt/Không

## Màn danh sách theo loại (Category)

- Bước 30 — Dashboard > bấm "Ảnh trùng" → tiêu đề "Ảnh trùng", mô tả "Ảnh trông giống hệt nhau. Ảnh tốt nhất trong mỗi nhóm được đánh dấu Giữ.", các thẻ "Nhóm 1", "N ảnh", dung lượng, lưới ảnh — Đạt/Không
- Bước 31 — Mỗi nhóm trùng → đúng 1 ảnh có nhãn "Giữ" kèm lý do dưới ảnh ("Độ phân giải cao nhất", "Nét nhất", "Mới hơn", "Dung lượng lớn hơn" hoặc "Yêu thích") — Đạt/Không
- Bước 32 — Tìm ảnh vùng biên (gần ngưỡng, xoay, bản cắt) → có nhãn "Xem kỹ"; ảnh này không tự chọn; không có ảnh loại này thì ghi "chưa kiểm" [TODO 7, 21] — Đạt/Không
- Bước 33 — Chạm 1 ô ảnh → viền đỏ, dấu tích; thanh dưới hiện "Đã chọn 1", "Giải phóng …", nút "Xem lại"; chạm lại → bỏ chọn, thanh biến mất — Đạt/Không
- Bước 34 — Bấm biểu tượng (…) góc phải > "Chọn theo gợi ý" → ảnh gợi ý được chọn, ảnh "Giữ", "Xem kỹ", yêu thích không bị chọn — Đạt/Không
- Bước 35 — Menu > "Chọn tất cả trừ ảnh giữ" → mọi ảnh trừ ảnh "Giữ" được chọn — Đạt/Không
- Bước 36 — Menu > "Bỏ chọn hết" → không còn ô nào chọn, thanh dưới biến mất — Đạt/Không
- Bước 37 — Mở "Ảnh mờ", "Ảnh chụp màn hình", "Video lớn" → lưới phẳng không chia nhóm; menu có "Chọn tất cả" (không có "trừ ảnh giữ"); ô video hiện thời lượng — Đạt/Không
- Bước 38 — Mở "Ảnh giống nhau" → mô tả "Ảnh chụp liên tiếp, trông gần giống nhau. App không tự chọn..."; "Chọn theo gợi ý" không chọn ảnh nào — Đạt/Không
- Bước 39 — Bấm "Xem lại" ở thanh dưới → mở màn "Xem lại trước khi xóa" — Đạt/Không

## Màn xem ảnh lớn (Viewer)

- Bước 40 — Bấm biểu tượng phóng to ở góc ô ảnh → mở ảnh lớn nền đen, có nút X, dòng "1/N", dung lượng · kích thước · ngày chụp — Đạt/Không
- Bước 41 — Vuốt ngang khi chưa phóng → chuyển ảnh trước/sau, số thứ tự đổi, nút chọn đổi theo ảnh [TODO 35] — Đạt/Không
- Bước 42 — Chụm hai ngón (Simulator: giữ Option, kéo) → phóng to tối đa 5 lần, kéo để xem góc; thả về nhỏ hơn 1 thì tự về giữa [TODO 35] — Đạt/Không
- Bước 43 — Chạm đôi → phóng 2,5 lần; chạm đôi lần nữa → về vừa khung [TODO 35] — Đạt/Không
- Bước 44 — Bấm "Chọn để xóa" → nút đổi thành "Bỏ chọn" màu đỏ; đóng bằng X → ô ảnh ngoài lưới đã chọn — Đạt/Không
- Bước 45 — Ảnh chỉ có trên iCloud (chỉ thử được ở Bước 106 trên iPhone thật; Simulator ghi "chưa kiểm") → biểu tượng iCloud gạch chéo, "Ảnh này chỉ có trên iCloud hoặc không nạp được." [TODO 11] — Đạt/Không

## Màn Xem lại trước khi xóa (Review)

- Bước 46 — Chọn vài ảnh, Dashboard > thanh "Xem lại và xóa N mục" (kèm "Giải phóng …") → mở "Xem lại trước khi xóa": "Đã chọn N mục", lưới ảnh, ghi chú "Chạm vào ảnh để bỏ chọn. Ảnh đã xóa nằm trong "Đã xóa gần đây" 30 ngày..." — Đạt/Không
- Bước 47 — Chạm 1 ảnh trong Review → bỏ chọn, ảnh biến khỏi lưới, số mục và dung lượng giảm — Đạt/Không
- Bước 48 — Chọn hết ảnh của 1 nhóm trùng (kể cả ảnh Giữ) → hiện "1 nhóm đang bị chọn hết ảnh. Xóa sẽ mất mọi bản sao." và nút "Giữ lại một ảnh mỗi nhóm" — Đạt/Không
- Bước 49 — Bấm "Giữ lại một ảnh mỗi nhóm" → cảnh báo biến mất, mỗi nhóm còn ảnh Giữ không bị chọn — Đạt/Không
- Bước 50 — Bấm "Xóa N mục" (N không quá số còn lại hôm nay) → hộp "Xóa N mục?", nội dung "Ảnh được chuyển vào "Đã xóa gần đây" và giữ 30 ngày. iOS sẽ hỏi xác nhận thêm một lần nữa.", nút "Xóa", "Hủy" — Đạt/Không
- Bước 51 — Bấm "Hủy" ở hộp của app → không xóa, "Đã xóa hôm nay" ở Cài đặt không đổi — Đạt/Không
- Bước 52 — Bấm "Xóa" rồi từ chối ở hộp hệ thống iOS → ảnh còn nguyên, không hiện "Xong", "Đã xóa hôm nay" không đổi [TODO 39] — Đạt/Không
- Bước 53 — Bấm "Xóa" rồi cho phép ở hộp iOS → hộp "Xong": "Đã xóa N. Khoảng … sẽ được giải phóng sau khi dọn "Đã xóa gần đây"." cùng hướng dẫn mở Ảnh > Album > Đã xóa gần đây; bấm "OK" → quay về, mục đã xóa biến khỏi kết quả; ảnh nằm trong "Đã xóa gần đây" của app Ảnh [TODO 39] — Đạt/Không
- Bước 54 — Sau khi xóa, Cài đặt > "Đã xóa hôm nay (bản miễn phí)" tăng đúng N — Đạt/Không

## Hạn mức 50 ảnh/ngày (Simulator, bản chưa mua)

- Bước 55 — Chọn 60 ảnh, bấm "Xóa 60 mục" → Review có dòng "Bản miễn phí: 50 lượt xóa... Bạn đã chọn 60."; hộp "Giới hạn miễn phí trong ngày": "Bạn đã chọn 60 nhưng bản miễn phí hôm nay chỉ cho xóa thêm 50..." với nút "Xóa 50 mục lớn nhất", "Mở khóa dọn không giới hạn", "Hủy" [TODO 39] — Đạt/Không
- Bước 56 — Bấm "Hủy" ở hộp giới hạn → không xóa gì, lựa chọn giữ nguyên — Đạt/Không
- Bước 57 — Bấm "Xóa 50 mục lớn nhất" rồi cho phép ở hộp iOS → xóa đúng 50 mục dung lượng lớn nhất; hộp "Xong" có thêm "Còn chọn: 10. Lượt xóa miễn phí còn lại hôm nay: 0." [TODO 39] — Đạt/Không
- Bước 58 — Còn 0 lượt, chọn thêm ảnh, bấm "Xóa" → hiện thẳng Paywall, không có hộp xác nhận [TODO 39] — Đạt/Không
- Bước 59 — Trường hợp 45/50 đã xóa, chọn 10 → hộp giới hạn đề nghị "Xóa 5 mục lớn nhất" (N = số còn lại) — Đạt/Không
- Bước 60 — Bấm "Mở khóa dọn không giới hạn" trong hộp giới hạn → mở Paywall, chưa xóa gì — Đạt/Không

## Paywall và StoreKit cục bộ (Simulator, Run bằng scheme có Products.storekit)

- Bước 61 — Mở Paywall từ Dashboard, Cài đặt hoặc hộp giới hạn → tiêu đề "Mở khóa dọn không giới hạn", "Hôm nay bạn còn xóa được N ảnh trên bản miễn phí.", 4 dòng lợi ích, nút "Mở khóa với giá …", "Khôi phục giao dịch", liên kết chính sách/điều khoản, nút X góc phải — Đạt/Không
- Bước 62 — Nút mua hiện giá từ Products.storekit (không phải "Mở khóa" trơn, không có "Thử tải lại giá") → có giá; nếu chỉ có "Mở khóa" + "Thử tải lại giá" thì ghi "Không" kèm log [TODO 42] — Đạt/Không
- Bước 63 — Bấm X → đóng Paywall, quay lại màn trước, lựa chọn xóa giữ nguyên — Đạt/Không
- Bước 64 — Bấm mua rồi hủy ở bảng StoreKit → không mở khóa, không hiện lỗi "Có lỗi xảy ra" — Đạt/Không
- Bước 65 — Bấm mua và xác nhận → "Đã mở khóa. Cảm ơn bạn đã ủng hộ!", Paywall tự đóng sau khoảng 1 giây; ảnh chưa bị xóa, lựa chọn còn nguyên (mua xong không tự xóa) — Đạt/Không
- Bước 66 — Sau khi mua → Dashboard mất mục "Bản miễn phí..."; Cài đặt hiện "Đã mở khóa. Cảm ơn bạn đã ủng hộ!"; chọn trên 50 ảnh bấm "Xóa" → không có hộp giới hạn — Đạt/Không
- Bước 67 — Debug > StoreKit > Manage Transactions > hoàn tiền (Refund) → app trở lại bản miễn phí (có thể cần mở lại app); ghi hành vi thật — Đạt/Không
- Bước 68 — Xóa giao dịch, mở Paywall, chọn Manage Transactions đặt giao dịch ở trạng thái pending → hiện "Giao dịch đang chờ duyệt. App sẽ tự mở khóa khi được duyệt."; duyệt xong thì tự mở khóa — Đạt/Không
- Bước 69 — Sau khi có giao dịch, xóa dữ liệu app rồi bấm "Khôi phục giao dịch" (Cài đặt hoặc Paywall) → hiện "Đang khôi phục…", rồi mở khóa; không có giao dịch thì không báo mở khóa sai — Đạt/Không
- Bước 70 — Liên kết "Chính sách quyền riêng tư" và "Điều khoản sử dụng" → mở được trình duyệt; ghi nhận hiện vẫn là địa chỉ placeholder `example.com` (cần thay trước khi nộp App Store) [TODO 41] — Đạt/Không

## Cài đặt (Simulator)

- Bước 71 — Dashboard > bánh răng → màn "Cài đặt" có các mục: Mua, Phát hiện, Quyền riêng tư, Dữ liệu, Giới thiệu — Đạt/Không
- Bước 72 — Mục "Mua" (chưa mua) → "Đã xóa hôm nay (bản miễn phí)" dạng "x / 50", "Mở khóa dọn không giới hạn", "Khôi phục giao dịch", chú thích "Mua một lần, không thuê bao, không quảng cáo." — Đạt/Không
- Bước 73 — "Dung lượng video lớn" → chọn được 25 / 50 / 100 / 250 / 500 MB; đổi giá trị thì kết quả "Video lớn" dựng lại và lựa chọn đặt về gợi ý [TODO 43] — Đạt/Không
- Bước 74 — "Tuổi ảnh chụp màn hình cũ" → chọn được 7 / 14 / 30 / 60 / 90 ngày ("N ngày"); đổi giá trị thì số ở "Ảnh chụp màn hình cũ" thay đổi theo [TODO 43] — Đạt/Không
- Bước 75 — Đổi ngưỡng khi đang quét → không treo, không crash; ghi trải nghiệm thật [TODO 43] — Đạt/Không
- Bước 76 — Khi đang quét → nút "Xóa chỉ mục và quét lại" bị tắt, hiện "Hãy dừng quét trước." — Đạt/Không
- Bước 77 — Khi không quét, bấm "Xóa chỉ mục và quét lại" → hộp "Xóa chỉ mục và quét lại?" với "Thao tác này chỉ xóa dữ liệu phân tích của app. Ảnh của bạn không bị đụng tới..."; bấm "Xóa chỉ mục" → Dashboard về trạng thái chưa quét ("Bắt đầu quét"), số ảnh trong app Ảnh không đổi — Đạt/Không
- Bước 78 — Mục "Giới thiệu" > "Phiên bản" → hiện dạng "1.0 (1)", không phải "? (?)" [TODO 33] — Đạt/Không
- Bước 79 — Mục "Quyền riêng tư" → hai liên kết và chú thích "Ảnh được phân tích ngay trên máy và không bao giờ tải lên..." — Đạt/Không

## Ngôn ngữ, chế độ tối, cỡ chữ, VoiceOver (Simulator)

- Bước 80 — Máy tiếng Việt, đi qua mọi màn ở trên → không còn chuỗi tiếng Anh; ghi lại từng chuỗi sót kèm màn [TODO 32] — Đạt/Không
- Bước 81 — Máy English, đi qua mọi màn → chuỗi tiếng Anh đúng; số nhiều đúng ("1 photo"/"2 photos", "1 group"/"2 groups", "1 video"/"2 videos") [TODO 32] — Đạt/Không
- Bước 82 — Hộp xin quyền ảnh và tên app dưới icon đổi theo ngôn ngữ máy (vi/en) [TODO 34] — Đạt/Không
- Bước 83 — Chế độ tối: Giới thiệu, Dashboard, Category, Review, Paywall, Cài đặt → chữ đọc rõ, không nền trắng sót, ô ảnh viền đỏ nhìn rõ; chụp ảnh từng màn [TODO 40] — Đạt/Không
- Bước 84 — Cỡ chữ lớn nhất (Trợ năng > Cỡ chữ lớn hơn, kéo hết cỡ) → Dashboard, Category, Review, Paywall, Cài đặt không cắt chữ, số dung lượng lớn không tràn, nút "Xóa"/"Xem lại" vẫn bấm được, lưới ảnh tự giảm số cột; chụp ảnh [TODO 40] — Đạt/Không
- Bước 85 — VoiceOver trên ô ảnh (Accessibility Inspector hoặc máy thật) → đọc mô tả ảnh, giá trị "Chưa chọn"/"Đã chọn để xóa", gợi ý "Chạm đúp để chọn hoặc bỏ chọn.", có hành động "Xem ảnh lớn" [TODO 40] — Đạt/Không
- Bước 86 — VoiceOver trên Dashboard và Category → mỗi thẻ loại đọc gộp tên + số lượng + dung lượng; "Nhóm N" là tiêu đề; nút bánh răng đọc "Cài đặt", nút (…) đọc "Tùy chọn chọn ảnh" [TODO 40] — Đạt/Không
- Bước 87 — Quét cùng bộ ảnh trên Simulator rồi so với iPhone thật (Bước 97) → ghi số nhóm hai bên; lệch lớn thì báo dev vì Simulator chạy Vision bằng CPU [TODO 19] — Đạt/Không

## Giai đoạn 2 — iPhone thật

Sao lưu ảnh (iCloud hoặc máy tính) trước khi thử xóa. Chỉ xóa ảnh bản sao hoặc ảnh bạn chấp nhận mất. Cắm sạc khi quét lần đầu.

- Bước 88 — Ghi model iPhone, bản iOS, bản Xcode, dung lượng trống; chọn Personal Team, cắm máy, bật Chế độ nhà phát triển, Run → app mở được trên máy; lần đầu báo chưa tin cậy thì tin cậy Apple ID [TODO 4] — Đạt/Không
- Bước 89 — Xóa app, cài lại, máy tiếng Việt → Giới thiệu hiện đúng 3 trang như phần Simulator; hộp xin quyền tiếng Việt — Đạt/Không
- Bước 90 — Chọn "Toàn bộ ảnh" → vào Dashboard, nút "Bắt đầu quét" bấm được — Đạt/Không
- Bước 91 — Từ chối quyền, mở lại app → "Quyền truy cập ảnh đang tắt..." + "Mở Cài đặt"; mở Cài đặt iPhone, bật quyền, quay lại → tự vào Dashboard — Đạt/Không
- Bước 92 — Đặt hạn chế (Thời gian sử dụng > Quyền riêng tư & nội dung > Ảnh > Không cho thay đổi), nếu đặt được → trang quyền hiện "Quyền truy cập ảnh bị hạn chế trên máy này, ví dụ do Thời gian sử dụng hoặc cấu hình thiết bị..." và KHÔNG có nút "Mở Cài đặt"; không đặt được thì ghi "chưa kiểm" — Đạt/Không

## Quét thư viện thật

- Bước 93 — Ghi trong app Ảnh (tab Thư viện, cuối trang): số ảnh ___ , số video ___; bấm "Bắt đầu quét", bấm giờ đến khi hiện "Có thể giải phóng" → ghi thời gian vào bảng số đo [TODO 25] — Đạt/Không
- Bước 94 — Trong lúc quét lần đầu → tiến độ "Đã quét: x/y ảnh" tăng đều, app không đơ, cuộn Dashboard mượt, "Dừng quét" phản hồi trong vài giây [TODO 25] — Đạt/Không
- Bước 95 — Theo dõi RAM bằng Xcode Debug Navigator (hoặc Instruments) → ghi RAM đỉnh vào bảng; app không bị hệ thống tắt giữa chừng [TODO 25] — Đạt/Không
- Bước 96 — Máy nóng (sờ máy hoặc Cài đặt) → nếu app tạm dừng hiện "Máy đang nóng nên đã tạm dừng quét. Tiến độ được giữ lại." và nút "Quét tiếp"; ghi thời điểm, số ảnh đã quét, không nóng thì ghi "không xảy ra" [TODO 25] — Đạt/Không
- Bước 97 — Quét xong → mở lần lượt 6 loại, ghi số nhóm/ảnh/video vào bảng; thẻ "Ảnh trùng", "Ảnh giống nhau" hiện số nhóm — Đạt/Không
- Bước 98 — Mở 10 nhóm "Ảnh trùng" ngẫu nhiên → ghi số nhóm thật sự là ảnh trùng; mở 10 ảnh "Ảnh mờ" → ghi số ảnh thật sự mờ [TODO 29] — Đạt/Không
- Bước 99 — Ảnh chụp liên tiếp (burst) và Live Photo → ghi có vào "Ảnh giống nhau"/"Ảnh trùng" như mong đợi không [TODO 10] — Đạt/Không
- Bước 100 — Có ảnh bạn tự xoay 90 độ hoặc cắt viền từ ảnh gốc → nhóm hiện "Cùng một ảnh nhưng khác hướng xoay. Hãy xem kỹ." hoặc "Có vẻ là bản cắt của ảnh khác. Hãy xem kỹ.", có nhãn "Xem kỹ", không tự chọn [TODO 7, 21] — Đạt/Không
- Bước 101 — Ảnh dọc, ảnh chụp ngang, ảnh có chữ → ở lưới và ảnh lớn đều hiển thị đúng chiều, không bị xoay ngang [TODO 12] — Đạt/Không
- Bước 102 — "Video lớn" → mở 5 video lớn nhất, so dung lượng với "Thông tin" của video trong app Ảnh; video quay chậm hoặc đã chỉnh sửa ghi "Khoảng" thì không sao, ghi các video lệch [TODO 13, 14] — Đạt/Không
- Bước 103 — Thư viện từ 20.000 ảnh trở lên (nếu có): mở loại có nhiều nhóm → cuộn mượt, mở màn dưới 3 giây; ghi thời gian [TODO 36] — Đạt/Không

## iCloud và tắt mạng

- Bước 104 — Nếu iPhone bật "Tối ưu hóa dung lượng" → "Độ phủ" hiện "Chỉ có trên iCloud, chưa quét" với số lớn hơn 0 và chú thích về việc app không dùng mạng cho ảnh [TODO 11, 15] — Đạt/Không
- Bước 105 — Bật chế độ máy bay, "Quét lại" → quét không treo; ảnh iCloud tính vào "Chỉ có trên iCloud, chưa quét"; ghi thời gian quét thêm so với có mạng [TODO 11] — Đạt/Không
- Bước 106 — Mở ảnh chỉ có trên iCloud ở màn xem ảnh lớn (khi tắt mạng) → "Ảnh này chỉ có trên iCloud hoặc không nạp được."; ô ảnh trong lưới không quay mãi quá 30 giây [TODO 11] — Đạt/Không
- Bước 107 — Có mạng, tải vài ảnh gốc về máy trong app Ảnh, mở lại app → quét tăng dần; số "Chỉ có trên iCloud" giảm [TODO 22] — Đạt/Không

## Quyền Limited (Chọn ảnh) trên máy thật

- Bước 108 — Cài đặt iPhone > ECleanup AI > Ảnh > "Ảnh đã chọn" > chọn đúng 10 ảnh; mở app → Dashboard có thẻ "Quyền truy cập ảnh có giới hạn": "Bạn đã cho phép 10 mục...", nút "Chọn thêm ảnh" và "Cho phép toàn quyền" [TODO 38] — Đạt/Không
- Bước 109 — Cấp 10 ảnh, bấm "Bắt đầu quét" → "Độ phủ": "Ảnh đã quét 10 / 10", "Bạn đã cho phép 10"; không có ảnh nào ngoài 10 ảnh trong kết quả [TODO 38] — Đạt/Không
- Bước 110 — Lúc xin quyền lần đầu chọn "Chọn ảnh" → không kẹt ở trang quyền, vào Dashboard có thẻ Limited — Đạt/Không
- Bước 111 — Bấm "Chọn thêm ảnh", thêm 5 ảnh → "Bạn đã cho phép 15", quét tăng dần lên 15 [TODO 27] — Đạt/Không
- Bước 112 — Bấm "Chọn thêm ảnh", không đổi gì, bấm Xong → không lỗi, số giữ nguyên [TODO 27] — Đạt/Không
- Bước 113 — Bấm "Chọn thêm ảnh", bỏ 5 ảnh khỏi vùng cho phép → số giảm, ảnh bị bỏ biến khỏi kết quả sau khi liệt kê lại [TODO 27] — Đạt/Không
- Bước 114 — Bấm "Cho phép toàn quyền" → mở Cài đặt iPhone; chọn "Toàn bộ ảnh", quay lại → thẻ Limited biến mất, quét tiếp toàn thư viện — Đạt/Không

## Xóa và hạn mức trên máy thật

- Bước 115 — Chọn 3 ảnh bản sao, Xem lại > Xóa > Xóa → hộp iOS xác nhận; cho phép → ảnh vào "Đã xóa gần đây" trong app Ảnh; "Đã xóa hôm nay" tăng 3 [TODO 39] — Đạt/Không
- Bước 116 — Dọn "Đã xóa gần đây" trong app Ảnh, so dung lượng trống (Cài đặt > Cài đặt chung > Dung lượng iPhone) trước/sau với số "Khoảng …" trong hộp "Xong" → ghi cả hai số vào bảng — Đạt/Không
- Bước 117 — Để Dashboard mở qua 00:00 (hoặc đổi ngày giờ hệ thống) → "còn x/50" về 50/50; ghi màn có tự cập nhật hay phải mở lại [TODO 39] — Đạt/Không
- Bước 118 — Bấm mua trên máy thật bằng Personal Team → ghi kết quả thật (hiện giá, bấm mua ra gì, thông báo lỗi nào) [TODO 42] — Đạt/Không

## Chạy nền và tắt app giữa chừng

- Bước 119 — Đang quét, bấm Home 10 giây rồi quay lại → hiện "Đã tạm dừng quét khi app ở nền. Tiến độ được giữ lại." hoặc tự tiếp tục; số đã quét không về 0 [TODO 28] — Đạt/Không
- Bước 120 — Đang quét, vuốt tắt hẳn app, đợi 1 phút, mở lại → "Quét tiếp" (hoặc tự quét tiếp) từ mức cũ; mất tối đa 1 lô 200 ảnh; ghi số trước khi tắt và số khi mở lại; không có ảnh bị gán sai [TODO 25] — Đạt/Không
- Bước 121 — Khi mở lại sau Bước 120 → không quét đôi, không crash; "Ảnh đã quét" không vượt "y" — Đạt/Không
- Bước 122 — Chụp thêm 3 ảnh, xóa 2 ảnh trong app Ảnh, mở app → quét tăng dần xong trong vài giây; "y" tăng 1 so với trước (+3 −2) [TODO 22, 23] — Đạt/Không
- Bước 123 — Để quá lâu, token hết hạn (chỉ ghi nếu gặp): mở app sau vài ngày → app liệt kê lại thư viện, không báo lỗi [TODO 24] — Đạt/Không
- Bước 124 — Chạy từ Xcode trên máy thật, vào nền, tạm dừng bằng debugger, chạy lệnh `e -l objc -- (void)[[BGTaskScheduler sharedScheduler] _simulateLaunchForTaskWithIdentifier:@"com.hatvott.photocleaner.refresh"]` → nhiệm vụ nền chạy, log không có "Không đăng ký được BGTask"; quay lại app thấy số đã quét tăng; chưa quét đầy đủ lần nào thì ghi log "Chưa có lần quét đầy đủ nên bỏ qua quét nền" [TODO 26] — Đạt/Không
- Bước 125 — Ở Bước 124, kiểm log có lỗi khi submit cùng identifier hai lần không (vào nền hai lần liên tiếp) → ghi có/không [TODO 26] — Đạt/Không

## Giai đoạn 3 — So số đếm với app Ảnh

- Bước 126 — "Ảnh đã quét x / y" (y) so với số ảnh ở cuối tab Thư viện của app Ảnh (không tính video) → khớp; lệch thì ghi cả hai số và số "Chỉ có trên iCloud", "Không đọc được" — Đạt/Không
- Bước 127 — Số trong thẻ "Ảnh chụp màn hình" + "Ảnh chụp màn hình cũ" so với album "Ảnh chụp màn hình" của app Ảnh → khớp hoặc lệch có lý do (ảnh iCloud); ghi hai số — Đạt/Không
- Bước 128 — Số video có trên máy so với số video trong app Ảnh (album Video) → ghi hai số; số trong thẻ "Video lớn" nhỏ hơn hoặc bằng — Đạt/Không
- Bước 129 — Ảnh trong "Đã xóa gần đây" và ảnh ẩn của app Ảnh có xuất hiện trong kết quả không → ghi có/không — Đạt/Không
- Bước 130 — Với Limited: số "Ảnh đã quét" so với số ảnh đã chọn trong Cài đặt iPhone → khớp [TODO 38] — Đạt/Không

## Bảng số đo (người thử điền)

| Mục | Kết quả |
|---|---|
| Model iPhone / bản iOS / bản Xcode | |
| Mac: chip, macOS, RAM | |
| Kết quả `swift test` (số test pass/tổng) | |
| Dòng cuối `build_log.txt` | |
| Số ảnh / video trong app Ảnh | |
| Số ảnh app đếm (Ảnh đã quét x / y) | |
| Chỉ có trên iCloud / Không đọc được | |
| Thời gian quét lần đầu (phút) với N ảnh = | |
| RAM đỉnh khi quét (MB) | |
| Máy có nóng, quét có tạm dừng không (số ảnh khi dừng) | |
| Số nhóm Ảnh trùng | |
| Số nhóm Ảnh giống nhau | |
| Số ảnh Ảnh mờ | |
| Số ảnh Ảnh chụp màn hình | |
| Số ảnh Ảnh chụp màn hình cũ | |
| Số video Video lớn | |
| Album Ảnh chụp màn hình trong app Ảnh | |
| Trong 10 nhóm trùng, số nhóm đúng | |
| Trong 10 ảnh mờ, số ảnh đúng | |
| Quét tăng dần sau khi thêm 3 / xóa 2 ảnh (giây) | |
| Số ảnh mất khi tắt app giữa chừng | |
| Dung lượng trống trước / sau khi dọn Đã xóa gần đây vs số "Khoảng" app báo | |

## Gửi lại cho dev

Gửi qua Telegram hoặc chép vào thư mục chung, đặt tên có ngày:
- Bản checklist đã điền (file này) và bảng số đo.
- `core_test_log.txt`, `build_log.txt` (cả khi build đạt).
- Log Xcode khi app lỗi, crash log (Cài đặt iPhone > Quyền riêng tư > Phân tích > Dữ liệu phân tích), log lệnh BGTask.
- Ảnh chụp màn hình: mỗi dòng "Không"; chế độ tối, cỡ chữ lớn nhất, từng màn Giới thiệu, Dashboard, Category, Viewer, Review, Paywall, Cài đặt.
- Danh sách chuỗi còn tiếng Anh khi máy tiếng Việt (màn + chuỗi).
- Ảnh chụp lỗi biên dịch nếu không có log.
Không gửi ảnh cá nhân; ảnh chụp màn hình lưới ảnh thì che hoặc dùng ảnh thử.

## TODO(Mac) chưa có bước thử tay

TODO 5 (CI), 6 (hiệu năng so cặp 50.000 ảnh), 8 (loại khỏi sao lưu, Data Protection), 16-18, 20 (Vision revision, lưu feature print, crop, số chiều): dev kiểm bằng mã hoặc Instruments, không có bước thử tay. TODO 29, 41 (ngưỡng, URL thật) chỉ ghi nhận số liệu.
