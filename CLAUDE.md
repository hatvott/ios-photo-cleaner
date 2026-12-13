# CLAUDE.md — 22.iOS_Photo_Cleaner (nguyên tắc riêng)

Bối cảnh: VHS (= cá nhân của chủ máy, xác nhận 13/12/2026): app/sản phẩm thuộc VHS, không phải OSP; git/GitHub dùng tài khoản hatvott; bên kiểm soát dữ liệu ghi VHS, tên pháp nhân đầy đủ chờ xác nhận; không dùng thương hiệu, số liệu OSP. Xem `D:\1.OSP\00_Boi_canh_phap_nhan.md`.

Project cá nhân của chủ máy: làm app iOS dọn ảnh (trùng, giống, mờ, chụp màn hình...) từ bản Android ECleanup đã phát hành.

## Nguyên tắc & đầu ra

- Đây là project CÁ NHÂN: git/GitHub dùng tài khoản hatvott (không dùng hatvosp). Push git lên repo hatvott/ios-photo-cleaner (mọi nhánh, kể cả fast-forward main) được TỰ LÀM, không hỏi (người dùng cho phép 07/12/2026). Vẫn hỏi từng lần: push --force, tạo repo mới, đổi repo sang công khai, đăng App Store/TestFlight, gửi ra ngoài.
- Mã Android trong `01_Nguon/ECleanup-AI-Photo-Cleaner` là của chủ máy, được tái sử dụng toàn bộ (thuật toán, tài nguyên, tài liệu). Không sửa file trong thư mục này.
- App iOS dùng lại biểu tượng của bản Android (01_Nguon/.../docs/icon/).
- Xử lý ảnh chạy trên máy (Vision/Core ML), không gửi ảnh ra ngoài.
- Chưa viết code app khi người dùng chưa duyệt đề xuất kiến trúc.
- Máy hiện tại là Windows: không build Xcode được; mọi khẳng định về build, hiệu năng ghi rõ "cần kiểm trên Mac/CI".
- Số hiệu năng, độ chính xác chưa đo trên thiết bị thì ghi là mục tiêu/giả định.

## Thư mục

- `01_Nguon/` mã nguồn tham chiếu (Android).
- `02_Bao_cao/` báo cáo, đề xuất, tóm tắt kỹ thuật.
- `03_iOS/` (khi được duyệt) mã nguồn app iOS.
- `docs/phuong_an/` phương án đã trình (hub tự lưu).
- Gốc: NOTES.md, TASKS.md, QUYET_DINH.md, CLAUDE.md.

## Nhật ký nguyên tắc

- 06/12/2026 — Tạo file; project cá nhân dùng git hatvott; tái sử dụng toàn bộ mã Android (người dùng nhắn Telegram).
- 11/12/2026 — Biểu tượng app iOS dùng lại icon Android (người dùng nhắn Telegram).
- 07/12/2026 — Push git trong project này tự làm, không hỏi (trừ --force, repo mới/công khai, phát hành) (người dùng nhắn Telegram).
