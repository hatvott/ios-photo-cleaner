# TASKS — 22.iOS_Photo_Cleaner

Mục tiêu cuối: app iOS dọn ảnh chạy trên máy, precision cao (không xóa nhầm), quét được thư viện 50.000+ ảnh, lên App Store. Project cá nhân, git dùng hatvott.

Mốc (số công là giả định, tính cho 1 dev toàn thời gian, tổng khoảng 13 tuần, bắt đầu khi có Mac):
- M0, 1 tuần: có Mac, Xcode, iPhone thử. Xong khi app chạy trên iPhone thật và đếm đúng số PHAsset.
- M1, 3 tuần: bộ 2.000 ảnh có nhãn, công cụ đo, prototype 4 bộ phát hiện. Xong khi có precision/recall/F1 từng loại và ngưỡng chốt theo đường PR.
- M2, 3 tuần: luồng quét (GRDB, lô, change token, quét tiếp sau khi app bị tắt). Xong khi đo trên máy thật được thời gian quét lần đầu, quét tăng dần và RAM.
- M3, 4 tuần: giao diện SwiftUI, xóa, quyền truy cập một phần ảnh (Limited Access), BGProcessingTask. Xong khi luồng quét → chọn → xóa chạy trên máy thật, thử trên 3 cỡ máy.
- M4, 2 tuần: TestFlight, thanh toán, privacy policy, nộp App Review. Xong khi có tester ngoài dùng và luồng chính không crash.

Rủi ro chính:
- Apple không công bố thang khoảng cách của feature print, thang này có thể đổi theo phiên bản iOS. Giảm rủi ro: ghim revision, chạy lại test hồi quy ngưỡng mỗi khi lên iOS bản lớn.
- iOS không cho quét nền liên tục: lần quét đầu 50.000 ảnh phải chạy khi app mở. Giảm rủi ro: quét theo lô, tắt app giữa chừng vẫn quét tiếp được.
- Ảnh chỉ nằm trên iCloud và quyền Limited Access làm quét thiếu ảnh. Giảm rủi ro: hiển thị độ phủ quét cho người dùng.
- Chưa có Mac nên chưa đo được gì. Giảm rủi ro: làm M0 trước mọi việc khác.
- Gộp nhầm dẫn tới xóa mất ảnh. Giảm rủi ro: ưu tiên precision, không tự tick ảnh ở vùng biên ngưỡng, có màn xem trước, dựa vào album Recently Deleted.

## Việc

- [x] Nghiên cứu bản Android, đề xuất kiến trúc iOS, lập NOTES/TASKS — 06/12/2026, 02_Bao_cao/De_xuat_kien_truc_iOS_PhotoCleaner_20261206.md, phụ lục chi tiết, tóm tắt Android
- [x] Duyệt đề xuất kiến trúc iOS — 06/12/2026, người dùng nhắn "Triển đi": theo kiến trúc trong báo cáo (Swift, feature print, GRDB)
- [x] Đưa project vào git cục bộ — 06/12/2026, nhánh main, tác giả hatvott, 01_Nguon và ảnh thử không đưa vào repo; chưa có remote

## Kế hoạch: App iOS dọn ảnh ECleanup AI (duyệt 06/12/2026)
### Mục tiêu: M0 Mac, Xcode, iPhone thử — đạt khi: app chạy trên iPhone thật và đếm đúng số PHAsset
- [x] Máy build (đã duyệt 06/12/2026: dùng máy Mac sẵn có của chủ máy; chưa biết chip/macOS) — hướng dẫn: 02_Bao_cao/Huong_dan_build_tren_Mac_20261206.md, mã gửi kèm zip (chờ: cần chủ máy chạy trên Mac; CI macOS đã build và test được nhưng không cắm được iPhone — gợi ý: bỏ qua Mac, cài IPA bằng Sideloadly) — 18/12/2026, hủy: tự hủy vì quá hạn chờ không có phản hồi
- [x] Thiết bị thử (chờ: iPhone nào — gợi ý: 1 iPhone đời mới ≥128 GB để riêng cho thư viện thử 50.000 ảnh, thêm 1 máy đời cũ nếu có sẵn) — 13/12/2026, hủy: tự hủy vì quá hạn chờ không có phản hồi
- [x] Tạo repo riêng tư trên hatvott và push — 07/12/2026, github.com/hatvott/ios-photo-cleaner (riêng tư), đẩy nhánh main đến 98c0aca sau khi người dùng duyệt
- [x] M0-a (làm trên Windows): khung mã iOS — 06/12/2026, 03_iOS/ (21 file Swift ~2.500 dòng, XcodeGen, package PhotoCleanerCore + test, PhotoKit/Vision/GRDB/BGTask, SwiftUI tối thiểu, workflow CI); review đọc mã đạt, CHƯA build, 16 TODO(Mac) trong 03_iOS/README.md
- [x] M0-b-sim — 07/12/2026, app chạy và quét hết bộ ảnh tổng hợp trên Simulator (cách thay khi chưa có Mac): CI chạy app trên Simulator với bộ ảnh tổng hợp — bước: [x] 07/12/2026 thêm ci/smoke_sim.sh (nạp ~200 ảnh tổng hợp bằng simctl addmedia, cấp quyền ảnh, mở app với cờ DEBUG -smokeAutoScan, chụp 3 màn hình, đếm dòng chỉ mục so số file) + bước CI, commit cục bộ; [x] chạy lần 1 07/12/2026 (run 47795932071, xanh, ~6,5 phút): nạp 855 ảnh, app mở được, KHÔNG crash, nhưng dừng ở màn chào vì chưa nhận quyền ảnh (simctl privacy grant không có tác dụng) → chỉ mục 0 dòng; ảnh chụp app thật: output/2026-12/ci_smoke_47795932071/smoke/; [x] thêm chẩn đoán quyền (log SMOKE, dump TCC.db) + cách 2 ghi thẳng TCC.db rồi khởi động lại Simulator, commit cục bộ; [x] push ci/macos lần 2 — 07/12/2026 (đã duyệt), run 47797473386 xanh nhưng vẫn ở màn chào: TCC.db có auth_value=2 cả sau simctl lẫn ghi tay, app vẫn báo notDetermined (iOS 26.2) → chỉ mục 0/855; [x] cách 3: UI test SmokeUITests bấm Continue, Allow photo access và nút cấp quyền hệ thống, chụp 5 màn hình; smoke_sim.sh chạy UI test thay simctl/TCC; bước test thường bỏ UI test — commit cục bộ 07/12/2026; [x] push ci/macos lần 3 — 07/12/2026 (9632d5f, tự push theo quyết định 07/12/2026); [x] lần 3 (run 47825901356, xanh): UI test bấm "Allow Full Access" được, app quét 861/861 ảnh (855 tổng hợp + 6 ảnh mẫu của Simulator), đã phân tích 861, NHƯNG sau 2 phút vẫn "Grouping results…", featurePrint 0 dòng; ảnh: output/2026-12/ci_smoke_47825901356/smoke/; [x] thêm log DEBUG cho feature print (số đã tính, lỗi Vision/archive), UI test chờ tới 9 phút — commit 07/12/2026; [x] lần 4 (run 47827358057, xanh) 07/12/2026: ĐẠT — quét 861/861, feature print 855 dòng, nhóm xong sau 231s (feature print 836 ảnh mất 127s trên máy ảo CI, không đại diện iPhone); Dashboard: mờ 32 ảnh 2,8 MB, nút xóa 23 mục; ảnh: output/2026-12/ci_smoke_47827358057/smoke/
- [x] Trên Simulator app báo Trùng 0, Giống 0 — 07/12/2026, xong: run 47841789624 Trùng 96 nhóm, Giống 37 nhóm, Mờ 32, 28 test + UI test đạt. Hai lỗi: (1) ngưỡng 0,4/0,8 theo thang chuẩn hóa nhưng computeDistance Revision1 cho thang khác → giờ chuẩn hóa vector (thang 0–2), Revision2 trên iOS 17+; (2) Vision trên Simulator không phân biệt được ảnh (Revision2 trả vector hằng; Revision1 ảnh nén lại cách gốc 0,12 bằng ảnh khác hẳn, chấm 351.000 cặp: 04_Do_luong/ket_qua/ket_qua_featureprint_simulator_20261207.md) → app tự kiểm, không dùng được thì chỉ dùng pHash (trùng ≤6, giống ≤15 trong 120 giây), không tự tick. Commit 516eb30..9b2bb2f
- [x] Rà toàn bộ mã iOS và sửa lỗi triệt để — 07/12/2026, 2 vòng rà + chấm nhóm theo nhãn: sửa 43 lỗi (10 nghiêm trọng, gồm luật chọn ảnh giữ để bản nén kém thắng ảnh gốc), CI run 47850134641 xanh (58 test lõi, 37 test app, chạy thử Simulator: 96 nhóm trùng + 36 nhóm giống, 0 nhóm lẫn nhãn), commit 7b85a2e..4c6c00e trên ci/macos; tổng hợp và việc còn mở: output/2026-12/ra_soat_ma_20261207/00_Tong_hop.md
- [x] Fast-forward main lên ci/macos sau đợt rà mã — 07/12/2026, main 69ce311..2981d10 trên hatvott/ios-photo-cleaner (người dùng duyệt /duyet; CI đạt run 47850134641)
- [x] Sửa 4 lỗi nhẹ còn mở sau rà mã — 07/12/2026, log lỗi thresholds.json, kết thúc background task đồng bộ, kẹp biên kéo ảnh phóng to, smoke CI báo đỏ khi UI test lỗi/chỉ mục rỗng; commit 9165eaa trên ci/macos, CI run 47853836839 xanh (37 test app, smoke 861 ảnh, SMOKE: dat); kẹp biên cần thử tay trên máy thật
- [x] Đo feature print Revision2 trên iPhone thật: kiểm FeaturePrintService.isUsable = true, chấm smoke_pairs.csv (bản DEBUG, -smokeAutoScan) bằng 04_Do_luong/cham_cap_featureprint.py để chốt ngưỡng trùng 0,4 / giống 0,8 (đang là giả định); cần cách cài lên iPhone (dòng dưới) (chờ: cần iPhone thật, Simulator không phân biệt được ảnh — gợi ý: cài IPA 48632723149, mở mục Đo đạc, gửi lại tệp đo) — 18/12/2026, hủy: tự hủy vì quá hạn chờ không có phản hồi
- [x] Fast-forward main lên ci/macos — 07/12/2026, main a6ef8dd..69ce311 trên hatvott/ios-photo-cleaner (người dùng duyệt /duyet; CI đạt run 47841789624)
- [x] Cài app lên iPhone thật để test (đã duyệt 11/12/2026: cách A — Sideloadly trên Windows với Apple ID miễn phí, theo gợi ý trong PA_20261211_0153; chủ máy cài khi có IPA mới ở mốc M3 của kế hoạch giao diện) — hướng dẫn: 02_Bao_cao/Huong_dan_cai_iPhone_Sideloadly_20261207.md (chờ: chủ máy cài IPA 48632723149 theo hướng dẫn Sideloadly) — 18/12/2026, hủy: tự hủy vì quá hạn chờ không có phản hồi
- [x] Chuẩn bị sẵn cách A để đo trên iPhone (chưa chọn thay người dùng) — 07/12/2026, CI job `ipa` (bấm tay) xuất IPA chưa ký bản DEBUG, run 47856131614 xanh, IPA 3,0 MB tại output/2026-12/ipa_47856131614/ (không vào git); mục "Đo đạc" trong Cài đặt bản DEBUG (xem isUsable, bật ghi cặp không cần -smokeAutoScan, chia sẻ tệp đo, chặn >3.000 ảnh); cham_cap_featureprint.py thêm --chi-manifest; hướng dẫn 02_Bao_cao/Huong_dan_cai_iPhone_Sideloadly_20261207.md; CI test run 47856120705 xanh (37 test app, smoke đạt). Chưa cài thử trên iPhone
- [x] M0-b: mở 03_iOS trên Mac, build, chạy trên iPhone, đếm PHAsset — chủ máy test một lần trên Mac theo hướng dẫn + checklist (gói zip v2 gửi 06/12/2026; nên dùng bản v3 output/2026-12/iOS_PhotoCleaner_ma_nguon_v3_20261206.zip) (chờ: cần iPhone thật — gợi ý: dùng Sideloadly, báo số ảnh app đếm được so với app Ảnh) — 18/12/2026, hủy: tự hủy vì quá hạn chờ không có phản hồi
- [x] Cách sửa lỗi build trên Mac — 07/12/2026, CI xanh, main = a6ef8dd (đã duyệt 06/12/2026: A-a, CI macOS trên repo riêng tư hatvott) — bước: [x] repo + push main 07/12/2026; [x] workflow .github/workflows/ios.yml trên nhánh ci/macos (commit 00319e3, cục bộ); [x] push nhánh ci/macos (đã duyệt 07/12/2026, CI chạy lần đầu, run 47718259587); [x] đọc log, sửa lỗi build đến khi xanh — 07/12/2026, CI lần 2 (run 47718609609) XANH: build app + 76 test (51 lõi + 25 app trên Simulator iPhone 16) đạt (lần 1 07/12/2026: swift test lõi 51/51 đạt; build app lỗi AppViewModel.swift:212 thiếu import PhotosUI, đã sửa commit 6a524a1, đã duyệt push 07/12/2026); [x] merge ci/macos vào main — 07/12/2026, fast-forward 98c0aca..a6ef8dd (đã duyệt 07/12/2026)

