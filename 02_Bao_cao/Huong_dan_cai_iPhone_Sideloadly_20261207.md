# Cài bản thử ECleanup AI lên iPhone bằng Sideloadly và đo feature print

Trạng thái: dự thảo, dùng khi chủ máy chọn cách A ở dòng "Cài app lên iPhone thật để test" trong [[TASKS]]. Chưa thử trên iPhone thật: các bước Sideloadly lấy theo cách dùng phổ biến của công cụ, cần kiểm lại khi cài lần đầu.

## Cách A không tốn tiền, đổi lại phải cài lại sau 7 ngày

- Đầu vào: IPA chưa ký bản DEBUG do CI build (job `ipa` trong `.github/workflows/ios.yml`, chạy bằng tay). Bản tải về để ở `output/2026-12/ipa_<số run>/PhotoCleaner_debug_unsigned.ipa`, không đưa vào git.
- Sideloadly (Windows) ký lại IPA bằng Apple ID miễn phí của người cài. App hết hạn sau 7 ngày, Apple ID miễn phí cài tối đa 3 app cùng lúc [suy luận, theo giới hạn Personal Team của Apple].
- App không dùng entitlement đặc biệt (không App Group, không iCloud), nên Personal Team ký được [đã kiểm: 03_iOS/project.yml không khai báo entitlements]. Mua trong app (StoreKit) không chạy thật ở bản này; bỏ qua màn trả phí.

## Các bước cài (khoảng 15 phút lần đầu)

1. Lấy IPA mới: GitHub repo hatvott/ios-photo-cleaner → Actions → ios → Run workflow, chọn nhánh `ci/macos`, tick "ipa" → chờ khoảng 4 phút → tải artifact `PhotoCleaner_debug_unsigned_ipa`. Hoặc nhắn Telegram "tạo IPA mới", agent chạy và tải về giúp.
2. Cài iTunes bản tải từ apple.com (không dùng bản Microsoft Store) để Windows nhận iPhone, rồi cài Sideloadly từ sideloadly.io.
3. Cắm iPhone bằng cáp, mở khóa, chọn "Tin cậy máy tính này".
4. Mở Sideloadly: kéo file IPA vào, nhập Apple ID, bấm Start. Apple ID nên là tài khoản phụ hoặc tài khoản đã bật xác thực 2 lớp; Sideloadly hỏi mã xác thực thì nhập.
5. Trên iPhone: Cài đặt → Cài đặt chung → Quản lý VPN & thiết bị → chọn Apple ID vừa dùng → Tin cậy. iOS 16 trở lên còn phải bật Cài đặt → Quyền riêng tư & Bảo mật → Chế độ nhà phát triển, rồi khởi động lại máy.
6. Mở app ECleanup AI, cấp quyền truy cập toàn bộ ảnh, để app quét hết lần đầu. Ghi lại số ảnh app đếm được và số ảnh trong app Ảnh: đây là tiêu chí M0 "đếm đúng số PHAsset".

## Đo feature print trên iPhone (để chốt ngưỡng trùng 0,4 và giống 0,8)

Mục tiêu: biết Revision2 trên iPhone thật có phân biệt được ảnh không (trên Simulator thì không), và khoảng cách thực tế giữa ảnh trùng, giống, khác.

1. Trong app: Cài đặt → mục "Đo đạc (bản thử)". Dòng "Phân biệt ảnh" phải là "Dùng được". Nếu là "Không dùng được" thì chụp màn hình gửi lại, chưa cần làm tiếp.
2. Tạo bộ ảnh tổng hợp có nhãn trên Windows (chạy trong thư mục project):
   `python -I 04_Do_luong/tao_bo_tong_hop.py --ra D:/tam/bo_anh` rồi `python -I ci/gan_ngay_exif.py D:/tam/bo_anh`. Bộ khoảng 855 ảnh, kèm `manifest.csv`.
3. Chép bộ ảnh vào iPhone sao cho giữ tên file gốc. Cách gợi ý: tải lên icloud.com/photos bằng trình duyệt. Chưa kiểm được tên file có giữ nguyên qua iCloud không [cần kiểm lần đầu]: nếu tệp đo ra toàn tên IMG_xxxx thì báo lại để đổi cách chép.
4. Trong mục "Đo đạc": bật "Ghi khoảng cách mọi cặp ảnh" → Cài đặt → Xóa chỉ mục → quét lại. Thư viện trên 3.000 ảnh thì app không ghi cặp (n² dòng quá lớn): nên dùng iPhone có ít ảnh, hoặc tạm dùng tài khoản/máy thử.
5. Quét xong, quay lại mục "Đo đạc" → "Chia sẻ tệp đo" → gửi `smoke_pairs.csv` và `smoke_groups.txt` về máy tính (AirDrop không có trên Windows: gửi qua Telegram cho chính mình hoặc lưu vào iCloud Drive). Tệp chỉ chứa tên file và khoảng cách, không chứa ảnh.
6. Chấm trên Windows: `python -I 04_Do_luong/cham_cap_featureprint.py smoke_pairs.csv D:/tam/bo_anh/manifest.csv --chi-manifest --nguon "iPhone <đời máy>, iOS <phiên bản>" --ra 04_Do_luong/ket_qua/ket_qua_featureprint_iphone_<ngày>.md`. Lựa chọn `--chi-manifest` bỏ các cặp có ảnh riêng sẵn trong máy, để ảnh riêng không bị tính là cặp âm.
7. Gửi file kết quả cho agent: agent đề xuất ngưỡng mới theo precision mục tiêu, sửa `thresholds.json`, chạy lại CI.

## Rủi ro và cách xử lý

- Apple ID miễn phí hết hạn chứng chỉ sau 7 ngày: app không mở được, cài lại bằng Sideloadly (dữ liệu app giữ nguyên nếu không gỡ app) [suy luận].
- Bản DEBUG chạy chậm hơn bản phát hành: không dùng số thời gian quét ở bản này để kết luận hiệu năng M2.
- Khi cần TestFlight hoặc lên App Store thì chuyển sang cách B (Apple Developer Program, khoảng 99 USD/năm).
