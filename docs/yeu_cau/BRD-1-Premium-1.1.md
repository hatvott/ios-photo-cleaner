# BRD-1 Picgon Premium 1.1 — thêm nén video/ảnh lớn và nhóm ảnh tài liệu/hóa đơn/ảnh chat, để tăng dung lượng gỡ được và lý do mua Premium

| Ngày | Người lập | Pháp nhân | Trạng thái |
| 27/12/2026 | nv:po-lead, nv:ba-lead | VHS | Đã duyệt 27/12/2026 (mức nén Cân bằng; thay gốc sau xác nhận; ước tính miễn phí, thực hiện Premium) |

Hai tính năng do người dùng chọn 27/12/2026 (từ 5 ứng viên). Làm sau khi 1.0.0 nộp duyệt. Mọi số dưới đây là mục tiêu/giả định, chưa đo.

## 1. Vấn đề và mục tiêu
- Hiện tại: app gỡ ảnh trùng, giống, mờ, chụp màn hình. Video và ảnh dung lượng lớn (thường chiếm phần lớn bộ nhớ) chưa xử lý; ảnh tài liệu, hóa đơn, ảnh nhận qua chat nằm lẫn trong thư viện. Số đo hiện tại chưa có (1.0.0 chưa phát hành).
- Mục tiêu: người dùng gỡ thêm dung lượng mà không mất nội dung; có lý do rõ để mua Premium.
- Số đo thành công (mục tiêu): (a) nén 1 video 1 phút 4K tiết kiệm ≥40% dung lượng, hình không lỗi mắt thường thấy; (b) phân nhóm tài liệu/hóa đơn/chat đúng ≥85% trên 200 ảnh mẫu tự gán nhãn; (c) tỷ lệ mở màn Nén hoặc Nhóm mới ≥30% người dùng hoạt động; (d) không tăng crash so với 1.0.0 (đo qua Xcode Organizer).

## 2. Người dùng và các bên
Người dùng iPhone đầy bộ nhớ (trả tiền qua IAP); chủ máy VHS là PO và người duyệt; Apple duyệt bản. Người dùng cần: an toàn (không mất ảnh gốc ngoài ý muốn), nhanh, rõ tiết kiệm bao nhiêu.

## 3. Quy trình
Hiện nay: quét → xem nhóm → xóa. Mong muốn thêm: (1) Nén: danh sách video/ảnh lớn kèm dung lượng ước tính tiết kiệm → chọn mức nén → tạo bản nén vào thư viện → hỏi xóa bản gốc (vào "Đã xóa gần đây" của iOS). (2) Nhóm tài liệu/hóa đơn/ảnh chat: tự phân nhóm khi quét → người dùng xem, xóa hoặc giữ.

## 4. Phạm vi
- Phải có: màn Nén video; nhóm Tài liệu/Hóa đơn; nhóm Ảnh chat; xem trước trước/sau; chỉ xóa gốc khi người dùng xác nhận.
- Nên có: nén ảnh lớn (HEIC/JPEG); hiện tổng dung lượng sẽ gỡ.
- Để sau: nén hàng loạt chạy nền; OCR trích nội dung hóa đơn.
- Ngoài phạm vi: lưu trữ đám mây, gửi ảnh ra ngoài, quét danh bạ, album khóa Face ID.
- Gating Premium (đề xuất): xem danh sách và ước tính miễn phí; thực hiện nén và xóa theo nhóm mới là Premium.

## 5. Ràng buộc
Xử lý trên máy (Vision/AVFoundation), không gửi ảnh ra ngoài; giữ App Privacy "Data Not Collected"; không thêm quyền mới (đã có quyền thư viện ảnh). Bản nén giữ ngày chụp, vị trí (metadata). Máy Windows không build: kiểm trên CI/iPhone. IAP dùng 6 sản phẩm đã tạo, không thêm sản phẩm.

## 6. Phi chức năng (mục tiêu)
Nén 1 video 1 phút ≤60 giây trên iPhone đời gần đây; phân nhóm thêm ≤15% thời gian quét hiện tại; hủy nén giữa chừng không mất file gốc; hoạt động offline.

## 7. Rủi ro và giả định
- Nén làm hỏng hoặc mất video — mất dữ liệu người dùng — luôn tạo bản mới trước, chỉ xóa gốc sau khi xác nhận, kiểm bản mới phát được.
- Phân loại sai tài liệu/chat — xóa nhầm ảnh quý — chỉ gợi ý nhóm, không tự xóa, xác nhận trước khi xóa.
- Apple từ chối vì thêm tính năng sau khi nộp — chậm hạn — làm trong bản 1.1, không đụng 1.0.0.
- Giả định: iCloud Photos bật có thể làm video chưa tải về máy; app bỏ qua hoặc báo rõ.

## 8. Câu hỏi cần chốt
1. Mức nén mặc định: Cân bằng (gợi ý, ~40–50%) / Chất lượng cao / cho người dùng chọn 3 mức.
2. Ảnh nén có thay ảnh gốc sau xác nhận (gợi ý) hay luôn giữ cả hai?
3. Gating: ước tính miễn phí, thực hiện là Premium (gợi ý) hay khóa cả màn?

## 9. Ước lượng
Chưa đủ lịch sử (cần ≥5 mẫu cùng loại trong runs.jsonl; chưa tra). Không tự điền.

Nguồn: tin người dùng 27/12/2026 (chọn 1 và 5), TASKS.md dòng Premium 1.1. Số đo đều là mục tiêu/giả định.