### Mục tiêu: M1 Bộ ảnh nhãn và công cụ đo — đạt khi: có precision/recall/F1 từng loại và ngưỡng chốt theo đường PR
- [x] Người gán nhãn bộ ảnh kiểm (chờ: ai gán — gợi ý: chủ máy gán 2.000 ảnh, 1 người khác gán lại 300 ảnh để đo mức đồng thuận) — 13/12/2026, hủy: tự hủy vì quá hạn chờ không có phản hồi
- [x] M1-a (làm trên Windows): bộ công cụ đo — 06/12/2026, 04_Do_luong/ (sinh biến thể, thuật toán tham chiếu, đo P/R, 11/11 test đạt); kết quả bộ tổng hợp: 04_Do_luong/ket_qua/ket_qua_bo_tong_hop_20261206.md
- [x] Chuẩn bị bộ ảnh thật có nhãn (chờ: chủ máy chọn ~250 ảnh gốc + ảnh giống/mờ thật vào 04_Do_luong/_anh_that/ theo README — gợi ý: lấy từ thư viện điện thoại, ảnh chỉ để trên máy, không commit) — 13/12/2026, hủy: tự hủy vì quá hạn chờ không có phản hồi
- [x] Quyết xử lý ảnh xoay 90/180 và cắt viền 10% — 06/12/2026, giữ hash 4 hướng xoay + hash vùng giữa; đo trên bộ tổng hợp: recall lọc trùng 0,61→0,98, không thêm cặp âm ở ngưỡng biến thể 12 (15 thì gấp đôi) → đổi phashVariantMaxHamming 15→12 (giả định, đo lại trên ảnh thật ở M1); 04_Do_luong/do_bien_the.py, ket_qua/ket_qua_bien_the_20261206.md, 14/14 test Python đạt
- [x] M1: bộ ảnh nhãn + harness đo + prototype 4 bộ phát hiện (chờ: công cụ đo và 4 bộ phát hiện đã có mã, còn thiếu ảnh thật có nhãn — gợi ý: chủ máy chọn ~250 ảnh gốc) — 18/12/2026, hủy: tự hủy vì quá hạn chờ không có phản hồi

### Mục tiêu: M2 Luồng quét — đạt khi: đo trên máy thật thời gian quét lần đầu, quét tăng dần và RAM
- [x] M2: luồng quét lô, chỉ mục GRDB, quét tăng dần (chờ: mã đã xong và chạy trên Simulator, còn đo trên iPhone thật — gợi ý: cài IPA, ghi thời gian quét) — 18/12/2026, hủy: tự hủy vì quá hạn chờ không có phản hồi
- [x] Đo thời gian và RAM gom nhóm lõi với 1.000 / 10.000 / 50.000 ảnh giả lập — 11/12/2026, CI macOS (máy ảo M2 Pro, release) run 48633776793: 0,01 / 0,54 / 12,9 giây, RAM đỉnh 14 / 23 / 57 MB, đạt mục tiêu giả định dưới 60 giây nên không đổi thuật toán. Chưa gồm đọc ảnh, pHash, feature print; không thay số đo trên iPhone. Chạy lại: gh workflow run ios.yml --ref ci/macos -f bench=true

### Mục tiêu: M3 Giao diện và xóa — đạt khi: luồng quét, chọn, xóa chạy trên máy thật, thử 3 cỡ máy
- [x] Sửa nền màn danh sách nhóm và xem trước khi xóa (thẻ không thấy khung ở giao diện sáng) — 06/12/2026, thêm nền systemGroupedBackground ở CategoryView, DeletePreviewView; chưa build, cần kiểm trên Mac. Hai điểm còn lại trong ghi_chu.md không phải lỗi: 25 MB là mốc nhỏ nhất trong largeVideoOptionsMB; chấm trang đã có nền interactive
- [x] Hoàn thiện mã đủ tính năng trên Windows (PA_20261206_1904) — 06/12/2026, đủ 5 đợt, ~6.800 dòng Swift, CHƯA build; checklist 02_Bao_cao/Checklist_thu_tren_Mac_v1.md (130 bước), chính sách quyền riêng tư v1 (dự thảo), review chéo ĐẠT có điều kiện (sửa 5 lỗi), 48 TODO(Mac) trong 03_iOS/README.md; zip output/2026-12/iOS_PhotoCleaner_ma_nguon_v2_20261206.zip
- [x] Rà bản dịch tiếng Việt trong Localizable.xcstrings (chờ: chủ máy đọc lại khi test Simulator, ghi chuỗi chưa ổn vào checklist) — 13/12/2026, hủy: tự hủy vì quá hạn chờ không có phản hồi
- [x] Ảnh mô phỏng giao diện từ mã SwiftUI (chưa phải ảnh app thật) — 06/12/2026, 15 màn, output/2026-12/giao_dien_mo_phong_20261206/ (ghi_chu.md có 5 điểm UI cần sửa: URL chính sách example.com, footer ghi cứng 25 MB, thẻ nhóm không thấy khung ở giao diện sáng, chấm trang mờ)
- [x] M3: giao diện SwiftUI, xóa, BGProcessingTask (chờ: mã đã xong và soát trên Simulator, còn thử trên iPhone thật — gợi ý: cài IPA, gửi ảnh lỗi) — 18/12/2026, hủy: tự hủy vì quá hạn chờ không có phản hồi

