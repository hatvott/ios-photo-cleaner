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
- [ ] Máy build (chờ: Mac Apple silicon RAM ≥16 GB, mua hay mượn, hay thuê Mac từ xa — gợi ý: thuê Mac từ xa cho M0–M1 nếu chưa chắc theo đuổi lâu dài, sau đó mua Mac mini; CI macOS chỉ để build/test)
- [ ] Tài khoản Apple Developer (chờ: đăng ký 99 USD/năm dưới tên cá nhân hay tổ chức — gợi ý: dùng Personal Team miễn phí ở M0–M2, đăng ký cá nhân trước M4)
- [ ] Thiết bị thử (chờ: iPhone nào — gợi ý: 1 iPhone đời mới ≥128 GB để riêng cho thư viện thử 50.000 ảnh, thêm 1 máy đời cũ nếu có sẵn)
- [ ] Tên app (chờ: giữ "ECleanup AI" hay đặt tên mới — gợi ý: giữ ECleanup AI sau khi kiểm trùng tên trên App Store)
- [ ] Mô hình kinh doanh (chờ: chọn 1 — gợi ý: miễn phí có giới hạn + mua một lần, không quảng cáo ở bản đầu; phương án khác: giữ AdMob như bản Android)
- [ ] Người gán nhãn bộ ảnh kiểm (chờ: ai gán — gợi ý: chủ máy gán 2.000 ảnh, 1 người khác gán lại 300 ảnh để đo mức đồng thuận)
- [x] Đưa project vào git cục bộ — 06/12/2026, nhánh main, tác giả hatvott, 01_Nguon và ảnh thử không đưa vào repo; chưa có remote
- [ ] Tạo repo riêng tư trên hatvott và push (chờ: duyệt khi muốn chạy CI macOS — cần đăng nhập gh tài khoản hatvott, hiện gh chỉ có hatvosp)
- [x] M0-a (làm trên Windows): khung mã iOS — 06/12/2026, 03_iOS/ (21 file Swift ~2.500 dòng, XcodeGen, package PhotoCleanerCore + test, PhotoKit/Vision/GRDB/BGTask, SwiftUI tối thiểu, workflow CI); review đọc mã đạt, CHƯA build, 16 TODO(Mac) trong 03_iOS/README.md
- [x] M1-a (làm trên Windows): bộ công cụ đo — 06/12/2026, 04_Do_luong/ (sinh biến thể, thuật toán tham chiếu, đo P/R, 11/11 test đạt); kết quả bộ tổng hợp: 04_Do_luong/ket_qua/ket_qua_bo_tong_hop_20261206.md
- [ ] Chuẩn bị bộ ảnh thật có nhãn (chờ: chủ máy chọn ~250 ảnh gốc + ảnh giống/mờ thật vào 04_Do_luong/_anh_that/ theo README — gợi ý: lấy từ thư viện điện thoại, ảnh chỉ để trên máy, không commit)
- [ ] Quyết xử lý ảnh xoay 90/180 và cắt viền 10% (pHash bỏ sót gần hết trên bộ tổng hợp) — gợi ý: so thêm hash 4 hướng xoay trong bước lọc ứng viên, đo lại trên ảnh thật rồi chốt (dev tự quyết ở M1)
- [ ] M0-b: mở 03_iOS trên Mac, build, chạy trên iPhone, đếm PHAsset (cần Mac + iPhone)
- [ ] M1: bộ ảnh nhãn + harness đo + prototype 4 bộ phát hiện
- [ ] M2: luồng quét lô, chỉ mục GRDB, quét tăng dần
- [ ] M3: giao diện SwiftUI, xóa, BGProcessingTask
- [ ] M4: TestFlight, thanh toán, privacy policy, nộp App Review (đăng App Store chỉ khi chủ duyệt)
