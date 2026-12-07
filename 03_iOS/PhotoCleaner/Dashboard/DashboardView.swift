import SwiftUI

/// Các màn đẩy vào NavigationStack từ Dashboard.
enum AppRoute: Hashable {
    case category(CleanupKind)
    case preview
    case settings
}

/// Màn chính: dung lượng có thể giải phóng, trạng thái quét/độ phủ, thẻ từng loại, nút xem trước khi xóa.
struct DashboardView: View {
    @EnvironmentObject private var model: AppViewModel
    @EnvironmentObject private var quota: DeletionQuota
    @State private var path: [AppRoute] = []
    @State private var showPaywall = false

    private static let appName = "ECleanup AI"

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if model.isLimited {
                    Section { LimitedAccessCard() }
                }
                Section {
                    ReclaimableHeader()
                    ScanControls()
                }
                if model.coverage.totalImages > 0 {
                    CoverageSection()
                }
                if model.result != nil {
                    categoriesSection
                }
                if !quota.isUnlocked {
                    quotaSection
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle(Self.appName)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    NavigationLink(value: AppRoute.settings) {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel(Text("Settings"))
                }
            }
            .safeAreaInset(edge: .bottom) { reviewBar }
            .navigationDestination(for: AppRoute.self) { route in
                switch route {
                case .category(let kind): CategoryView(kind: kind)
                case .preview: DeletePreviewView()
                case .settings: SettingsView()
                }
            }
        }
        .sheet(isPresented: $showPaywall) { PaywallView() }
        .task {
            // Mở app khi đã có lần quét trước: quét tăng dần và dựng kết quả (scenePhase .active cũng gọi; startScan tự chặn gọi đôi).
            var autoScan = model.lastFullScanDate != nil
            #if DEBUG
            // Chạy thử tự động trên Simulator (CI, ci/smoke_sim.sh): quét luôn lần đầu, không cần bấm nút.
            if ProcessInfo.processInfo.arguments.contains("-smokeAutoScan") { autoScan = true }
            #endif
            if model.hasAccess, model.result == nil, !model.isScanning, autoScan {
                model.startScan(retryUnavailable: false)
            }
        }
    }

    // MARK: - Các loại

    private var categoriesSection: some View {
        Section {
            ForEach(CleanupKind.allCases, id: \.self) { kind in
                let summary = model.summary(for: kind)
                if summary.itemCount > 0 {
                    NavigationLink(value: AppRoute.category(kind)) {
                        CategoryRow(kind: kind, summary: summary)
                    }
                } else {
                    CategoryRow(kind: kind, summary: summary)
                }
            }
        } header: {
            Text("What you can clean")
        } footer: {
            Text("Photos in the gray zone, favorites and cropped or rotated copies are never selected for you.")
        }
    }

    // MARK: - Hạn mức miễn phí

    private var quotaSection: some View {
        Section {
            if let remaining = quota.remainingToday {
                Text("Free plan: \(remaining) of \(quota.dailyLimit) left to delete today")
            }
            Button {
                showPaywall = true
            } label: {
                Label {
                    Text("Unlock unlimited cleanup")
                } icon: {
                    Image(systemName: "lock.open")
                }
            }
        } footer: {
            Text("The daily limit counts photos deleted with this app.")
        }
    }

    // MARK: - Thanh xem trước khi xóa

    @ViewBuilder
    private var reviewBar: some View {
        let selection = model.selection
        if selection.count > 0 {
            Button {
                // Chạm đúp nhanh không được đẩy 2 màn xem trước chồng nhau.
                if path.last != .preview { path.append(.preview) }
            } label: {
                VStack(spacing: 2) {
                    Text("Review and delete \(selection.count) items")
                        .font(.headline)
                    Text("Frees \(Fmt.size(selection.bytes, estimated: selection.isEstimated))")
                        .font(.footnote)
                }
                .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .padding(.horizontal)
            .padding(.vertical, 8)
            .background(.bar)
        }
    }
}

// MARK: - Tổng dung lượng

private struct ReclaimableHeader: View {
    @EnvironmentObject private var model: AppViewModel