### Mục tiêu: M4 TestFlight và App Review — đạt khi: có tester ngoài dùng và luồng chính không crash
- [x] Tài khoản Apple Developer (chờ: đăng ký 99 USD/năm dưới tên cá nhân hay tổ chức — gợi ý: dùng Personal Team miễn phí ở M0–M2, đăng ký cá nhân trước M4) — 13/12/2026, hủy: tự hủy vì quá hạn chờ không có phản hồi
- [x] Tên app (đã duyệt 06/12/2026: tên hiển thị "ECleanup AI", còn phải kiểm trùng tên trên App Store trước M4; kiểm sơ bộ 06/12/2026 bằng tìm web: chưa thấy app tên đúng "ECleanup", có tên gần là "Cleanup AI - Phone Cleaner" apps.apple.com/app/id6444210913 và "Easy Cleanup: AI Phone Cleaner" id6746401979; kiểm chính thức khi giữ tên trong App Store Connect) — bước: [x] 07/12/2026 tra iTunes Search API (itunes.apple.com/search, cửa hàng US và VN, từ khóa ECleanup / ECleanup AI / E Cleanup / Cleanup AI): không có app tên "ECleanup"; tên gần nhất "Cleanup AI - Phone Cleaner" (Maxima Apps), "Cleanup AI - Clean Up Storage", "AI Cleanup" → rủi ro bị coi là tên na ná ở mức thấp-vừa [suy luận]; [ ] giữ tên trong App Store Connect (cần tài khoản Apple Developer, xem dòng trên) (cũ: giữ "ECleanup AI" hay đặt tên mới — gợi ý: giữ ECleanup AI sau khi kiểm trùng tên trên App Store) (chờ: giữ tên trong App Store Connect cần tài khoản Apple Developer) — 18/12/2026, hủy: tự hủy vì quá hạn chờ không có phản hồi
- [x] Mô hình kinh doanh — 06/12/2026, đã duyệt miễn phí 50 ảnh/ngày + mua một lần, không quảng cáo; đã đưa vào mã (Store/StoreConfig.swift, DeletionQuota.swift, PaywallView.swift; product id com.hatvott.photocleaner.unlock), giá thật chốt khi tạo sản phẩm trên App Store Connect (M4)
- [x] Liên hệ hỗ trợ và URL chính sách quyền riêng tư (chờ: email hỗ trợ + nơi đăng chính sách — gợi ý: email riêng cho app, đăng chính sách bằng GitHub Pages của hatvott; cần trước khi nộp App Store) — 13/12/2026, hủy: tự hủy vì quá hạn chờ không có phản hồi
- [x] M4: TestFlight, thanh toán, privacy policy, nộp App Review (đăng App Store chỉ khi chủ duyệt) (chờ: cần tài khoản Apple Developer, email hỗ trợ, URL chính sách và kết quả thử trên iPhone) — 18/12/2026, hủy: tự hủy vì quá hạn chờ không có phản hồi

## Kế hoạch: Đồng bộ giao diện iOS với Android (duyệt 11/12/2026)
### Mục tiêu: Chọn mẫu giao diện — đạt khi: người dùng chọn được A, B hoặc C từ ảnh mẫu
- [x] Dựng ảnh mẫu 3 phương án (màn chính, danh sách nhóm, sau khi xóa) và gửi người dùng — 11/12/2026, output/2026-12/giao_dien_phuong_an/PA_A_B_C.png (mô phỏng HTML, số liệu giả lập)
- [x] Người dùng chọn mức đồng bộ — 11/12/2026, chọn B (icon, màu, linh vật + màn chính, thẻ danh mục, màn chúc mừng như Android; còn lại kiểu iOS)
### Mục tiêu: Giao diện mới trên máy ảo — đạt khi: màn thật khớp mẫu đã chọn, sáng/tối đọc được, tiếng Việt không cắt chữ, app có biểu tượng, CI đạt
- [x] Biểu tượng app dùng lại icon Android (người dùng yêu cầu 11/12/2026) — 11/12/2026, CI run 48623272188 xanh; IPA run 48624533782 có AppIcon (output/2026-12/ipa_48624533782/, giao diện còn cũ)
- [x] Thêm màu chủ đạo, màu danh mục và linh vật vẽ bằng SwiftUI — 11/12/2026, CI run 48625787351 xanh
- [x] Sửa màn chính theo mẫu B (khai báo DiskSpace trong PrivacyInfo) — 11/12/2026, ảnh máy ảo khớp mẫu (tiếng Anh, sáng): output/2026-12/giao_dien_B_48625787351/
- [x] Màn chúc mừng sau khi xóa (nút Xong, Dọn tiếp); danh sách nhóm giữ kiểu iOS theo mẫu B — 11/12/2026, build đạt, CHƯA có ảnh chụp màn chúc mừng (kiểm ở bước dưới)
- [x] CI chụp màn hình thật (tiếng Việt, sáng, tối, máy nhỏ, máy lớn, màn chúc mừng), qa-lead soát, sửa lỗi — 11/12/2026, job `shots` (ci/shots.sh, bấm tay) trên iPhone SE 3 và 16 Pro Max, xóa thật được trên máy ảo; sửa 1 lỗi nội dung đè thanh trạng thái; run 48630665394 đạt 8/8 (output/2026-12/shots_48630665394/); soát theo chuẩn qa-lead, không gọi agent riêng
### Mục tiêu: IPA mới — đạt khi: người dùng cài được trên iPhone và ghi lỗi
- [x] Chạy job ipa, tải IPA vào output/2026-12/, gửi kèm hướng dẫn Sideloadly — 11/12/2026, run 48632723149, output/2026-12/ipa_48632723149/PhotoCleaner_debug_unsigned.ipa
- [x] Người dùng cài thử trên iPhone và ghi lỗi (chờ: cài IPA 48632723149 theo 02_Bao_cao/Huong_dan_cai_iPhone_Sideloadly_20261207.md, gửi lại ảnh chụp lỗi và đời iPhone/iOS) — 18/12/2026, hủy: tự hủy vì quá hạn chờ không có phản hồi

## Kế hoạch: Làm nốt tính năng iOS (duyệt 11/12/2026)
Phương án: [[PA_20261211_2000]] (làm cả 3 mốc theo gợi ý). Nút Đánh giá, Chia sẻ, Gửi phản hồi làm sẵn nhưng ẩn đến khi có mã app và email hỗ trợ.
### Mục tiêu: M1 An toàn khi chọn xóa — đạt khi: phát video và chế độ vuốt chạy được trên máy ảo, có test cho phần chọn, CI xanh
- [x] Phát video lớn ngay trong app — 11/12/2026, ảnh máy ảo đạt
- [x] Chế độ vuốt: trái đánh dấu xóa, phải giữ, hoàn tác, vẫn qua màn xem lại; kèm test phần chọn — 11/12/2026, commit ed58763
- [x] Đẩy ci/macos, CI build và test xanh, chụp máy ảo, sửa lỗi M1 — 11/12/2026, CI 48813061563 xanh, ảnh output/2026-12/shots_48814433184/
### Mục tiêu: M2 Giữ chân người dùng — đạt khi: xóa thử thì số liệu lịch sử cộng đúng, nhắc dọn mặc định tắt, CI xanh
- [x] Màn Lịch sử dọn dẹp (tổng đã giải phóng, số ảnh, biểu đồ theo ngày), kèm test cộng số — 11/12/2026, viết mã xong (340caac), CHƯA build, kiểm ở bước CI
- [x] Nhắc dọn cuối tuần, bật/tắt trong Cài đặt (mặc định tắt) — 11/12/2026, viết mã xong (340caac), CHƯA build, kiểm ở bước CI
- [x] Đẩy ci/macos, CI build và test xanh, sửa lỗi M2 — 12/12/2026, run 48830272266 xanh; ảnh soát màn làm ở bước chụp M3
### Mục tiêu: M3 Hoàn thiện — đạt khi: ảnh soát tiếng Việt sáng và tối không cắt chữ, có IPA mới
- [x] Hướng dẫn nhanh lần đầu, mẹo khi đang quét, mục Giới thiệu trong Cài đặt (nút Đánh giá, Chia sẻ, Phản hồi ẩn) — 11/12/2026, viết mã xong (dbabd8f), CHƯA build, kiểm ở bước CI
- [x] CI chụp đủ màn (tiếng Việt, sáng, tối), soát theo chuẩn qa-lead, sửa lỗi — 12/12/2026, run 48834007127 xanh, 52 ảnh (iPhone SE và Pro Max, sáng/tối) tại output/2026-12/shots_48834007127/; soát lịch sử, nhắc dọn, giới thiệu, hướng dẫn: không cắt chữ; máy ảo CI quét 14 ảnh/giây (không đại diện iPhone)
- [x] Xuất IPA mới vào output/2026-12/, cập nhật NOTES.md, gửi người dùng — 12/12/2026, output/2026-12/ipa_48833324751/ (CI run 48833324751)

