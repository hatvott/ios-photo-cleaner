# BRD-2 Picgon — 2 game mini chơi trong lúc chờ quét, chọn ngẫu nhiên mỗi lần chờ

| Ngày | Người lập | Pháp nhân | Trạng thái |
| 27/12/2026 | nv:po-lead, nv:ba-lead | VHS | Đã duyệt lần 1 (29/12/2026) |

Người dùng chọn 27/12/2026: game 1 (Ghép cặp ảnh) và game 3 (Giữ hay xóa), mỗi lần chờ ra ngẫu nhiên một trong hai. Mọi số dưới đây là mục tiêu/giả định, chưa đo.

## 1. Vấn đề và mục tiêu
- Quét thư viện lớn mất nhiều phút (số đo thật chưa có, đang chờ đo feature print). Người dùng nhìn thanh tiến độ dễ thoát app.
- Mục tiêu: giữ người dùng ở lại trong lúc quét, đồng thời dẫn họ làm đúng việc của app (nhìn lại ảnh, quyết định giữ hay xóa).
- Đo (mục tiêu): (a) ≥25% lượt quét lâu hơn 30 giây có người bấm chơi; (b) tỷ lệ thoát app trong lúc quét giảm so với 1.0.0; (c) game không làm quét chậm quá 5%; (d) 0 ảnh bị xóa mà người dùng chưa xác nhận.

## 2. Người dùng và các bên
Người dùng cuối đang chờ quét lần đầu hoặc quét lại; chủ app (VHS) hưởng giữ chân. Không có bên thứ ba.

## 3. Quy trình
1. Quét bắt đầu, màn tiến độ hiện nút "Chơi trong lúc chờ" (không tự mở).
2. Bấm nút: app chọn ngẫu nhiên Ghép cặp ảnh hoặc Giữ hay xóa; không lặp một game quá 2 lần liên tiếp.
3. Ghép cặp ảnh: lưới 3x4 thẻ lật, mỗi cặp là 1 ảnh trong thư viện của người dùng (ảnh nhỏ lấy cục bộ), đếm bước và giây.
4. Giữ hay xóa: thẻ ảnh vuốt phải = giữ, trái = đánh dấu xóa, 30 giây, tính điểm và chuỗi ngày; ảnh đánh dấu xóa chỉ vào danh sách chờ, đi qua màn Xem trước xóa quen thuộc, không xóa ngay.
5. Quét xong: hiện banner "Quét xong" trên game, bấm để xem kết quả; ván đang chơi được lưu.

## 4. Phạm vi
- Trong: 2 game trên, nút vào ở màn tiến độ quét, điểm cao và chuỗi ngày lưu trên máy, chữ en+vi.
- Ngoài: bảng xếp hạng, game center, quảng cáo, mua trong game, game thứ ba, chơi ngoài lúc quét.

## 5. Ràng buộc
- Ảnh xử lý trên máy, không gửi ra ngoài. Không lưu ảnh ngoài bộ nhớ đệm tạm.
- Miễn phí ở bản đầu (theo quyết định bản free 27/12/2026); có thể gắn Premium sau.
- Không build được trên Windows: kiểm trên Mac/CI.
- Hợp App Review: không cờ bạc, không hứa thưởng thật.

## 6. Phi chức năng (mục tiêu)
- Game mở dưới 1 giây; 60 fps trên iPhone từ XS; tăng RAM thêm dưới 50 MB; không làm nóng máy rõ rệt khi quét song song (đo trên máy thật).
- Truy cập: cỡ chạm ≥44 pt, VoiceOver đọc được thẻ, có tùy chọn giảm chuyển động.

## 7. Rủi ro và giả định
- Quét và game cùng chạy có thể làm quét chậm: giả định giới hạn game ở mức ưu tiên thấp; cần đo.
- Ảnh nhạy cảm của người dùng hiện trên màn hình ở chỗ công cộng: giả định chấp nhận được vì là ảnh của chính họ; có thể thêm tùy chọn làm mờ ảnh.
- Vuốt nhầm trong Giữ hay xóa: đã chặn bằng danh sách chờ, không xóa ngay.
- Quét chỉ vài giây thì nút chơi không có ý nghĩa: ẩn nút nếu quét ước tính dưới 20 giây.

## 8. Câu hỏi cần chốt (gợi ý chọn sẵn)
1. Vào bản nào: gợi ý đưa vào 1.1 cùng Premium, để 1.0 nộp duyệt sớm.
2. Có làm mờ ảnh trong game mặc định không: gợi ý không, có công tắc trong Cài đặt.
3. Điểm và chuỗi ngày: gợi ý chỉ lưu trên máy.

## 9. Ước lượng
Khoảng 6 lượt viết mã, 3–5 USD, 1,5–2 giờ máy chạy (xem docs/ke_hoach/KH-Game-cho-quet.md; ước lượng, chưa cam kết).
