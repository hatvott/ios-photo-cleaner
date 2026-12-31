# Checklist đưa Picgon lên App Store (27/12/2026)

Trạng thái: đề xuất, cập nhật theo TASKS.md. T = tôi làm được; B = cần bạn (trình duyệt đã mở sẵn App Store Connect).

## Đã xong
- T: Tên Picgon, bundle com.vhs.picgon, bản 1.0.0, PrivacyInfo, fastlane + metadata en/vi.
- T: Bản build tải lên App Store Connect (run 52051804846).
- T: 6 sản phẩm IAP tạo bằng API (run 52053349241).

## Cần bạn (B), theo thứ tự
1. Business > Agreements: ký Paid Apps Agreement, điền ngân hàng, thuế (không có thì IAP không bán được).
2. Cho tôi 3 thứ: tên pháp nhân hiển thị, email hỗ trợ, nơi đăng chính sách. Gợi ý nơi đăng: tôi tạo repo công khai hatvott/picgon-site và bật GitHub Pages (cần bạn duyệt vì là tạo repo công khai), hoặc bạn đưa URL trang web sẵn có.
3. App Store Connect > Picgon > TestFlight: chọn bản build, trả lời mã hóa (không dùng mã hóa đặc biệt), thêm tester nội bộ, cài thử trên iPhone: quét, xóa, mua thử Sandbox, khôi phục mua.
4. App Privacy: khai "Data Not Collected" (app không thu dữ liệu, ảnh xử lý trên máy). API không làm được bước này.
5. App Information: danh mục (Utilities hoặc Photo & Video), xếp hạng độ tuổi, bản quyền, thông tin liên hệ review (tên, SĐT, email).
6. Pricing: app Free; các IAP kiểm giá và vùng bán.
7. Bấm "Submit for Review" (bạn bấm, tôi không nộp).

## Tôi làm (T), sau khi có mục 2
- Điền [[LIEN_HE]] trong chính sách v2, đổi tên ECleanup AI thành Picgon, đăng bản vi + en, lấy URL.
- Thay privacyPolicyURL, termsOfUseURL, supportEmail trong StoreConfig.swift (hiện example.com); CI test.
- Chụp ảnh store 6.9" (1320x2868) và 6.5" bằng job shots, ghép vào fastlane/screenshots.
- Đẩy metadata + ảnh bằng fastlane (không nộp duyệt); gắn IAP vào bản nộp, bổ sung ảnh review cho IAP.
- Build mới (số build tăng) tải TestFlight sau khi sửa URL.
- Việc phụ: thông báo nhắc sau 7 ngày (thẻ Đã xóa gần đây), SDK iOS 27 trước 04/2027.