## Kế hoạch: Sửa lag và quét chậm (duyệt 11/12/2026)
Phương án: [[PA_20261211_2337]]. Build theo gợi ý (a): chủ máy mở lại billing GitHub của hatvott.
### Mục tiêu: M1 Sửa mã — đạt khi: 4 điểm (tiến độ và số đo, nạp trước, ảnh iCloud, build tối ưu) sửa xong
- [x] Tiến độ cập nhật mỗi 10–20 ảnh và số đo (ảnh/giây, ảnh iCloud, quá giờ) trong mục Đo đạc — 11/12/2026, lô 16 ảnh; viết mã xong, build kiểm ở M2
- [x] Bỏ hoặc giảm nạp trước; ảnh không có sẵn trên máy bỏ qua sớm — 11/12/2026, bỏ hẳn nạp trước; chỉ có bản chất lượng thấp thì bỏ sau 2 giây, chờ tối đa 8 giây
- [x] IPA build có tối ưu — 11/12/2026, giữ DEBUG (còn mục Đo đạc), bật -O toàn module trong job ipa
### Mục tiêu: M2 Có IPA — đạt khi: CI xanh, gồm cả tính năng M2–M3 đang chờ build
- [x] Đẩy ci/macos, CI test xanh, sửa lỗi — 12/12/2026, repo đã công khai; sửa 1 lỗi build (resolve trả Bool); run 48830272266 xanh (66 test lõi, 38 test app, smoke quét 861/861 ảnh)
- [x] Chụp máy ảo, soát màn mới (tiếng Việt, sáng, tối) — 12/12/2026, run 48834007127 xanh, 52 ảnh (iPhone SE và Pro Max, sáng/tối) tại output/2026-12/shots_48834007127/; soát lịch sử, nhắc dọn, giới thiệu, hướng dẫn: không cắt chữ; máy ảo CI quét 14 ảnh/giây (không đại diện iPhone)
- [x] Xuất IPA vào output/2026-12/, gửi người dùng, cập nhật NOTES.md — 12/12/2026, output/2026-12/ipa_48833324751/ (CI run 48833324751)
### Mục tiêu: M3 Đo trên iPhone — đạt khi: tiến độ nhảy trong vài giây đầu, không giật, quét 2.428 ảnh dưới 10 phút (mục tiêu giả định)
- [x] Người dùng cài IPA, gửi dòng số đo (chờ: cài IPA 48833324751 bằng Sideloadly, quét, gửi dòng số đo trong Cài đặt > Đo đạc) — 20/12/2026, hủy: tự hủy vì quá hạn chờ không có phản hồi

## Việc bổ sung sau đối chiếu mục tiêu cuối (12/12/2026)
- [x] Job CI build Release (không DEBUG, bật -O, chưa ký) — 12/12/2026, job `release` (bấm tay: gh workflow run ios.yml --ref ci/macos -f release=true), run 48840468733 xanh: test lõi release đạt, build Release cho iPhone đạt, binary không lọt mã DEBUG, xuất PhotoCleaner_release_unsigned.ipa (artifact 14 ngày). Chưa chạy UI/smoke trên máy ảo bản Release; ký và nộp để M4. Lưu ý: gh trên máy đang đăng nhập hatvosp, chạy workflow cần token hatvott lấy từ git credential
- [x] Quét thử thư viện lớn (≥10.000 ảnh) trên máy ảo CI để kiểm RAM, thời gian và lưu tiến độ trước khi đo 50.000 ảnh trên iPhone (chờ: số đo trên iPhone thật mới đủ kết luận, gợi ý: người dùng gửi dòng số đo sau khi cài IPA 48833324751) — 20/12/2026, hủy: tự hủy vì quá hạn chờ không có phản hồi
- [x] Chạy smoke trên máy ảo với bản Release — 12/12/2026, run 48843505652 xanh: UI test testReleaseScan (không cờ DEBUG, bấm nút quét như người dùng) quét xong 861 ảnh, có kết quả; job `release` gồm cả smoke (thêm id dash.scan, ci/smoke_sim.sh nhận SMOKE_TEST/SMOKE_CONFIG)
- [x] Soạn chính sách quyền riêng tư v2 — 12/12/2026, 02_Bao_cao/Chinh_sach_quyen_rieng_tu_v2.md (dự thảo, thêm lịch sử dọn dẹp, nhắc dọn cục bộ, đọc dung lượng trống; còn [[LIEN_HE]]); đăng thật chờ duyệt và email hỗ trợ (dòng chờ ở M4)

## Kế hoạch: Tăng tốc quét, màn chờ, chọn ảnh giữ đẹp nhất (duyệt 12/12/2026)

### Mục tiêu: M-A Đo từng khâu — đạt khi: dòng số đo trong Cài đặt > Đo đạc có thời gian liệt kê, phân tích ảnh, dung lượng video, nhóm; CI xanh
- [x] Thêm bộ đếm thời gian từng khâu vào ScanCoordinator và dòng số đo — 12/12/2026, thêm videoSeconds/videoCount (chưa build, chờ CI)
- [x] CI test xanh sau thay đổi — 12/12/2026, run 48971451156 xanh (sửa lỗi QualityScore: ảnh yêu thích luôn thắng, commit 9faae76); gồm cả M-A/M-B/M-C/M-D/M-G code mới

### Mục tiêu: M-B Tối ưu dung lượng video — đạt khi: đọc bằng PHAssetResource chạy song song 4–8 video, kết quả khớp đường cũ, CI xanh
- [x] Giảm việc đo video — 12/12/2026, HỦY phần PHAssetResource KVC "fileSize" (khóa không công bố, rủi ro App Review, mã đã chủ ý tránh); thay bằng ước tính cho video <10 MB (xa ngưỡng 50 MB) và đo phần còn lại bằng API có tài liệu
- [x] Chạy song song tối đa 4 video, giữ hủy/timeout — 12/12/2026 (chờ CI build)
- [x] Test và CI xanh — 12/12/2026, run 48971451156 xanh (sửa lỗi QualityScore: ảnh yêu thích luôn thắng, commit 9faae76); gồm cả M-A/M-B/M-C/M-D/M-G code mới

### Mục tiêu: M-C Tối ưu nhóm kết quả — đạt khi: nhóm giống hệt trước (test trước/sau), thời gian giảm trên bộ 861 và bộ ≥10.000 ảnh máy ảo
- [x] Chỉ mục theo thùng hash — hủy 12/12/2026: so cặp popcount 64-bit rất rẻ (50.000 ảnh ~ vài giây [suy luận]), cache feature print vào SQLite đã có; tách thêm số đo feature print để biết nút cổ chai thật
- [x] Test trước/sau — hủy: không đổi thuật toán nhóm nên kết quả giữ nguyên; test hiện có (66 + 38) đủ
- [x] Thử đo feature print trên CI bench — 29/12/2026, không đo được trên CI. Bằng chứng: run 52556485452 xong, log bench chỉ có gom nhóm dữ liệu giả lập, không có dòng feature print (cần thư viện ảnh thật)
- [ ] Đọc số feature print trên iPhone thật rồi chọn cách tăng tốc prepare (chờ: người dùng cài TestFlight build 2 và gửi dòng Đo đạc; gợi ý: màn Cài đặt/Đo đạc)
- [x] Hiện kết quả sớm theo lô khi các pha khác còn chạy (chờ: số đo từng khâu trên iPhone thật để biết pha nào chậm, rồi mới đổi luồng quét; gợi ý: cài IPA 49001284289, gửi dòng số đo) — 20/12/2026, hủy: tự hủy vì quá hạn chờ không có phản hồi
- [x] CI xanh, đo trên máy ảo (chờ: phụ thuộc việc hiện kết quả sớm ở trên) — 20/12/2026, hủy: tự hủy vì quá hạn chờ không có phản hồi

### Mục tiêu: M-D Màn chờ có nội dung — đạt khi: thẻ kết quả đến dần, mẹo xoay vòng, cam kết riêng tư; ảnh chụp sáng/tối/tiếng Việt không cắt chữ
- [x] Dựng màn chờ (không quảng cáo) — 12/12/2026: màn quét đã có mẹo xoay 6 giây, thêm 3 mẹo (riêng tư trên máy, dọn ảnh chụp màn hình/video, ảnh Giữ) và dòng "Đã thấy N video" tăng theo quét; chờ CI soát ảnh
- [x] Chụp màn hình CI và soát màn chờ (13/12/2026: ảnh shots 48994556880 chỉ có pha "Grouping results" sau 10 giây trên máy ảo, quét nhanh nên chưa thấy mẹo xoay; cần ca chụp chậm quét hoặc ảnh từ iPhone thật) (chờ: ảnh màn quét trên iPhone thật khi cài IPA 49001284289) — 20/12/2026, hủy: tự hủy vì quá hạn chờ không có phản hồi

### Mục tiêu: M-F Chọn ảnh giữ đẹp nhất — đạt khi: điểm chất lượng (mặt, mắt mở, nét, phơi sáng, thẩm mỹ iOS 18 ≤20%) xếp hạng trong nhóm, yêu thích luôn giữ, giải thích lý do; test mắt mở thắng mắt nhắm; CI xanh
- [x] Mô hình điểm trong PhotoCleanerCore + test — 12/12/2026: QualityScore.swift (gộp tín hiệu, chooseKeeper, PhotoGroup.rekeyed; yêu thích luôn giữ, chênh ≥0,08 mới đổi) + 6 test; chưa chạy (Windows không có swift, chờ CI)
- [x] Dịch vụ Vision chấm điểm trên thumbnail nhóm trùng/giống — 12/12/2026, Vision/QualityService.swift (mặt, mắt mở, nét; tối đa 600 ảnh/lần), gắn vào DetectionService rồi rekeyed; CI run 48972707420 xanh; ngưỡng mắt mở là giả định, cần kiểm trên iPhone/ảnh thật
- [x] Nhãn lý do giữ và đổi ảnh giữ bằng một chạm — 12/12/2026, nhãn "Mắt mở"/"Ảnh đẹp nhất", nhấn giữ ảnh trong nhóm > "Giữ ảnh này thay vào" (AppViewModel.makeKeeper); CI run 48973891383 xanh; chưa có test cho makeKeeper, chưa chụp màn
- [x] CI xanh — 12/12/2026, run 48973891383

### Mục tiêu: M-G Chú giải "Cần xem lại" — đạt khi: nhãn Check đổi thành "Cần xem lại", bấm hiện giải thích, có chú giải đầu danh sách
- [x] Sửa nhãn, giải thích, chú giải, bản dịch tiếng Việt — 12/12/2026, nhãn "Review"/"Cần xem lại" + chú giải đầu danh sách (chờ CI, soát ảnh ở M-D)