    var body: some View {
        if model.result != nil {
            let total = model.totalReclaimable
            VStack(alignment: .leading, spacing: 4) {
                Text("You can free up")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(Fmt.size(total.bytes, estimated: total.isEstimated))
                    .font(.largeTitle.bold())
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                if total.isEstimated {
                    Text("Some sizes are estimates until the files are measured.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
        } else if model.coverage.scannedImages == 0 {
            Text("Scan your library to find duplicates, blurry photos, screenshots and large videos. Everything stays on your device.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Nút và trạng thái quét

private struct ScanControls: View {
    @EnvironmentObject private var model: AppViewModel

    var body: some View {
        if model.isScanning {
            VStack(alignment: .leading, spacing: 8) {
                ProgressView(value: model.coverage.processedFraction)
                    .accessibilityLabel(Text("Scan progress"))
                phaseText
                    .font(.subheadline)
                Text("Photos scanned: \(model.coverage.scannedImages) of \(model.coverage.totalImages)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Button(role: .cancel) {
                model.cancelScan()
            } label: {
                Text("Stop scan")
            }
        } else if model.isDetecting {
            HStack(spacing: 12) {
                ProgressView()
                Text("Grouping results…")
            }
        } else {
            if let status = statusText {
                Text(status)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Button {
                model.startScan()
            } label: {
                Label {
                    Text(buttonTitle)
                } icon: {
                    Image(systemName: "magnifyingglass")
                }
            }
            .disabled(!model.hasAccess)
        }
    }

    private var phaseText: Text {
        switch model.progress.phase {
        case .preparing: return Text("Preparing…")
        case .sizingVideos: return Text("Measuring video sizes…")
        default: return Text("Scanning photos…")
        }
    }

    private var buttonTitle: LocalizedStringKey {
        switch model.progress.phase {
        case .pausedThermal, .pausedBackground, .cancelled:
            return "Resume scan"
        default:
            if model.canResumeScan { return "Resume scan" }
            return model.lastFullScanDate == nil ? "Start scan" : "Scan again"
        }
    }

    private var statusText: String? {
        switch model.progress.phase {
        case .pausedThermal:
            return String(localized: "The device is warm, so scanning paused. Progress is saved.")
        case .pausedBackground:
            return String(localized: "Scanning paused while the app was in the background. Progress is saved.")
        case .cancelled:
            return String(localized: "Scan stopped. Progress is saved.")
        case .failed:
            return model.progress.message ?? String(localized: "The scan could not finish.")
        case .skipped:
            return nil
        default:
            if let date = model.lastFullScanDate {
                return String(localized: "Last full scan: \(Fmt.dateTime(date))")
            }
            return String(localized: "The first scan can take a while on a large library. Keep the app open and the device charging.")
        }
    }
}

// MARK: - Độ phủ

private struct CoverageSection: View {
    @EnvironmentObject private var model: AppViewModel

    var body: some View {
        let c = model.coverage
        Section {
            LabeledContent {
                Text("\(c.scannedImages) / \(c.totalImages)")
            } label: {
                Text("Photos scanned")
            }
            if c.inCloudOnly > 0 {
                LabeledContent {
                    Text("\(c.inCloudOnly)")
                } label: {
                    Text("Only in iCloud, not scanned")
                }
            }
            if c.unreadable > 0 {
                LabeledContent {
                    Text("\(c.unreadable)")
                } label: {
                    Text("Could not be read")
                }
            }
            if let granted = c.limitedGrantedCount {
                LabeledContent {
                    Text("\(granted)")
                } label: {
                    Text("Allowed by you")
                }
            }
        } header: {
            Text("Coverage")
        } footer: {
            if c.inCloudOnly > 0 {
                Text("Photos stored only in iCloud are skipped because the app never uses the network for your photos. Download the originals in the Photos app to include them.")
            }
        }
    }
}

// MARK: - Thẻ loại

private struct CategoryRow: View {
    let kind: CleanupKind
    let summary: SectionSummary

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: kind.symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(summary.itemCount > 0 ? kind.tint : Color.gray, in: RoundedRectangle(cornerRadius: 7))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(kind.title)
                Text(countText)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if summary.itemCount > 0 {
                Text(Fmt.size(summary.reclaimableBytes, estimated: summary.reclaimableIsEstimated))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var countText: String {
        if summary.itemCount == 0 { return String(localized: "None found") }
        switch kind {
        case .duplicate, .similar: return String(localized: "\(summary.groupCount) groups")
        case .largeVideo: return String(localized: "\(summary.itemCount) videos")
        default: return String(localized: "\(summary.itemCount) photos")
        }
    }
}
