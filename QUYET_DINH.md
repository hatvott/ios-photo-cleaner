# Quyết định — 22.iOS_Photo_Cleaner

- 06/12/2026 — Duyệt phương án nghiên cứu: tóm tắt bản Android, đề xuất kiến trúc iOS, TASKS.md, báo cáo .md — để có cơ sở trước khi viết code — Telegram ([[PA_20261206_1726]])
- 06/12/2026 — Tái sử dụng toàn bộ mã, tài nguyên Android ECleanup; đây là project cá nhân — chủ máy là chủ mã nguồn — Telegram
- 06/12/2026 — Git: project cá nhân dùng tài khoản hatvott, dự án OSP dùng hatvosp — tách tài sản cá nhân và công ty — Telegram
- 06/12/2026 — Báo cáo chỉ .md, đặt ở 02_Bao_cao/; NOTES/TASKS/QUYET_DINH ở gốc — người dùng không chọn khác, theo phương án gợi ý — điều hành tự quyết
- 06/12/2026 — Duyệt đề xuất kiến trúc iOS, bắt đầu triển khai phần làm được trên Windows (khung mã iOS, bộ công cụ đo) — người dùng nhắn "Triển đi" — Telegram ([[De_xuat_kien_truc_iOS_PhotoCleaner_20261206]])
- 06/12/2026 — Dùng máy Mac sẵn có của chủ máy để build M0-b (không thuê Mac từ xa) — chủ máy báo có Mac — Telegram ([[Huong_dan_build_tren_Mac_20261206]])
- 06/12/2026 — Hoàn thiện mã đủ tính năng trên Windows trước, test trên Mac một lần sau; chọn theo gợi ý: CI macOS trên repo riêng tư hatvott, miễn phí 50 ảnh/ngày + mua một lần không quảng cáo, tên hiển thị ECleanup AI — người dùng duyệt phương án — Telegram ([[PA_20261206_1904]])
- 07/12/2026 — Tự động push git lên repo hatvott/ios-photo-cleaner, không cần hỏi (trừ --force, repo mới/công khai, phát hành) — người dùng nhắn "Tự động đẩy git ko cần phải hỏi tôi" — Telegram
- 11/12/2026 — Duyệt phương án đồng bộ giao diện iOS với Android: dựng ảnh mẫu 3 mức A/B/C cho chọn trước khi sửa mã; cài thử iPhone bằng Sideloadly theo gợi ý — người dùng duyệt phương án — Telegram ([[PA_20261211_0153]])
- 11/12/2026 — App iOS dùng lại biểu tượng của bản Android — giữ nhận diện đồng nhất — người dùng nhắn Telegram
- 11/12/2026 — Giao diện iOS đồng bộ với Android mức B — theo gợi ý trong [[PA_20261211_0153]] — người dùng nhắn "B nhed" — Telegram
- 11/12/2026 — Duyệt làm nốt tính năng iOS đủ 3 mốc (video, vuốt chọn, lịch sử, nhắc dọn, hướng dẫn, giới thiệu) — theo phương án gợi ý — Telegram ([[PA_20261211_2000]])
11/12/2026 — Duyệt phương án sửa lag/quét chậm (tiến độ, nạp trước, ảnh iCloud, build tối ưu, số đo) — app lag và quét chậm trên iPhone thật — Telegram ([[PA_20261211_2337]])
- 12/12/2026 — Chuyển repo hatvott/ios-photo-cleaner sang công khai (người dùng tự chuyển) — để GitHub Actions chạy lại miễn phí — Telegram
12/12/2026 — Đổi mô hình: xóa cơ bản miễn phí, xin 5 sao sau lần xóa 1, ủng hộ cà phê sau lần xóa 2 (hỏi một lần), Premium 20$ trọn đời — người dùng muốn thế và đã duyệt — PA_20261212_1941
27/12/2026 — Duyệt BRD-1 Premium 1.1: nén Cân bằng, thay gốc sau xác nhận, ước tính miễn phí/thực hiện Premium — theo gợi ý mục 8 — người dùng duyệt qua Telegram (PA_20261227_1640)
27/12/2026 — Duyệt gói 2/2 Premium 1.1 (prototype, ADR-001, kế hoạch) — triển khai thẳng — người dùng duyệt qua Telegram (PA_20261227_1723)
27/12/2026 — Bản 1.0 miễn phí hoàn toàn: mở sẵn mọi tính năng (kể cả Nén, Tài liệu), ẩn mua/ủng hộ; chưa cần Paid Apps Agreement; bật thu tiền ở bản sau — người dùng nhắn "Tạm thời bản đầu tiên sẽ free trước" — Telegram
27/12/2026 — Game chờ quét: chơi Ghép cặp ảnh và Giữ hay xóa, ngẫu nhiên mỗi lần chờ; BRD-2 chờ duyệt — người dùng nhắn '1 và 3 ngẫu nhiên cho mỗi lần chờ' — Telegram
29/12/2026 — Duyệt BRD-2 game chờ quét (vào bản 1.1, không làm mờ ảnh mặc định, điểm lưu trên máy) — người dùng duyệt phương án — PA_20261227_2118