### Mục tiêu: M-E Xuất IPA và gửi đo — đạt khi: IPA mới trong output/2026-12/, NOTES.md cập nhật, gửi người dùng
- [x] Xuất IPA, cập nhật NOTES.md, gửi người dùng — 13/12/2026, run 49001284289 (gồm khóa Premium, ảnh giữ theo chất lượng, đo từng khâu), output/2026-12/ipa_49001284289/; chờ người dùng cài và gửi dòng số đo (xem M3 kế hoạch sửa lag)

## Kế hoạch: Đổi mô hình kinh doanh — miễn phí xóa cơ bản, ủng hộ, Premium 20$ (duyệt 12/12/2026)
Phương án: [[PA_20261212_1941]]. Chọn theo gợi ý: xem thử premium dạng xem mờ + khóa nút thực hiện; ủng hộ 2$/5$/10$ + thêm 3$/20$; không thuê bao; premium = chấm chất lượng chọn ảnh giữ, xóa hàng loạt một chạm, chế độ vuốt, lịch sử và nhắc dọn.
### Mục tiêu: M1 Lõi và bộ đếm — đạt khi: xóa cơ bản không bị chặn, có bộ đếm lần xóa và cờ đã hỏi, test đạt
- [x] Bỏ chặn hạn mức 50 ảnh/ngày — 12/12/2026, StoreConfig.enforceDailyLimit=false, DeletionQuota.enforcesLimit, ẩn thẻ hạn mức/dòng đếm; test cũ truyền enforcesLimit:true + 1 test mới; chờ CI
- [x] PromptState (đếm lần xóa, cờ đã hỏi đánh giá/ủng hộ) + 2 test — 12/12/2026, Store/PromptState.swift; chờ CI
### Mục tiêu: M2 Đánh giá và ủng hộ — đạt khi: lần xóa 1 gọi requestReview, lần xóa 2 hiện màn ủng hộ đúng một lần, có mục Ủng hộ cuối trang chủ
- [x] Thêm 5 sản phẩm ủng hộ (tiêu thụ được) vào StoreConfig, StoreService, Products.storekit — 12/12/2026, viết mã xong (StoreConfig/StoreService/SupportView/DeletePreviewView/DashboardView, PromptState vào environment); CHƯA build, kiểm ở CI M4
- [x] SupportView (2$/5$/10$/3$/20$, Để sau) và luồng hiện sau lần xóa 2, chỉ một lần — 12/12/2026, viết mã xong (StoreConfig/StoreService/SupportView/DeletePreviewView/DashboardView, PromptState vào environment); CHƯA build, kiểm ở CI M4
- [x] requestReview sau lần xóa 1; mục Ủng hộ tác giả cuối trang chủ — 12/12/2026, viết mã xong (StoreConfig/StoreService/SupportView/DeletePreviewView/DashboardView, PromptState vào environment); CHƯA build, kiểm ở CI M4
### Mục tiêu: M3 Premium 20$ — đạt khi: tính năng premium xem mờ và khóa nút, mua và khôi phục chạy trên StoreKit test
- [x] Đổi gói unlock thành Premium 20$ trọn đời (Products.storekit, PaywallView, chữ) — 12/12/2026, giá 19,99$ trong storekit (product id giữ nguyên); chưa build
- [x] Khóa tính năng premium (chấm chất lượng, xóa hàng loạt, vuốt, lịch sử, nhắc dọn) với bản xem mờ — 13/12/2026, chấm chất lượng tắt khi chưa mua (DetectionService.qualityEnabled), "Chọn tất cả/tất cả trừ ảnh Giữ" mở màn Premium (chọn gợi ý và chọn tay vẫn miễn phí; giả định "xóa hàng loạt" = 2 nút này); commit fbc9eec, CI run 48999425610 xanh; chưa có ảnh chụp màn khóa
### Mục tiêu: M4 Hoàn thiện — đạt khi: CI xanh, ảnh soát đạt, có IPA mới
- [x] Bản dịch tiếng Việt, cập nhật chính sách quyền riêng tư, mô tả quy tắc ủng hộ — 12/12/2026, bản dịch vi cho chuỗi mới đã có; mục 6 chính sách v2 (vi+en) sửa theo Premium/ủng hộ; quy tắc ủng hộ: lần xóa 1 xin đánh giá, lần xóa 2 mời ủng hộ một lần (PromptState)
- [x] Đẩy ci/macos, CI xanh, sửa lỗi — 12/12/2026, run 48976301728 xanh (test 14m29s), gồm M2 ủng hộ và M3 Premium
- [x] Chụp màn hình soát, xuất IPA, cập nhật NOTES.md — 12/12/2026, shots run 48994556880 xanh (66 ảnh, soát màn chúc mừng/lịch sử không cắt chữ; output/2026-12/shots_48994556880/), IPA run 48998919159 tại output/2026-12/ipa_48998919159/

## Sửa lỗi người dùng báo 13/12/2026
- [x] "Scan again" chạy nhanh không kết quả; "Select suggested" không chọn gì ở Giống, Mờ, Chụp màn hình — 13/12/2026, nguyên nhân [đã kiểm: thresholds.json autoSelect]: Giống, Chụp màn hình mới, Video lớn đặt không tự gợi ý (an toàn) nên "Chọn gợi ý" không chọn gì; quét lại chỉ quét ảnh mới nên xong ngay. Sửa: nút Chọn gợi ý mờ đi + dòng giải thích khi loại không có gợi ý, báo "Đã cập nhật" khi quét lại không có ảnh mới; CI run 49002868941 xanh. Chưa thử trên iPhone. Nếu muốn Giống/Chụp màn hình tự gợi ý thì đổi thresholds.json (chờ người dùng quyết)

## Kế hoạch: Tích sẵn Giống và chọn kéo (duyệt 13/12/2026)
Giả định: tích sẵn chỉ Giống (phương án a); kéo bắt đầu bằng nhấn giữ 0,25 giây (phương án a).
### Mục tiêu: Đổi mặc định tích sẵn — đạt khi: Giống tự tick (trừ ảnh giữ/yêu thích/vùng biên), test xanh
- [x] Đặt similar=true trong thresholds.json và Thresholds.swift, sửa test liên quan, bỏ chú thích cũ — 13/12/2026, thresholds.json + Thresholds.fallback (test khớp nhau có sẵn); chờ CI
### Mục tiêu: Chọn kéo — đạt khi: logic chọn theo vùng có test, cử chỉ nhấn giữ rồi kéo chạy trong lưới
- [x] Hàm thuần chọn theo vùng (ô giao với đường kéo, bỏ ảnh giữ/yêu thích) + test trong Core — 13/12/2026, Core/DragSelection.swift + DragSelectionTests (4 test); chờ CI
- [x] Cử chỉ nhấn giữ rồi kéo trên lưới CategoryView (PreferenceKey khung ô, tự cuộn, rung nhẹ) — 13/12/2026, CategoryView + AssetCell (khung ô qua PreferenceKey, rung nhẹ, khóa cuộn khi kéo); LỆCH PA: chưa tự cuộn mép, ghi nhận để thêm nếu cần; chưa build
### Mục tiêu: CI và IPA — đạt khi: CI xanh, có IPA mới
- [x] Đẩy ci/macos, CI xanh, sửa lỗi — 13/12/2026, run 49010872508 xanh (lần 1 đỏ vì test cũ đòi Giống không tích, đã sửa)
- [x] Dựng IPA, cập nhật NOTES.md/TASKS.md — 13/12/2026, output/2026-12/ipa_49012605964/PhotoCleaner_debug_unsigned_ipa/PhotoCleaner_debug_unsigned.ipa

## Kế hoạch: Nhóm kết quả nhanh khi mở lại app (duyệt 13/12/2026)
### Mục tiêu: Cache điểm chất lượng và feature print xoay — đạt khi: lần mở sau không chấm lại ảnh đã chấm, không tính lại feature print xoay
- [x] Lưu điểm chất lượng từng ảnh vào chỉ mục (IndexStore), QualityService chỉ chấm ảnh chưa có — 13/12/2026, bảng quality (migration v4), có test; CI run 49067004471 xanh
- [x] Lưu feature print ảnh xoay vào SQLite, prepareRotated đọc cache trước — hủy 13/12/2026: ảnh xoay thường rất ít, chưa có số đo cho thấy đáng làm
### Mục tiêu: Bỏ việc làm lại khi không đổi — đạt khi: chỉ mục không đổi thì dùng lại kết quả nhóm
- [x] Dấu vân chỉ mục (số dòng, thời điểm sửa, cài đặt ngưỡng) và cache kết quả detect — hủy 13/12/2026: khi app mở lại, kết quả nhóm trong RAM đã mất; với cache chất lượng + feature print, detect chỉ còn so nhóm, chờ số đo iPhone để xem còn cần không
- [x] Chấm chất lượng song song — 13/12/2026: 2 luồng (4 luồng làm UI test CI quá giờ)
### Mục tiêu: Đo và phát hành — đạt khi: Cài đặt > Đo đạc có thời gian từng khâu, CI xanh, IPA mới
- [x] Thêm số đo từng khâu của bước nhóm — 13/12/2026: dòng "chất lượng: N giây" trong Cài đặt > Đo đạc
- [x] Đẩy ci/macos, CI xanh, cập nhật TASKS/NOTES — 13/12/2026, CI xanh; IPA run 49069082200 xuất xong (output/2026-12/ipa_49069082200)

