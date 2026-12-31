# Kế hoạch game chờ quét — Đã duyệt 29/12/2026
Bước (xem TASKS.md, mục Kế hoạch Game chờ quét duyệt 29/12/2026): prototype + ADR-002 + kế hoạch → duyệt 2/2 → đặc tả US → Ghép cặp → Giữ hay xóa → nút vào, chọn ngẫu nhiên, lưu điểm, chữ en+vi → CI xanh → vào build 1.1.

Ước lượng (nv:uoc-luong; nguồn runs.jsonl của hub, 5 lượt viết mã cùng loại ngày 27/12/2026: tính năng Nén video, Nén ảnh, Nhóm tài liệu, gating, nối xóa gốc):
- Mỗi lượt viết mã: chi phí 0,49–1,22 USD (trung vị 0,65), thời gian chạy 15–20 phút.
- Game cần khoảng 6 lượt (đặc tả, 2 game, nút vào + lưu, CI + sửa lỗi, dự phòng): khoảng 3–5 USD, 1,5–2 giờ máy chạy, chưa tính chờ CI và thời gian người dùng duyệt.
- Mẫu mới 5 lượt, cùng một người dùng và một ngày: độ tin cậy trung bình; số này là ước lượng, không phải cam kết.

Rủi ro: game làm quét chậm (đo trên iPhone); ảnh iCloud chưa tải làm thiếu ảnh cho lưới (cần tối thiểu 6 ảnh, thiếu thì chỉ cho Giữ hay xóa hoặc ẩn nút); không build được trên Windows nên lỗi chỉ lộ ở CI.
Phụ thuộc: bản 1.0 free nộp duyệt trước; game đi cùng 1.1.
