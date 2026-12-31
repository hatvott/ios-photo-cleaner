# ADR-002 Công nghệ game chờ quét — Đã duyệt 29/12/2026
Bối cảnh: BRD-2 đã duyệt 29/12/2026. App SwiftUI, xử lý trên máy, không thêm quyền, không gửi ảnh ra ngoài.
Quyết định:
1. Giao diện: SwiftUI thuần, không dùng SpriteKit. Lý do: lưới thẻ lật và thẻ vuốt đủ bằng SwiftUI (gesture, animation), ít mã, hợp phong cách app. Phương án loại: SpriteKit (thừa cho 2 game tĩnh, thêm khung mới).
2. Logic tách khỏi giao diện, đặt trong package PhotoCleanerCore để test được trên CI: MemoryGameEngine (xáo cặp, lật, so khớp, đếm bước), SwipeGameEngine (hàng đợi ảnh, điểm, hết giờ 30 giây), GamePicker (chọn ngẫu nhiên, không lặp một game quá 2 lần liên tiếp, nhận bộ sinh số giả để test).
3. Ảnh cho game: lấy thumbnail nhỏ (~200 px) bằng PHCachingImageManager, chỉ ảnh đã có trong thư viện, không bật tải iCloud (isNetworkAccessAllowed = false), ảnh iCloud chưa có trên máy bị bỏ qua. Chỉ giữ trong RAM, không ghi file.
4. Ưu tiên thấp: game chạy trên MainActor nhẹ, việc lấy ảnh ở Task priority .utility, để không làm quét chậm (BRD-2 mục 1c). Cần đo trên iPhone.
5. Ảnh Giữ hay xóa: vuốt trái chỉ thêm id vào danh sách chờ đã có sẵn của app, đi qua màn Xem trước xóa hiện tại; game không gọi PHPhotoLibrary xóa.
6. Lưu: điểm cao, chuỗi ngày, game gần nhất bằng UserDefaults (trên máy). Công tắc làm mờ ảnh trong Cài đặt, mặc định tắt.
7. Điều kiện hiện nút: tiến độ quét và tốc độ đo được cho ước tính còn trên 20 giây; ước tính lấy từ tiến độ hiện có của ScanControls (DashboardView.swift:342).
8. Truy cập: cỡ chạm ≥44 pt, nhãn VoiceOver cho thẻ, tôn trọng Reduce Motion (tắt hiệu ứng lật, dùng đổi mờ).
Hệ quả: chạy offline; mọi số hiệu năng (60 fps, RAM <50 MB, quét không chậm quá 5%) là mục tiêu, cần đo trên iPhone/CI; API Apple chưa kiểm được trên Windows.