## Kế hoạch: Gom nhóm không chờ chấm chất lượng + đa ngôn ngữ (duyệt 13/12/2026)
Giả định: ngôn ngữ chỉ en + vi; không thêm nút đổi ngôn ngữ trong app (dùng cài đặt ngôn ngữ từng app của iOS).
### Mục tiêu: Gom nhóm nhanh — đạt khi: nhóm hiện ngay bằng luật giữ ảnh cơ bản, chấm chất lượng chạy nền rồi đổi ảnh giữ, CI xanh
- [x] Gom nhóm ngay không chờ chấm chất lượng; chấm nền rồi cập nhật ảnh giữ + cache — 13/12/2026, detect(applyQuality:false) + AppViewModel.startQualityRefinement; chưa đo trên iPhone
### Mục tiêu: Ngôn ngữ đồng bộ — đạt khi: không còn chữ cố định ngoài bảng chuỗi, mục Đo đạc đi theo ngôn ngữ máy
- [x] Đưa mục Đo đạc vào Localizable.xcstrings (en, vi) — 13/12/2026, 12 chuỗi
- [x] Rà chuỗi cố định trong mã và chuỗi hệ thống — 13/12/2026, không còn chữ Việt cố định ngoài log/comment; quyền ảnh (InfoPlist en/vi), thông báo nhắc đã localize
### Mục tiêu: CI và IPA — đạt khi: CI xanh, IPA mới
- [x] Dựng IPA — 13/12/2026, run 49072054270, output/2026-12/ipa_49072054270/
- [x] Tính năng "Dung lượng app" (hoãn 13/12/2026 theo yêu cầu: làm sau): canOpenURL nhận app đã cài + OCR ảnh chụp Dung lượng iPhone + hướng dẫn dọn từng app; gợi ý làm cả 3 phần: tự đo phần của app, thư viện hướng dẫn, OCR (chờ: chủ máy báo khi muốn làm) — 20/12/2026, hủy: tự hủy vì quá hạn chờ không có phản hồi

## Lỗi hộp thoại quyền ảnh không hiện trên iPhone iOS 26.0 (13/12/2026)
Đã thử (không được): mở Cài đặt khi không có hộp thoại, kích bằng fetch nhẹ, nút Để sau rồi xin lại khi quét, xóa app + cài lại. Bằng chứng: Info.plist IPA hỏng và IPA chạy được (49012605964) giống hệt, có đủ NSPhotoLibraryUsageDescription en/vi; lần cài chạy được 12:02 dùng Apple ID thứ nhất (bundle id com.hatvott.photocleaner.65AX9S3TDD); từ 17:48 Sideloadly dùng Apple ID thứ hai (có thể trên máy khác). Kết luận: không phải lỗi mã/cấu hình app, nằm ở máy hoặc lần ký.
- [x] Bắt nhật ký tccd khi bấm xin quyền — 13/12/2026, hủy: chủ máy khởi động lại iPhone thì hộp thoại quyền hiện, app chạy bình thường (lỗi do trạng thái tccd của máy, không phải mã app)

## Kế hoạch: Quét nhanh hơn cho thư viện lớn (tự lập 13/12/2026)
Người dùng báo 13/12: quét 9.000 ảnh vẫn hơi lâu. Chưa có số đo từng khâu trên iPhone nên làm phần chắc chắn không đổi thuật toán (không phải quét lại ảnh cũ), kèm số đo để vòng sau chọn đúng chỗ.
### Mục tiêu: Bỏ chờ thừa trong vòng quét — đạt khi: CI xanh, kết quả quét giữ nguyên thuật toán (algorithmVersion không đổi)
- [x] Ảnh chạy nối đuôi trong lượt 128 id (trước: lô 16 chờ ảnh chậm nhất), fetch PHAsset 1 lần mỗi lượt (trước: 1 truy vấn mỗi ảnh), song song theo số nhân 2–6 (trước: 3), feature print cũng fetch theo lô — 13/12/2026, commit e1ec8d7
- [x] Số đo mới trong Cài đặt > Đo đạc: thời gian chờ ảnh và tính mỗi ảnh, số luồng, số feature print mới — 13/12/2026
- [x] CI xanh và IPA — 14/12/2026, test run 49137346206 xanh (12m15s, gồm UI test quét trên máy ảo); IPA run 49137379154 tại output/2026-12/ipa_49137379154/
### Mục tiêu: Chọn bước tăng tốc tiếp theo bằng số đo — đạt khi: có dòng Đo đạc của lần quét đầy đủ trên iPhone
- [x] Đọc số đo sau khi chủ máy xóa chỉ mục và quét lại (chờ: ảnh chụp mục Cài đặt > Đo đạc sau lần quét 9.000 ảnh bằng IPA mới; gợi ý: chờ ảnh > 20 ms thì giảm cỡ thumbnail 512 xuống 256–300 (phải quét lại 1 lần, hiệu chuẩn lại ngưỡng mờ); feature print mới nhiều thì tạo feature print ngay trong pha quét; nếu tốc độ đã ≥ 40 ảnh/giây thì giữ) — 21/12/2026, hủy: tự hủy vì quá hạn chờ không có phản hồi
- [x] Hiện nhóm Chụp màn hình và Video lớn ngay sau bước liệt kê (chỉ cần metadata), trong lúc pha quét ảnh còn chạy — 15/12/2026, đã code (DetectionService.detectMetadataOnly, AppViewModel.showEarlyResults, trang chủ ghi "tạm tính"); CI xanh run 49565909599 (14m35s), IPA run 49569111658


- [ ] Thẻ nhắc "Đã xóa gần đây" ở trang chủ (đã duyệt 15/12/2026: ước tính từ lần xóa của app, nút Mở Ảnh / Tôi đã xóa rồi, ẩn khi dung lượng trống tăng lại, hết hạn 30 ngày) — đã code 15/12/2026, CI xanh run 49577932520, IPA 49581193355; còn thiếu thông báo sau 7 ngày (chưa làm) (chờ: đo trên iPhone thật; gợi ý: cài build TestFlight, thử xóa rồi xem thẻ)
- [x] Lỗi: mục ngoài Trùng lặp chưa chọn được ảnh để xóa (chủ máy báo 15/12/2026) (chờ: chưa tái hiện được từ mã, chạm ô vẫn gọi toggle; hỏi chủ máy: chạm ô không tick, hay không có ảnh tự tick, hay Chọn tất cả bắt trả phí?) — 22/12/2026, hủy: tự hủy vì quá hạn chờ không có phản hồi
- [x] Fast-forward main lên ci/macos (130b622) trên hatvott/ios-photo-cleaner, CI run 48999425610 xanh — 20/12/2026, người dùng KHÔNG duyệt; không chạy `git push origin ci/macos:main`. Main giữ nguyên, nhánh ci/macos vẫn là nhánh làm việc/build IPA. Gợi ý: chỉ hỏi lại khi người dùng nhắc phát hành hoặc cần main khớp ci/macos.

- [x] Sửa PrivacyInfo.xcprivacy (thêm SystemBootTime 35F9.1) và đặt phiên bản 1.0.0 — 23/12/2026, push fcdd828, CI run 51106845973 xanh sau chạy lại job test (lần đầu UI test lỗi chập chờn)
- [x] URL chính sách thật + email hỗ trợ — 29/12/2026. Bằng chứng: StoreConfig.swift:29 hatvott.github.io/picgon-site/privacy-vi, curl 200 cả privacy-vi và privacy-en; AboutConfig.supportEmail đã điền
- [ ] (B) Phát hành còn thiếu: tester TestFlight + cài thử, chọn build 2 cho bản 1.0.0, Submit for Review (chờ: người dùng làm trên App Store Connect)
- [x] Dựng fastlane + metadata en/vi, bỏ nút "Mở Ảnh" — 23/12/2026, 03_iOS/fastlane/ (Appfile, Deliverfile không nộp duyệt, lane metadata, tên Picgon, mô tả, từ khóa, ghi chú review; đủ giới hạn ký tự); đã bỏ nút photos-redirect (chưa build, chờ CI). CÒN: URL chính sách thật và email hỗ trợ (chờ người dùng), ảnh store

- [x] Đặt tên app và đổi bundle id — 24/12/2026, tên Picgon, bundle com.vhs.picgon (xem dòng "Đổi tên app Picgon" bên dưới; báo cáo 02_Bao_cao/Dat_ten_app_20261223.md)
- [ ] Thanh toán: tạo sản phẩm IAP trên App Store Connect (cần khóa ASC + Paid Apps Agreement, ngân hàng, thuế), thử Sandbox/TestFlight trên iPhone thật — hiện mã StoreKit 2 đã viết, mới thử bằng Products.storekit cục bộ [đã kiểm: StoreConfig.swift:6, Products.storekit] (chờ: Paid Apps Agreement, ngân hàng, thuế; gợi ý: bản 1.0 để Free, làm sau)
- [x] Đổi tên app Picgon, bundle com.vhs.picgon (kèm .refresh, .tests, .uitests, mã IAP …unlock/support2/3/5/10/20, tên hiển thị en+vi, Paywall/Ủng hộ) — 24/12/2026, đã push, CI run 51123846446 xanh (test). Chưa kiểm trùng "Picgon" (WIPO, Cục SHTT, App Store) — cần tra trước khi tạo app trên App Store Connect
- [x] CI ký + xuất IPA App Store bằng khóa API (job testflight trong ios.yml, chạy tay: `gh workflow run ios.yml --ref ci/macos -f testflight=true`) — 23/12/2026, run 51131920250: archive + ký Distribution + xuất IPA đạt (Xcode 26.3)
- [x] Tải bản lên TestFlight — 27/12/2026, bản 1.0.0 tải lên App Store Connect, Delivery UUID 6fc9d288-9d96-4e3a-ad35-cbafb495b776. Bằng chứng: log job testflight run 52051804846 ghi "UPLOAD SUCCEEDED with no errors, 1 warning" (SDK 26.2, cần SDK 27 từ 04/2027)
- [ ] Cài thử bản build trên iPhone qua TestFlight (chờ: người dùng bật tester nội bộ sau khi Apple xử lý build, báo kết quả mua hàng Sandbox)
- [x] Tạo 6 sản phẩm IAP (unlock + support2/3/5/10/20) trên App Store Connect, đặt giá USD, bản địa hóa en/vi — 27/12/2026. Bằng chứng: CI run 52053349241 (job iap, script 03_iOS/ci/asc_create_iap.py) kết luận success, 0 lỗi HTTP, ghi 6 ID sản phẩm
- [ ] Hoàn thiện IAP: ảnh chụp màn hình review cho từng IAP, giá các vùng khác, gắn IAP vào bản nộp duyệt (chờ: Paid Apps Agreement, ngân hàng, thuế xong; người dùng kiểm trên App Store Connect > Picgon > Monetization)

