#if DEBUG
import SwiftUI

/// Chỉ bản DEBUG: đo feature print trên iPhone cài bằng IPA chưa ký (Sideloadly), nơi không truyền được
/// cờ `-smokeAutoScan`. Bật ghi cặp, quét lại bộ ảnh tổng hợp, rồi chia sẻ smoke_pairs.csv ra máy tính để chấm
/// bằng 04_Do_luong/cham_cap_featureprint.py. Chuỗi đã đưa vào Localizable (en, vi) để đi theo ngôn ngữ máy.
struct DebugMeasureSection: View {
    @AppStorage(SmokePairDump.defaultsKey) private var recordPairs = false
    @State private var files: [URL] = []
    @State private var metrics = ScanMetrics.shared.values

    var body: some View {
        Section {
            Text(String(
                format: String(localized: "Speed: %.1f photos/s · iCloud: %d · Timeouts: %d"),
                metrics.photosPerSecond, metrics.inCloud, metrics.timeouts
            ))
            Text(String(
                format: String(localized: "Scanned %d photos in %.0f s · Grouping: %.0f s (feature print: %.0f s, quality: %.0f s)"),
                metrics.photos, metrics.seconds, metrics.groupingSeconds, metrics.featurePrintSeconds, metrics.qualitySeconds
            ))
            Text(String(
                format: String(localized: "Per photo: waiting for image %.0f ms, computing %.1f ms · parallel: %d · new feature prints: %d"),
                metrics.waitMsPerPhoto, metrics.computeMsPerPhoto, metrics.concurrency, metrics.featurePrintComputed
            ))
            Text(String(
                format: String(localized: "Video size: %d videos in %.1f s"),
                metrics.videoCount, metrics.videoSeconds
            ))
            LabeledContent {
                Text(verbatim: "\(FeaturePrintService.revision)")
            } label: {
                Text("Feature print revision")
            }
            LabeledContent {
                Text(FeaturePrintService.isUsable ? String(localized: "Usable") : String(localized: "Not usable (pHash only)"))
            } label: {
                Text("Photo comparison")
            }
            Toggle(isOn: $recordPairs) {
                Text("Record distance of every photo pair")
            }
            if files.isEmpty {
                Text("No measurement files yet. Turn the switch on, clear the index, then scan again.")
                    .foregroundStyle(.secondary)
            } else {
                ShareLink(items: files) {
                    Text(String(format: String(localized: "Share measurement files (%@)"), files.map(\.lastPathComponent).joined(separator: ", ")))
                }
            }
        } header: {
            Text("Measurement (test build)")
        } footer: {
            Text(String(format: String(localized: "DEBUG build only. Libraries over %lld photos do not record pairs. Files stay on the device until you share them."), SmokePairDump.maxImages))
        }
        .onAppear {
            files = SmokePairDump.existingFiles
            metrics = ScanMetrics.shared.values
        }
    }
}
#endif
