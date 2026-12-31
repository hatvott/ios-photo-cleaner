# Đặc tả Premium 1.1 — Đã duyệt 27/12/2026 (theo BRD-1 đã duyệt, ADR-001)
Cờ Premium = StoreKit 2 hiện có (StoreConfig). Mọi xử lý trên máy.

## US-1 Xem ước tính nén (miễn phí)
Là người dùng, tôi mở màn Nén để thấy danh sách video/ảnh lớn kèm dung lượng ước tính tiết kiệm.
- Given đã cấp quyền thư viện, When mở Nén, Then thấy danh sách sắp theo dung lượng giảm dần, mỗi dòng gốc → ước tính, tổng ước tính có thể gỡ.
- Given video chưa tải về máy (iCloud), Then dòng hiện nhãn "Chưa tải về" và không cho nén.
- Ước tính = dung lượng gốc × hệ số mức Cân bằng (mặc định 0,55; chỉnh sau khi đo).
## US-2 Nén (Premium)
- Given không Premium, When bấm Nén, Then hiện màn Premium, không nén.
- Given Premium, When bấm Nén, Then tạo bản nén vào thư viện (giữ ngày chụp, vị trí), hiện tiến độ, hủy được; hủy thì xóa bản dở, gốc không đổi.
- Given nén xong, Then kiểm bản mới phát được (đọc được track video, thời lượng sai lệch ≤0,5 giây) trước khi sang US-3; lỗi thì báo, không đề nghị xóa gốc.
## US-3 Xác nhận xóa gốc
- Given bản nén hợp lệ, Then hiện gốc/mới, 2 nút "Xóa gốc, gỡ X" và "Giữ cả hai". Xóa gốc dùng hộp thoại xóa của iOS (vào Đã xóa gần đây), ghi vào thẻ "Đã xóa gần đây" hiện có.
- Dung lượng "đã gỡ" chỉ tính sau khi người dùng xác nhận xóa.
## US-4 Nén ảnh lớn (Nên có)
- Ảnh ≥ 8 MB: HEIC chất lượng 0,8 qua ImageIO, giữ EXIF; cùng luồng US-2, US-3.
## US-5 Nhóm Tài liệu / Hóa đơn / Ảnh chat
- Given quét xong, Then có 3 nhóm gợi ý; ảnh vào nhóm khi Vision phân loại document/receipt (độ tin cậy ≥0,6) hoặc, với chat, không có EXIF máy ảnh và kích thước thuộc danh sách thường gặp.
- Xem miễn phí; "Xóa theo nhóm" là Premium; xóa luôn qua xác nhận, không tự xóa. Mỗi ảnh gỡ khỏi nhóm được (đánh dấu giữ).
- Mục tiêu độ đúng ≥85% trên 200 ảnh mẫu (chưa đo).
## Ngoài phạm vi
OCR trích nội dung, nén nền, đám mây, album khóa.