## Kế hoạch: Lên App Store Picgon (tự lập 27/12/2026)
Chi tiết: [[Checklist_len_AppStore_Picgon_20261227]]
### Mục tiêu: Sẵn sàng nộp duyệt — đạt khi: build đã qua TestFlight, metadata + ảnh + URL chính sách + IAP đủ, bạn bấm Submit
- [x] (B) Ký Paid Apps Agreement — hoãn, hủy khỏi bản 1.0 — 27/12/2026. Bằng chứng: người dùng nhắn bản đầu free; QUYET_DINH.md dòng 27/12
- [x] (B) Pháp nhân VHS, repo công khai hatvott/picgon-site — 27/12/2026, người dùng trả lời tin Telegram. Bằng chứng: tin "2 VHS, 3. Repo công khai nhé"; còn thiếu email hỗ trợ
- [x] (T) Đăng chính sách + thay URL trong StoreConfig.swift — 27/12/2026. Bằng chứng: https://hatvott.github.io/picgon-site/privacy-vi và /privacy-en trả 200; CI test run 52057304312 xanh (lần chạy lại; lần đầu UI smoke lỗi thất thường)
- [x] (T) Ảnh store tiếng Việt 6.9" — 27/12/2026, 5 ảnh 03_iOS/fastlane/screenshots/vi/ (màn chính, danh sách nhóm, xem trước xóa, chúc mừng, chế độ vuốt). Bằng chứng: CI shots run 52053780023 success, ảnh 1320x2868 (iPhone 16 Pro Max), mở xem màn chính thấy tên Picgon, dữ liệu giả lập
- [x] (T) Ảnh store en-US 6.9" chụp CI (run 52069991549) và đẩy lên App Store Connect — 27/12/2026. Bằng chứng: CI metadata run 52073481341 xanh, log "Successfully uploaded" 5 ảnh en-US + 5 ảnh vi; ảnh đã mở xem, giao diện tiếng Anh. Còn thiếu: ảnh cỡ 6.5"/iPad nếu Apple đòi
- [ ] (B) TestFlight: trả lời mã hóa, thêm tester, thử mua Sandbox trên iPhone (chờ: người dùng cài TestFlight trên iPhone; gợi ý: bản 1.0 free không cần Sandbox)
- [ ] (B) App Privacy "Data Not Collected" — người dùng báo đã khai (29/12) nhưng chưa kiểm  — 29/12/2026, người dùng báo đã khai xong. Bằng chứng: tin nhắn người dùng "Xong rồi"; tôi chưa tự kiểm trên App Store Connect (cần đăng nhập) (chờ: đăng nhập ASC để kiểm và Publish; gợi ý: nhắn "nộp" sau khi Publish)
- [x] (T) Gắn IAP vào bản nộp — hủy khỏi bản 1.0 (bản free), làm ở bản có thu tiền — 27/12/2026. Bằng chứng: QUYET_DINH.md
- [ ] (B) Bấm Submit for Review (chờ: App Privacy Publish + Pricing Free hoặc đăng nhập lại trình duyệt dùng chung; gợi ý: nhắn 'nộp')


## Cập nhật 27/12/2026 (phát hành)
- [x] Đẩy metadata en/vi, URL chính sách, danh mục, bản quyền và 5 ảnh store vi lên App Store Connect — 27/12/2026. Bằng chứng: CI run 52069799168 xanh, log "Successfully uploaded screenshots", precheck không lỗi
- [x] Email hỗ trợ hatvott@gmail.com vào trang chính sách và StoreConfig.swift:47 — 27/12/2026. Bằng chứng: curl trang privacy-vi thấy email; push ci/macos 337280d
- [x] Thông tin liên hệ review (Harry Tran, +84984444728, hatvott@gmail.com) đã đẩy lên App Store Connect — 27/12/2026. Bằng chứng: CI metadata run 52075986734 success, log "Uploading app review information", precheck không lỗi; commit "metadata: thông tin liên hệ review" trên ci/macos
- [ ] Gắn IAP vào bản nộp, ảnh review IAP; chọn build 1.0.0 cho phiên bản (chờ: cần Paid Apps Agreement, bản 1.0 free bỏ qua; gợi ý: làm ở bản có thu tiền)
- [x] BRD Premium 1.1 viết xong — 27/12/2026, docs/yeu_cau/BRD-1-Premium-1.1.md. Bằng chứng: đã ghi file, đủ 9 mục
- [x] BRD-1 Premium 1.1 duyệt — 27/12/2026 (gợi ý mục 8 được chấp nhận). Bằng chứng: BRD-1 trạng thái Đã duyệt

## Kế hoạch: Premium 1.1 nén + nhóm tài liệu (duyệt 27/12/2026)
### Mục tiêu: Duyệt lần 2 (prototype + ADR + kế hoạch) — đạt khi: người dùng duyệt gói 2/2
- [x] Prototype 3 màn Nén, Xác nhận, Tài liệu&chat — 27/12/2026 (HTML demo, không bấm điều hướng, ảnh tĩnh). Bằng chứng: mở docs/prototype/premium11.png thấy đủ 3 màn
- [x] ADR-001 chọn công nghệ (AVAssetExportSession/VideoToolbox, Vision) trong docs/adr/ADR-001.md — 27/12/2026. Bằng chứng: docs/adr/ADR-001-Premium-1.1.md đã ghi
- [x] Kế hoạch có ước lượng — 27/12/2026, "chưa đủ lịch sử". Bằng chứng: docs/ke_hoach/KH-Premium-1.1.md đã ghi
- [x] Gửi gói 2/2 — 27/12/2026, chờ duyệt
### Mục tiêu: Triển khai 1.1 — đạt khi: CI xanh, build 1.1 lên TestFlight
- [x] Đặc tả US Nén và Nhóm mới — 27/12/2026. Bằng chứng: docs/dac_ta/US-Premium-1.1.md đủ US-1..5 có Given/When/Then
- [x] Logic nén (CompressionPlanner: ngưỡng, ước tính, kiểm bản nén) + 6 test — 27/12/2026. Bằng chứng: CI run 52094729045 xanh, log CompressionPlannerTests passed
- [x] Nén video phía app: CompressionService (HEVC 1080, kiểm bản nén, lưu giữ ngày/vị trí, hủy được), CompressionView (ước tính miễn phí, nén cần Premium, hộp thoại xóa gốc), lối vào ở Dashboard — 27/12/2026. Bằng chứng: CI run 52096940481 "TEST BUILD SUCCEEDED", test job xanh; chưa chạy trên iPhone
- [x] Nén ảnh lớn ≥8 MB (US-4): PhotoCompressionService (ImageIO HEIC 0,8, giữ metadata, kiểm bản nén), mục "Large photos" ở màn Nén, dùng chung hộp thoại xóa gốc, gating Premium, test isValidPhotoOutput — 27/12/2026. Bằng chứng: CI run 52101277318 success; chưa chạy trên iPhone, tỷ lệ nén chưa đo
- [x] Nối xóa gốc sau nén vào thẻ "Đã xóa gần đây" (AppViewModel.recordExternalDeletion, gọi ở CompressionView.deleteOriginal) — 27/12/2026. Bằng chứng: CI run 52103328443 success; chưa thử trên iPhone
- [x] Thêm bản dịch vi cho chuỗi màn Nén và màn Documents & chat vào Localizable.xcstrings — 27/12/2026, 21 khóa vi. Bằng chứng: json.load đọc lại file OK, git diff +232 dòng; chưa build CI
- [ ] Đo nén thật trên iPhone: % tiết kiệm, giây/phút video (cần TestFlight) (chờ: cần iPhone thật + TestFlight; gợi ý: cài build và gửi số đo)
- [x] Phân nhóm tài liệu/hóa đơn/ảnh chat: DocumentClassifier + 7 test, DocumentScanService (Vision), màn Documents & chat (xem miễn phí, xóa theo nhóm cần Premium, qua hộp thoại hệ thống) — 27/12/2026. Bằng chứng: CI run 52099121852 xanh, DocumentClassifierTests passed, TEST BUILD SUCCEEDED; độ đúng chưa đo
- [ ] Đo độ đúng phân nhóm trên 200 ảnh mẫu thật (mục tiêu ≥85%) và tốc độ quét (chờ: cần iPhone thật + TestFlight; gợi ý: cài build và gửi số đo)
- [x] Gating Premium + CI xanh — 27/12/2026. Bằng chứng: CompressionView.start/startPhoto và DocumentGroupsView.swift:92 chặn bằng store.isUnlocked rồi mở PaywallView; xem ước tính/quét miễn phí; CI run 52103328443 success
- [ ] Tải bản 1.1.0 (nâng MARKETING_VERSION, build number) lên TestFlight (chờ: người dùng duyệt tải TestFlight, quy tắc project hỏi từng lần; gợi ý: duyệt, lệnh gh workflow run ios.yml --ref ci/macos -f testflight=true)
- [x] Duyệt gói 2/2 Premium 1.1 — 27/12/2026. Bằng chứng: người dùng duyệt PA_20261227_1723

