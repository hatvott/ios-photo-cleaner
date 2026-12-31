# ADR-001 Công nghệ Premium 1.1 (nén + nhóm tài liệu) — Đã duyệt 27/12/2026
Bối cảnh: app SwiftUI, xử lý trên máy, không thêm quyền, không gửi ảnh ra ngoài (BRD-1 mục 5).
Quyết định:
1. Nén video: AVAssetExportSession (preset HEVC theo mức Cân bằng ~ HEVC 1920/ bitrate giảm), chạy hủy được; ghi bản mới bằng PHAssetCreationRequest, kiểm phát được rồi mới cho xóa gốc. Phương án loại: AVAssetWriter tự cấu hình bitrate (linh hoạt hơn nhưng nhiều mã, rủi ro lỗi) — để sau nếu preset không đạt 40%.
2. Nén ảnh lớn: ImageIO (CGImageDestination, HEIC), giữ metadata EXIF/vị trí/ngày chụp.
3. Nhóm tài liệu/hóa đơn/chat: tái dùng khung Vision đã có trong 03_iOS/PhotoCleaner/Vision; dùng VNClassifyImageRequest (nhãn document/receipt/text) kết hợp VNRecognizeTextRequest đếm lượng chữ; ảnh chat: kích thước thường 1080/1170 px, thiếu EXIF máy ảnh, tên nguồn từ PHAssetResource. Chỉ gợi ý nhóm, không tự xóa.
4. Gating: StoreKit 2 hiện có, thêm cờ tính năng; không thêm sản phẩm IAP.
Hệ quả: tất cả chạy offline; số đo (tiết kiệm %, độ đúng, giây) chưa có, cần đo trên iPhone/CI; Apple SDK API cần kiểm trên Mac/CI, chưa kiểm được trên Windows.
