import SwiftUI
import PhotoCleanerCore

/// Các màn đẩy vào NavigationStack từ Dashboard.
enum AppRoute: Hashable {
    case category(CleanupKind)
    case swipe(CleanupKind)
    case preview
    case history
    case settings
    case compress
    case documents
}

/// Màn chính (đồng bộ bản Android): thẻ gradient có linh vật, vòng dung lượng và nút quét; nút xem trước khi xóa;
/// thẻ từng loại có ảnh nhỏ; độ phủ và hạn mức.
struct DashboardView: View {
    @EnvironmentObject private var model: AppViewModel
    @EnvironmentObject private var quota: DeletionQuota
    @State private var path: [AppRoute] = []
    @State private var showPaywall = false
    @State private var showSupport = false
    @AppStorage(GuideView.seenKey) private var guideSeen = false
    @State private var showGuide = false

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 10) {
                    HeroCard()
                    privacyLine
                    if model.isLimited {
                        LimitedAccessCard().dashboardCard()
                    }
                    reviewButton
                    if model.recentlyDeleted.pendingBytes > 0 {
                        RecentlyDeletedCard().dashboardCard()
                    }
                    if model.result != nil {
                        categories
                    }
                    if model.coverage.totalImages > 0 {
                        CoverageCard()
                    }
                    if quota.enforcesLimit && !quota.isUnlocked {
                        quotaCard
                    }
                    if StoreConfig.paymentsEnabled { supportRow }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
            .background(Theme.background.ignoresSafeArea())
            // Ẩn thanh điều hướng nên phải tự phủ nền vùng thanh trạng thái, nếu không nội dung cuộn đè lên giờ, pin.
            // (background với ShapeStyle tự lan ra ngoài vùng an toàn.)
            .safeAreaInset(edge: .top, spacing: 0) {
                Color.clear.frame(height: 0).background(Theme.background)
            }
            // Tiêu đề vẫn đặt để nút quay lại ở màn con có chữ.
            .navigationTitle("Picgon")
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: AppRoute.self) { route in
                switch route {
                case .category(let kind): CategoryView(kind: kind)
                case .swipe(let kind): PremiumGate { SwipeReviewView(kind: kind) }
                case .preview: DeletePreviewView(onContinue: { path = [.category($0)] })
                case .history: PremiumGate { HistoryView() }
                case .settings: SettingsView()
                case .compress: CompressionView()
                case .documents: DocumentGroupsView()
                }
            }
        }
        .fullScreenCover(isPresented: $model.isGamePresented) { GameHostView().environmentObject(model) }
        .sheet(isPresented: $showPaywall) { PaywallView() }
        .sheet(isPresented: $showSupport) { SupportView() }
        .sheet(isPresented: $showGuide) { GuideView() }
        .task {
            model.refreshRecentlyDeleted()
            // Đánh dấu ngay khi hiện: vuốt đóng hay tắt app giữa chừng cũng không hiện lại.
            if !guideSeen {
                guideSeen = true
                showGuide = true
            }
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

    private var privacyLine: some View {
        Label {
            Text("Analyzed on your device. Photos never leave your iPhone.")
        } icon: {
            Image(systemName: "checkmark.shield.fill").foregroundStyle(Theme.success)
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
        .padding(.vertical, 2)
    }

    // MARK: - Nút xem trước khi xóa

    @ViewBuilder
    private var reviewButton: some View {
        let selection = model.selection
        if selection.count > 0 {
            Button {
                // Chạm đúp nhanh không được đẩy 2 màn xem trước chồng nhau.
                if path.last != .preview { path.append(.preview) }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "sparkles")
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Review and delete \(selection.count) items")
                            .font(.subheadline.bold())
                        Text("Frees \(Fmt.size(selection.bytes, estimated: selection.isEstimated))")
                            .font(.footnote)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right").font(.footnote.bold())
                }
                .foregroundStyle(Theme.successText)
                .multilineTextAlignment(.leading)
                .padding(14)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Theme.success.opacity(0.13), in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.success.opacity(0.35)))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("dash.review")
        }
    }

    // MARK: - Các loại

    private var categories: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("What you can clean")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
                .padding(.top, 4)
                .accessibilityAddTraits(.isHeader)
            ForEach(CleanupKind.allCases, id: \.self) { kind in
                let summary = model.summary(for: kind)
                if model.resultIsPartial && summary.itemCount == 0 {
                    // Quét chưa xong: nhóm trống chưa có nghĩa là không có gì.
                    EmptyView()
                } else if summary.itemCount > 0 {
                    NavigationLink(value: AppRoute.category(kind)) {
                        CategoryCard(kind: kind, summary: summary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("dash.category")
                } else {
                    CategoryCard(kind: kind, summary: summary)
                }
            }
            if model.resultIsPartial {
                Text("More groups appear when the scan finishes.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            NavigationLink(value: AppRoute.compress) {
                ToolRow(title: "Compress large videos", symbol: "arrow.down.right.and.arrow.up.left", tint: .pink)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("dash.compress")
            NavigationLink(value: AppRoute.documents) {
                ToolRow(title: "Documents & chat photos", symbol: "doc.text.image", tint: .blue)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("dash.documents")
            Text("Photos in the gray zone, favorites and cropped or rotated copies are never selected for you.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Ủng hộ tác giả

    private var supportRow: some View {
        Button {
            showSupport = true
        } label: {
            Label {
                Text("Support the developer", comment: "Mục cuối trang chủ: mở màn ủng hộ")
            } icon: {
                Image(systemName: "heart.fill").foregroundStyle(.pink)
            }
            .font(.subheadline)
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("dash.support")
    }

    // MARK: - Hạn mức miễn phí

    private var quotaCard: some View {
        VStack(alignment: .leading, spacing: 10) {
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
            Text("The daily limit counts photos deleted with this app.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .dashboardCard()
    }
}

private extension View {
    func dashboardCard() -> some View {
        padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.line))
    }
}

// MARK: - Thẻ đầu trang

private struct HeroCard: View {
    @EnvironmentObject private var model: AppViewModel
    @State private var storage = DeviceStorage.current()

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                Mascot(size: 40)
                Text(verbatim: "Picgon").font(.headline)
                Spacer()
                NavigationLink(value: AppRoute.history) {
                    Image(systemName: "clock.arrow.circlepath")
                        .frame(width: 44, height: 44)
                        .background(.white.opacity(0.15), in: Circle())
                }
                .accessibilityLabel(Text("Cleanup history"))
                .accessibilityIdentifier("dash.history")
                NavigationLink(value: AppRoute.settings) {
                    Image(systemName: "gearshape.fill")
                        .frame(width: 44, height: 44)
                        .background(.white.opacity(0.15), in: Circle())
                }
                .accessibilityLabel(Text("Settings"))
                .accessibilityIdentifier("dash.settings")
            }
            if let storage {
                StorageRing(storage: storage)
            }
            if model.result != nil {
                reclaimable
            } else if model.coverage.scannedImages == 0 {
                Text("Scan your library to find duplicates, blurry photos, screenshots and large videos. Everything stays on your device.")
                    .font(.footnote)
                    .multilineTextAlignment(.center)
            }
            ScanControls()
        }
        .foregroundStyle(.white)
        .tint(.white)
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(Theme.heroGradient, in: RoundedRectangle(cornerRadius: 26))
        // Đọc lại dung lượng trống sau mỗi lần quét hoặc xóa.
        .onAppear { storage = DeviceStorage.current() }
        .onChange(of: model.isScanning) { _ in storage = DeviceStorage.current() }
        .onChange(of: model.lastDeletion) { _ in storage = DeviceStorage.current() }
    }

    private var reclaimable: some View {
        let total = model.totalReclaimable
        return VStack(spacing: 2) {
            Text(model.resultIsPartial ? "You can free up so far" : "You can free up")
                .font(.footnote)
                .opacity(0.85)
            Text(Fmt.size(total.bytes, estimated: total.isEstimated))
                .font(.title.bold())
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            if total.isEstimated {
                Text("Some sizes are estimates until the files are measured.")
                    .font(.caption)
                    .multilineTextAlignment(.center)
                    .opacity(0.85)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct StorageRing: View {
    let storage: DeviceStorage

    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.2), lineWidth: 12)
            Circle()
                .trim(from: 0, to: storage.usedFraction)
                .stroke(.white, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 2) {
                Text(Fmt.bytes(storage.free))
                    .font(.system(size: 32, weight: .heavy))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                Text("Free space")
                    .font(.subheadline.bold())
                Text("\(Fmt.bytes(storage.used)) of \(Fmt.bytes(storage.total)) used")
                    .font(.caption2)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .opacity(0.85)
            }
            .padding(.horizontal, 20)
        }
        .frame(width: 164, height: 164)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Nút và trạng thái quét

private struct ScanControls: View {
    @EnvironmentObject private var model: AppViewModel

    /// Quét lại khi chỉ mục đã đủ xong trong ~1 giây: chưa vội thay cả khối nút bằng khối tiến độ (tránh nháy).
    @State private var showProgress = false

    var body: some View {
        content
            .task(id: model.isScanning) {
                if model.isScanning {
                    try? await Task.sleep(nanoseconds: 600_000_000)
                    if !Task.isCancelled { showProgress = true }
                } else {
                    showProgress = false
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        if model.isScanning && showProgress {
            VStack(spacing: 8) {
                ProgressView(value: model.coverage.processedFraction)
                    .accessibilityLabel(Text("Scan progress"))
                phaseText
                    .font(.subheadline.weight(.semibold))
                Text("Photos scanned: \(model.coverage.scannedImages) of \(model.coverage.totalImages)")
                    .font(.footnote)
                    .opacity(0.85)
                if model.progress.videos > 0 {
                    Text("Videos found: \(model.progress.videos)")
                        .font(.footnote)
                        .opacity(0.85)
                }
                ScanTip()
                GameOfferButton()
                Button(role: .cancel) {
                    model.cancelScan()
                } label: {
                    Text("Stop scan")
                        .font(.subheadline.bold())
                        .padding(.horizontal, 20)
                        .frame(minHeight: 44)
                        .background(.white.opacity(0.18), in: Capsule())
                }
            }
        } else if model.isDetecting {
            HStack(spacing: 12) {
                ProgressView()
                Text("Grouping results…")
            }
            .frame(minHeight: 44)
        } else {
            VStack(spacing: 8) {
                Button {
                    Task { await model.scanRequestingAccess() }
                } label: {
                    Label {
                        Text(buttonTitle)
                    } icon: {
                        Image(systemName: "sparkles")
                    }
                    .font(.headline)
                    .foregroundStyle(Theme.primary)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(.white, in: Capsule())
                }
                .padding(.horizontal, 20)
                .disabled(model.isScanning)
                .accessibilityIdentifier("dash.scan")
                if let status = statusText {
                    Text(status)
                        .font(.caption)
                        .multilineTextAlignment(.center)
                        .opacity(0.85)
                }
            }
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
            return model.lastFullScanDate == nil ? "Smart scan" : "Scan again"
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
        case .finished where !model.progress.indexChanged && model.lastFullScanDate != nil:
            return String(localized: "Already up to date: no new or changed photos since the last scan.")
        default:
            if let date = model.lastFullScanDate {
                return String(localized: "Last full scan: \(Fmt.dateTime(date))")
            }
            return String(localized: "The first scan can take a while on a large library. Keep the app open and the device charging.")
        }
    }
}

/// Mẹo xoay vòng trong lúc quét, đổi mỗi 6 giây.
private struct ScanTip: View {
    private static let tips: [LocalizedStringKey] = [
        "Tip: nothing is deleted until you confirm.",
        "Tip: favorite photos are never selected for you.",
        "Tip: deleted items stay in Recently Deleted for 30 days.",
        "Tip: swipe mode lets you review items one at a time.",
        "Tip: your photos never leave this iPhone. Everything is analyzed on the device.",
        "Tip: old screenshots and large videos are often the quickest way to free space.",
        "Tip: when photos look alike, Keep marks the best one: sharper, higher resolution or a favorite."
    ]
    private static let interval: TimeInterval = 6

    var body: some View {
        TimelineView(.periodic(from: Date(timeIntervalSinceReferenceDate: 0), by: Self.interval)) { context in
            let step = Int(context.date.timeIntervalSinceReferenceDate / Self.interval)
            Text(Self.tips[step % Self.tips.count])
                .font(.footnote)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        }
    }
}

// MARK: - Độ phủ

private struct CoverageCard: View {
    @EnvironmentObject private var model: AppViewModel

    var body: some View {
        let c = model.coverage
        VStack(alignment: .leading, spacing: 8) {
            Text("Coverage")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
                .accessibilityAddTraits(.isHeader)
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
            if c.inCloudOnly > 0 {
                Text("Photos stored only in iCloud are skipped because the app never uses the network for your photos. Download the originals in the Photos app to include them.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .dashboardCard()
    }
}

// MARK: - Thẻ loại

/// Hàng công cụ (nén video, tài liệu): cùng kiểu thẻ với CategoryCard, không có ảnh thu nhỏ.
private struct ToolRow: View {
    let title: LocalizedStringKey
    let symbol: String
    let tint: Color

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 42, height: 42)
                .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                .accessibilityHidden(true)
            Text(title)
                .font(.subheadline.bold())
                .foregroundStyle(.primary)
            Spacer(minLength: 4)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.line))
        .contentShape(Rectangle())
    }
}

private struct CategoryCard: View {
    @EnvironmentObject private var model: AppViewModel
    let kind: CleanupKind
    let summary: SectionSummary

    var body: some View {
        let found = summary.itemCount > 0
        let color = found ? kind.tint : Color.gray
        HStack(spacing: 12) {
            Image(systemName: kind.symbol)
                .font(.title3.weight(.semibold))
                .foregroundStyle(color)
                .frame(width: 42, height: 42)
                .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(kind.title)
                    .font(.subheadline.bold())
                Text(detailText)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(found ? kind.tint : Color.secondary)
            }
            Spacer(minLength: 4)
            if found {
                thumbnails
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.line))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// Tối đa 3 ảnh đầu của loại, xếp chồng.
    private var thumbnails: some View {
        let items = (model.section(kind)?.groups ?? []).lazy.flatMap { $0.items }.prefix(3)
        let ids: [String] = items.map { $0.id }
        return HStack(spacing: -10) {
            ForEach(ids, id: \.self) { id in
                AssetThumbnailView(id: id, library: model.library, pixelSide: 120)
                    .frame(width: 36, height: 36)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.surface, lineWidth: 2))
            }
        }
    }

    private var detailText: String {
        if summary.itemCount == 0 { return String(localized: "None found") }
        let count: String
        switch kind {
        case .duplicate, .similar: count = String(localized: "\(summary.groupCount) groups")
        case .largeVideo: count = String(localized: "\(summary.itemCount) videos")
        default: count = String(localized: "\(summary.itemCount) photos")
        }
        return count + " · " + Fmt.size(summary.reclaimableBytes, estimated: summary.reclaimableIsEstimated)
    }
}


// MARK: - Nhắc dọn "Đã xóa gần đây"

private struct RecentlyDeletedCard: View {
    @EnvironmentObject private var model: AppViewModel

    var body: some View {
        let tracker = model.recentlyDeleted
        VStack(alignment: .leading, spacing: 8) {
            Label {
                Text("About \(Fmt.size(tracker.pendingBytes, estimated: true)) is still in Recently Deleted")
                    .font(.subheadline.weight(.semibold))
            } icon: {
                Image(systemName: "trash.circle.fill").foregroundStyle(.orange)
            }
            Text("Estimated from your cleanups in this app. The space is only given back after you empty that album in Photos.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            HStack {
                Button {
                    model.markRecentlyDeletedEmptied()
                } label: {
                    Text("I already emptied it").frame(minHeight: 36)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("dash.recentlyDeleted")
    }
}