- [x] CI test bản 1.0 free (StoreConfig.paymentsEnabled=false) xanh — 27/12/2026. Bằng chứng: run 52114325130 conclusion success
- [x] Tải bản free lên TestFlight thay build cũ — 29/12/2026, build 2. Bằng chứng: run 52555053853 success, job testflight success
- [ ] Bản có thu tiền sau này: đặt paymentsEnabled=true, ký Paid Apps Agreement, gắn IAP (chờ: người dùng quyết thời điểm)

## Kế hoạch: Game chờ quét (tự lập 27/12/2026)
### Mục tiêu: Duyệt BRD-2 — đạt khi: người dùng duyệt BRD-2
- [x] BRD-2 viết xong — 27/12/2026. Bằng chứng: docs/yeu_cau/BRD-2-Game-cho-quet.md đủ 9 mục
- [x] Duyệt BRD-2 — 29/12/2026 (người dùng duyệt PA_20261227_2118; gợi ý mục 8 giữ nguyên: bản 1.1, không làm mờ mặc định, điểm lưu trên máy). Bằng chứng: PA_20261227_2118.md dòng 3 'đã duyệt 29/12/2026 22:17'
### Mục tiêu: Gói duyệt lần 2 — đạt khi: prototype + ADR-001 + kế hoạch được duyệt
- [x] Prototype 2 game, ADR, kế hoạch có ước lượng — 29/12/2026. Bằng chứng: docs/prototype/game_cho_quet.png, docs/adr/ADR-002-Game-cho-quet.md, docs/ke_hoach/KH-Game-cho-quet.md

## Kế hoạch: Game chờ quét (duyệt 29/12/2026)
### Mục tiêu: Gói duyệt lần 2 game — đạt khi: prototype + ADR + kế hoạch có ước lượng viết xong và người dùng duyệt
- [x] Prototype 2 game + nút vào ở màn quét — 29/12/2026. Bằng chứng: docs/prototype/game_cho_quet.png (3 màn, nhãn DEMO) chụp từ game_cho_quet.html
- [x] ADR-002 công nghệ game — 29/12/2026. Bằng chứng: docs/adr/ADR-002-Game-cho-quet.md đủ 8 quyết định
- [x] Kế hoạch KH-Game có ước lượng — 29/12/2026. Bằng chứng: docs/ke_hoach/KH-Game-cho-quet.md, số từ 5 lượt trong runs.jsonl (0,49–1,22 USD/lượt)
- [x] Duyệt gói 2/2 game — 29/12/2026. Bằng chứng: người dùng nhắn 'Làm đầy đủ để đẩy lên store nhé' sau khi nhận gói
### Mục tiêu: Triển khai game — đạt khi: CI xanh, game chạy trong build 1.1
- [x] Đặc tả US game — gộp vào BRD-2 mục 3 và ADR-002, không viết file riêng (hủy: BRD-2 đã đủ quy trình và tiêu chí)
- [x] Mã Ghép cặp + test logic — 29/12/2026. Bằng chứng: CI run 52551403492 success (test job gồm GameLogicTests 7 ca + TEST BUILD SUCCEEDED); chưa chạy trên iPhone, hiệu năng chưa đo
- [x] Mã Giữ hay xóa + test logic — 29/12/2026 (xóa qua màn GameReviewSheet riêng, không qua DeletePreviewView vì ảnh game không nằm trong kết quả quét). Bằng chứng: CI run 52551403492 success (test job gồm GameLogicTests 7 ca + TEST BUILD SUCCEEDED); chưa chạy trên iPhone, hiệu năng chưa đo
- [x] Nút vào ở màn quét, chọn ngẫu nhiên, điểm lưu trên máy, chữ en+vi, công tắc làm mờ — 29/12/2026. Bằng chứng: CI run 52551403492 success (test job gồm GameLogicTests 7 ca + TEST BUILD SUCCEEDED); chưa chạy trên iPhone, hiệu năng chưa đo
- [x] CI xanh — 29/12/2026. Bằng chứng: CI run 52551403492 success (test job gồm GameLogicTests 7 ca + TEST BUILD SUCCEEDED); chưa chạy trên iPhone, hiệu năng chưa đo
- [x] Tải bản có game lên TestFlight — 29/12/2026, build 2 (1.0.0). Bằng chứng: run 52555053853 conclusion success, job testflight success; Apple còn xử lý, chưa cài thử trên iPhone
- [ ] Đo trên iPhone: game không làm quét chậm quá 5%, 60 fps, RAM thêm <50 MB (chờ: cần iPhone thật + TestFlight; gợi ý: cài build và gửi số đo)
- [x] Mời tester nội bộ TestFlight (nhóm Internal, build 2 VALID) — 29/12/2026. Bằng chứng: CI run 52559950584, log "tester harrytran@congtyhuyhoang.com : đã thêm"; hatoptin@gmail.com báo "cannot be assigned" (có thể đã là tester hoặc thiếu quyền). Script 03_iOS/ci/asc_testflight_invite.py
- [ ] Người dùng nhận lời mời TestFlight, cài build 2 trên iPhone (nếu không thấy mời: trong App Store Connect > Users and Access bật quyền TestFlight cho Apple ID dùng trên iPhone) (chờ: người dùng cài TestFlight; gợi ý: bật quyền TestFlight cho Apple ID)

- [x] Build 5 (có thẻ đánh giá + game) lên TestFlight, ảnh store vi + en-US chụp lại và đẩy lên App Store Connect, độ tuổi đã điền, build 5 gắn vào bản 1.0 — 31/12/2026. Bằng chứng: CI run 52967540017 (UPLOAD SUCCEEDED), 52977590814 (metadata, log Uploaded 10 ảnh), 52988255300 (log "build gắn: 5")
- [ ] Nộp duyệt bản 1.0 (chờ: bạn vào App Store Connect: (1) App Privacy bấm Publish; (2) Pricing and Availability chọn Free + chọn quốc gia, rồi nhắn "nộp"; gợi ý: làm xong nhắn tôi chạy `gh workflow run ios.yml --ref ci/macos -f submit=true`)
- [ ] Đăng nhập lại vhs-trinh-duyet vào App Store Connect (chờ: đăng nhập lại vhs-trinh-duyet trên /cai-dat; kiểm 31/12/2026 vẫn ra trang login) để tôi tự làm App Privacy Publish + Pricing Free
- [x] Kiểm tra lại run CI bằng gh run view (52967540017, 52977590814, 52988255300, 52551403492) và ghi kết luận lint/test (đạt khi: log mở lại thấy success) — 31/12/2026: 4 run đã mở lại bằng gh run view. Bằng chứng: 52967540017, 52977590814, 52551403492 success; 52988255300 job test success, job submit failure đúng như dự kiến (log "build gắn: 5", Apple báo không nộp được do App Privacy/Pricing chưa xong)
- [x] Thêm bước lint (SwiftLint) vào .github/workflows/ios.yml hoặc ghi rõ "chưa có lint" ở dòng CI (đạt khi: workflow có bước lint chạy xanh) — 31/12/2026: thêm job lint (SwiftLint --strict, 7 luật cú pháp, .swiftlint.yml). Bằng chứng: run 52991208449 job lint success; job test đang chạy lúc ghi
- [ ] Tách phần còn thiếu của M0–M4 đã "hủy" thành việc đo thật trên iPhone (chờ: người dùng cài TestFlight và gửi số đo; gợi ý: màn Cài đặt/Đo đạc)
- [x] Ghi kết quả job test run 52991208449 và chạy lại nếu đỏ (đạt khi: gh run view thấy test success) — 31/12/2026. Bằng chứng: gh run view 52991208449 job test success, job lint success
- [ ] Kiểm trên iPhone các TODO(Mac) ở FeaturePrintService.swift:192,227,333 (hướng ảnh xoay, archive, crop) (chờ: cần iPhone thật + TestFlight; gợi ý: gộp với lượt đo Đo đạc)
- [x] Rà 29 dòng TODO trong 03_iOS/*.swift: xóa cái đã lỗi thời, giữ cái cần kiểm trên iPhone kèm mã việc (đạt khi: grep TODO chỉ còn dòng gắn việc chờ iPhone trong TASKS.md) — 31/12/2026: xóa 3 TODO biên dịch đã lỗi thời (PaywallView, PhotoCleanerApp, ScanCoordinator), còn 22 TODO(Mac) cần iPhone. Bằng chứng: git diff chỉ xoá dòng chú thích; CI push kiểm build
- [ ] Đóng 22 TODO(Mac) còn lại trong 03_iOS (đo, Vision, BGTask, StoreKit) (chờ: cần iPhone thật + TestFlight; gợi ý: gộp với lượt đo Đo đạc)
- [x] Xác nhận CI xanh sau commit xóa TODO (đạt khi: gh run view job test success) — 31/12/2026. Bằng chứng: gh run view 52993775778 job test success, job lint success
