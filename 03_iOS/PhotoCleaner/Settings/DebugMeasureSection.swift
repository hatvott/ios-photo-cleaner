#if DEBUG
import SwiftUI

/// Chỉ bản DEBUG: đo feature print trên iPhone cài bằng IPA chưa ký (Sideloadly), nơi không truyền được
/// cờ `-smokeAutoScan`. Bật ghi cặp, quét lại bộ ảnh tổng hợp, rồi chia sẻ smoke_pairs.csv ra máy tính để chấm
/// bằng 04_Do_luong/cham_cap_featureprint.py. Chuỗi để nguyên văn (không đưa vào Localizable) vì không có trên bản phát hành.
struct DebugMeasureSection: View {
    @AppStorage(SmokePairDump.defaultsKey) private var recordPairs = false
    @State private var files: [URL] = []
    @State private var metrics = ScanMetrics.shared.values

    var body: some View {
        Section {
            Text(verbatim: String(
                format: "Tốc độ: %.1f ảnh/giây · iCloud: %d · Quá giờ: %d",
                metrics.photosPerSecond, metrics.inCloud, metrics.timeouts
            ))
            Text(verbatim: String(
                format: "Đã quét %d ảnh trong %.0f giây · Gom nhóm: %.0f giây (feature print: %.0f giây, chất lượng: %.0f giây)",
                metrics.photos, metrics.seconds, metrics.groupingSeconds, metrics.featurePrintSeconds, metrics.qualitySeconds
            ))
            Text(verbatim: String(
                format: "Dung lượng video: %d video trong %.1f giây",
                metrics.videoCount, metrics.videoSeconds
            ))
            LabeledContent {
                Text(verbatim: "\(FeaturePrintService.revision)")
            } label: {
                Text(verbatim: "Feature print revision")
            }
            LabeledContent {
                Text(verbatim: FeaturePrintService.isUsable ? "Dùng được" : "Không dùng được (chỉ pHash)")
            } label: {
                Text(verbatim: "Phân biệt ảnh")
            }
            Toggle(isOn: $recordPairs) {
                Text(verbatim: "Ghi khoảng cách mọi cặp ảnh")
            }
            if files.isEmpty {
                Text(verbatim: "Chưa có tệp đo. Bật công tắc, xóa chỉ mục rồi quét lại.")
                    .foregroundStyle(.secondary)
            } else {
                ShareLink(items: files) {
                    Text(verbatim: "Chia sẻ tệp đo (\(files.map(\.lastPathComponent).joined(separator: ", ")))")
                }
            }
        } header: {
            Text(verbatim: "Đo đạc (bản thử)")
        } footer: {
            Text(verbatim: "Chỉ có ở bản DEBUG. Thư viện trên \(SmokePairDump.maxImages) ảnh thì không ghi cặp. Tệp nằm trong máy cho tới khi bạn tự chia sẻ.")
        }
        .onAppear {
            files = SmokePairDump.existingFiles
            metrics = ScanMetrics.shared.values
        }
    }
}
#endif
