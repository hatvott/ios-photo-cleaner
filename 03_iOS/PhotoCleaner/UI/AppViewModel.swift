import SwiftUI
import UIKit
import Photos
import PhotosUI // presentLimitedLibraryPicker(from:completionHandler:) là extension của PHPhotoLibrary trong PhotosUI
import PhotoCleanerCore

// MARK: - Model cho UI

/// Độ phủ quét: đủ để UI hiển thị "đã quét X/Y ảnh, Z ảnh chỉ có trên iCloud, quyền Limited N ảnh".
struct ScanCoverage: Equatable, Sendable {
    var authState: LibraryAuthState = .notDetermined
    /// Số ảnh app thấy được (với quyền Limited là số ảnh được cấp quyền).
    var totalImages: Int = 0
    /// Ảnh đã có kết quả phân tích.
    var scannedImages: Int = 0
    /// Ảnh chỉ nằm trên iCloud, không có thumbnail khi tắt mạng (chưa được quét).
    var inCloudOnly: Int = 0
    /// Ảnh không đọc được vì lý do khác.
    var unreadable: Int = 0
    var videos: Int = 0
    var videosSized: Int = 0

    var isLimited: Bool { authState == .limited }
    /// Số ảnh + video người dùng đã cấp quyền (chỉ có nghĩa khi Limited).
    var limitedGrantedCount: Int? { isLimited ? totalImages + videos : nil }
    /// Ảnh đã xử lý xong (có kết quả hoặc đã biết là không đọc được), 0...1. Dùng cho thanh tiến độ.
    var processedFraction: Double {
        totalImages > 0 ? min(1, Double(scannedImages + inCloudOnly + unreadable) / Double(totalImages)) : 0
    }
    /// Ảnh đã thật sự được quét, 0...1. Dùng cho dòng "độ phủ".
    var scannedFraction: Double {
        totalImages > 0 ? min(1, Double(scannedImages) / Double(totalImages)) : 0
    }
    /// Số ảnh chưa được xử lý (còn phải quét).
    var remainingImages: Int { max(0, totalImages - scannedImages - inCloudOnly - unreadable) }
    var isComplete: Bool { totalImages > 0 && remainingImages == 0 }
    /// Số ảnh KHÔNG được quét dù quét xong (iCloud + lỗi): kết quả thiếu những ảnh này.
    var notScannable: Int { inCloudOnly + unreadable }

    init() {}

    init(counts: IndexCounts, authState: LibraryAuthState) {
        self.authState = authState
        totalImages = counts.images
        scannedImages = counts.analyzed
        inCloudOnly = counts.inCloud
        unreadable = counts.unreadable
        videos = counts.videos
        videosSized = counts.videosSized
    }
}

/// Dung lượng một mục. `isExact` false nghĩa là ước tính (theo pixel/thời lượng).
struct SizeInfo: Equatable, Sendable {
    var bytes: Int64
    var isExact: Bool
}

struct SectionSummary: Equatable, Sendable {
    let kind: CleanupKind
    let groupCount: Int
    let itemCount: Int
    /// Dung lượng có thể giải phóng nếu xóa mọi mục trừ ảnh giữ.
    let reclaimableBytes: Int64
    let reclaimableIsEstimated: Bool
    let selectedCount: Int
    let selectedBytes: Int64
    let selectedIsEstimated: Bool
}

struct SelectionSummary: Equatable, Sendable {
    var count: Int
    var bytes: Int64
    /// True nếu ít nhất một mục chưa biết dung lượng đúng.
    var isEstimated: Bool
}

/// Kết quả một lần xóa.
struct DeletionOutcome: Equatable, Sendable {
    /// Số ảnh/video đã xóa (0 nếu người dùng bấm hủy ở hộp thoại hệ thống hoặc lỗi).
    var deletedCount: Int = 0
    /// Tổng dung lượng các mục đã xóa.
    var freedBytes: Int64 = 0
    var freedBytesIsEstimated: Bool = false
    var cancelledByUser: Bool = false
    var errorMessage: String?
    /// Mục xóa nằm trong "Đã xóa gần đây" 30 ngày: dung lượng chỉ thật sự trả lại cho máy khi album đó được dọn.
    /// UI nên nói rõ điều này.
    var spaceReleasedAfterRecentlyDeletedPurged: Bool = true
}

/// Cài đặt phát hiện do người dùng chỉnh (lưu UserDefaults). Giá trị mặc định lấy từ `thresholds.json`.
/// Mọi mốc trong danh sách lựa chọn là GIẢ ĐỊNH, chưa kiểm với người dùng.
struct DetectionPreferences: Equatable, Sendable {
    var largeVideoMinMB: Int
    var oldScreenshotDays: Int

    static let largeVideoOptionsMB = [25, 50, 100, 250, 500]
    static let oldScreenshotOptionsDays = [7, 14, 30, 60, 90]

    init(largeVideoMinMB: Int, oldScreenshotDays: Int) {
        self.largeVideoMinMB = largeVideoMinMB
        self.oldScreenshotDays = oldScreenshotDays
    }

    /// Mặc định theo ngưỡng trong file cấu hình (video kẹp sàn 25 MiB).
    init(defaults t: Thresholds) {
        self.init(
            largeVideoMinMB: Int(t.effectiveLargeVideoMinBytes / 1_048_576),
            oldScreenshotDays: max(1, Int(t.oldScreenshotDays.rounded()))
        )
    }

    var overrides: DetectionOverrides {
        DetectionOverrides(
            largeVideoMinBytes: Int64(max(largeVideoMinMB, 25)) * 1_048_576,
            oldScreenshotDays: Double(max(oldScreenshotDays, 1))
        )
    }
}

enum SelectionScope {
    /// Đúng các mục được tick mặc định (đã loại vùng biên, ảnh yêu thích, ảnh giữ).
    case suggested
    /// Mọi mục trừ ảnh giữ (ở bất kỳ nhóm nào) và ảnh yêu thích; kể cả vùng biên.
    case allExceptKeepers
}

// MARK: - ViewModel

/// API duy nhất cho UI: quyền, quét, độ phủ, kết quả theo loại, chọn, xóa.
/// Mọi thuộc tính @Published chỉ đọc từ UI; đổi trạng thái qua các hàm.
@MainActor
final class AppViewModel: ObservableObject {
    // Quyền
    @Published private(set) var authState: LibraryAuthState

    // Quét
    @Published private(set) var progress = ScanProgress()
    @Published private(set) var isScanning = false
    @Published private(set) var coverage = ScanCoverage()
    /// Ngày lần quét đầy đủ gần nhất (nil nếu chưa từng).
    @Published private(set) var lastFullScanDate: Date?
    /// Đã liệt kê thư viện và còn ảnh chưa quét (quét dở, hoặc ảnh mới): nút nên là "Quét tiếp".
    @Published private(set) var canResumeScan = false

    // Kết quả
    @Published private(set) var result: DetectionResult?
    /// Kết quả tạm khi đang quét: chỉ có nhóm dựng từ metadata (chụp màn hình, video lớn); nhóm đầy đủ dựng sau khi quét xong.
    @Published private(set) var resultIsPartial = false
    /// Ước tính phần còn nằm trong "Đã xóa gần đây" (từ các lần xóa của app).
    @Published private(set) var recentlyDeleted = RecentlyDeletedTracker()
    private static let recentlyDeletedKey = "recentlyDeleted.tracker"
    private var earlyResultRequested = false
    @Published private(set) var isDetecting = false
    /// Dung lượng đã tinh chỉnh (số đúng) theo id, ghi đè lên ước tính trong CleanupItem.
    @Published private(set) var exactSizes: [String: Int64] = [:]

    // Chọn
    @Published private(set) var selected: Set<String> = []

    // Cài đặt phát hiện
    @Published private(set) var preferences: DetectionPreferences

    // Xóa và lỗi
    @Published private(set) var lastDeletion: DeletionOutcome?
    @Published var errorMessage: String?
    /// Game chờ quét đang mở (đặt ở gốc Dashboard để không bị đóng khi nút trong màn quét biến mất lúc quét xong).
    @Published var isGamePresented = false
    /// Chẩn đoán quyền ảnh: trạng thái trước/sau lần xin gần nhất (hiện ở màn xin quyền để gửi lại khi lỗi).
    @Published var authDiagnostic: String?
    /// Người dùng bỏ qua màn xin quyền: vào Trang chủ không có quyền, xin quyền khi bấm quét.
    @Published private(set) var onboardingSkipped = UserDefaults.standard.bool(forKey: "onboarding.skipped")
    func skipOnboarding() {
        onboardingSkipped = true
        UserDefaults.standard.set(true, forKey: "onboarding.skipped")
    }

    /// Bấm quét: chưa có quyền thì xin trước; vẫn không có thì báo và mở Cài đặt khi iOS không hỏi nữa.
    func scanRequestingAccess() async {
        if !hasAccess {
            let asked = await requestPermission()
            guard hasAccess else {
                errorMessage = String(localized: "Photo access is needed to scan. Turn it on in Settings, under Photos.")
                if !asked, let url = URL(string: UIApplication.openSettingsURLString) { await UIApplication.shared.open(url) }
                return
            }
        }
        startScan()
    }

    // Lịch sử dọn dẹp: tệp riêng trong Application Support (được sao lưu, không bị xóa cùng chỉ mục).
    @Published private(set) var history = CleanupHistory()
    private let historyURL = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("cleanup_history.json")

    let env: AppEnvironment
    private var scanTask: Task<Void, Never>?
    private var refineTask: Task<Void, Never>?
    private var pausedByBackground = false
    /// App đang ở foreground (scenePhase .active). Dùng để tự quét tiếp khi người dùng quay lại trước lúc lần quét bị hủy kịp dừng.
    private var sceneIsActive = true
    /// Đã thật sự vào nền (khác trạng thái inactive do thông báo, Control Center, ghi màn hình): chỉ khi đó mới quét bù lúc quay lại.
    private var wentToBackground = false
    private var lastScanEndedAt: Date?
    private var isDeleting = false
    private var backgroundGrace: UIBackgroundTaskIdentifier = .invalid
    /// Tra nhanh mục theo id (lấy từ kết quả).
    private var itemIndex: [String: CleanupItem] = [:]
    /// Số ảnh tinh chỉnh dung lượng tối đa mỗi lần dựng kết quả (đọc cả tệp nên chậm). GIẢ ĐỊNH, chưa đo.
    private let maxRefinedItems = 1500
    private let defaults: UserDefaults
    /// Có yêu cầu dựng lại kết quả đến khi đang dựng dở (đổi cài đặt liên tiếp).
    private var reloadRequested = false
    private var reloadWantsFreshSelection = false

    private enum PrefKey {
        static let largeVideoMB = "prefs.largeVideoMinMB"
        static let oldScreenshotDays = "prefs.oldScreenshotDays"
    }

    init(env: AppEnvironment, defaults: UserDefaults = .standard) {
        self.env = env
        self.defaults = defaults
        self.authState = PhotoLibraryService.currentAuthState()
        var prefs = DetectionPreferences(defaults: env.thresholds)
        if let mb = defaults.object(forKey: PrefKey.largeVideoMB) as? Int, mb >= 25 { prefs.largeVideoMinMB = mb }
        if let days = defaults.object(forKey: PrefKey.oldScreenshotDays) as? Int, days >= 1 { prefs.oldScreenshotDays = days }
        self.preferences = prefs
        history = (try? CleanupHistory.load(from: historyURL)) ?? CleanupHistory()
        reloadCoverageFromStore()
    }

    var library: PhotoLibraryService { env.library }
    var hasAccess: Bool { authState == .authorized || authState == .limited }
    var isLimited: Bool { authState == .limited }

    // MARK: - Quyền

    /// Trả true khi đã xin quyền (hoặc đã có kết quả); false khi hệ thống không hiện hộp thoại nữa
    /// (đã trả lời trước đó, hoặc iOS không hiện) và người dùng phải vào Cài đặt.
    @discardableResult
    func requestPermission() async -> Bool {
        let before = PhotoLibraryService.currentAuthState()
        authState = await PhotoLibraryService.requestAuthorization()
        coverage.authState = authState
        if authState == .notDetermined {
            // iOS không hiện hộp thoại: thử kích bằng một lệnh đọc nhẹ (cách cũ), rồi đọc lại trạng thái.
            let o = PHFetchOptions()
            o.fetchLimit = 1
            _ = PHAsset.fetchAssets(with: .image, options: o)
            try? await Task.sleep(nanoseconds: 700_000_000)
            refreshAuthState()
        }
        let hasKey = Bundle.main.object(forInfoDictionaryKey: "NSPhotoLibraryUsageDescription") != nil
        authDiagnostic = "auth: \(before) -> \(authState) | \(Bundle.main.bundleIdentifier ?? "?") | key=\(hasKey)"
        // Hệ thống không hiện hộp thoại: trạng thái vẫn chưa quyết định.
        return (before == .notDetermined && authState != .notDetermined) || hasAccess
    }

    func refreshAuthState() {
        let newState = PhotoLibraryService.currentAuthState()
        authState = newState
        coverage.authState = newState
    }

    /// Mở bộ chọn ảnh hệ thống khi quyền là .limited. Khi đóng, buộc liệt kê lại thư viện (vùng được cấp đã đổi) và quét.
    func presentLimitedPicker() {
        guard let root = Self.topViewController() else { return }
        // Chữ ký đã kiểm qua CI 07/12/2026 (cần PhotosUI). TODO(Mac): kiểm hành vi khi người dùng không đổi gì.
        PHPhotoLibrary.shared().presentLimitedLibraryPicker(from: root) { [weak self] (_: [String]) in
            Task { @MainActor in
                guard let self else { return }
                try? self.env.store.invalidateChangeToken()
                self.refreshAuthState()
                self.startScan()
            }
        }
    }

    // MARK: - Quét

    /// Quét hoặc quét tiếp (tiến độ lưu trong chỉ mục, không quét lại ảnh đã có kết quả cùng algorithmVersion).
    /// `retryUnavailable` false cho quét tự động (vào lại app): không gọi lại PhotoKit cho hàng nghìn ảnh chỉ có trên iCloud.
    func startScan(retryUnavailable: Bool = true) {
        guard !isScanning, hasAccess else { return }
        isScanning = true
        pausedByBackground = false
        errorMessage = nil
        let hadResult = result != nil && !resultIsPartial
        earlyResultRequested = false
        let scannedBefore = coverage.scannedImages
        // Giữ màn hình sáng trong lúc quét foreground.
        UIApplication.shared.isIdleTimerDisabled = true
        scanTask = Task { [weak self] in
            guard let self else { return }
            let outcome = await self.env.coordinator.run(mode: .full, retryUnavailable: retryUnavailable) { [weak self] p in
                Task { @MainActor in self?.applyProgress(p) }
            }
            await self.finishScan(outcome, hadResult: hadResult, scannedBefore: scannedBefore)
        }
    }

    /// Dừng quét. Phần đã quét được giữ, bấm `startScan` để quét tiếp.
    func cancelScan() {
        scanTask?.cancel()
    }

    /// Gọi từ RootView khi scenePhase đổi. Vào nền: tạm dừng an toàn và đặt lịch quét bù. Về lại: tự tiếp tục.
    func scenePhaseChanged(_ phase: ScenePhase) {
        switch phase {
        case .background:
            sceneIsActive = false
            wentToBackground = true
            BackgroundScan.schedule()
            refineTask?.cancel()
            if isScanning { pauseForBackground() }
        case .active:
            sceneIsActive = true
            refreshAuthState()
            defer { wentToBackground = false }
            if pausedByBackground {
                startScan(retryUnavailable: false)
            } else if hasAccess, !isScanning, lastFullScanDate != nil, wentToBackground,
                      lastScanEndedAt.map({ Date().timeIntervalSince($0) > 30 }) ?? true {
                // Quét tăng dần nhẹ để bắt ảnh mới chụp khi app đang ở nền.
                startScan(retryUnavailable: false)
            }
        default:
            break
        }
    }

    private func pauseForBackground() {
        pausedByBackground = true
        // Xin thêm ít thời gian để ghi lô đang chạy trước khi hệ thống treo app.
        // Đang giữ một phiên (nền -> trước -> nền nhanh) thì trả lại trước: ghi đè sẽ làm rò phiên cũ.
        endBackgroundGrace()
        // Hệ thống gọi handler hết hạn trên main thread và đòi endBackgroundTask ngay trong handler;
        // nhảy qua Task sẽ trả muộn, app có thể bị hệ thống buộc tắt.
        backgroundGrace = UIApplication.shared.beginBackgroundTask(withName: "scan-flush") { [weak self] in
            MainActor.assumeIsolated { self?.endBackgroundGrace() }
        }
        scanTask?.cancel()
    }

    private func endBackgroundGrace() {
        guard backgroundGrace != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundGrace)
        backgroundGrace = .invalid
    }

    private func applyProgress(_ p: ScanProgress) {
        // Bỏ qua tiến độ đến muộn sau khi lần quét đã kết thúc.
        guard isScanning else { return }
        progress = p
        // Xong bước liệt kê (bắt đầu quét ảnh): hiện sớm Chụp màn hình và Video lớn, chỉ cần metadata.
        if p.phase == .analyzing, result == nil, !earlyResultRequested {
            earlyResultRequested = true
            showEarlyResults()
        }
        coverage = ScanCoverage(
            counts: IndexCounts(
                images: p.total, analyzed: p.analyzed, inCloud: p.inCloud, unreadable: p.unreadable,
                videos: p.videos, videosSized: p.videosSized
            ),
            authState: authState
        )
    }

    private func showEarlyResults() {
        let overrides = preferences.overrides
        Task { [weak self] in
            guard let self else { return }
            let early = try? env.detection.detectMetadataOnly(overrides: overrides)
            // Quét đã xong hoặc kết quả đầy đủ đã có thì bỏ qua.
            guard let early, self.isScanning, self.result == nil else { return }
            self.apply(early, keepSelection: false)
            self.resultIsPartial = true
        }
    }

    private func finishScan(_ outcome: ScanProgress, hadResult: Bool, scannedBefore: Int) async {
        isScanning = false
        lastScanEndedAt = Date()
        UIApplication.shared.isIdleTimerDisabled = false
        var shown = outcome
        if outcome.phase == .cancelled && pausedByBackground { shown.phase = .pausedBackground }
        progress = shown
        reloadCoverageFromStore()
        endBackgroundGrace()

        // Quay lại app trước khi lần quét bị hủy (vào nền) kịp dừng: startScan lúc đó bị chặn vì isScanning, nên tự quét tiếp ở đây.
        if outcome.phase == .cancelled, pausedByBackground, sceneIsActive {
            pausedByBackground = false
            startScan(retryUnavailable: false)
            return
        }

        switch outcome.phase {
        case .finished:
            // Dựng lại kết quả khi chưa có, hoặc khi chỉ mục đổi (ảnh mới, ảnh bị xóa/sửa ngoài app, dung lượng video).
            // Kết quả cũ còn ảnh đã xóa ngoài app thì xóa tiếp sẽ tính thừa hạn mức.
            if !hadResult || resultIsPartial || outcome.indexChanged || coverage.scannedImages != scannedBefore {
                await loadResults(keepSelection: hadResult || resultIsPartial)
            }
        case .failed:
            errorMessage = outcome.message
        case .busy:
            errorMessage = outcome.message
        default:
            break
        }
    }

    private func reloadCoverageFromStore() {
        let counts = (try? env.store.counts(algoVersion: env.thresholds.algorithmVersion)) ?? IndexCounts()
        coverage = ScanCoverage(counts: counts, authState: authState)
        let state = try? env.store.scanState()
        lastFullScanDate = state?.fullListingAt
        canResumeScan = state?.fullListingAt != nil && coverage.remainingImages > 0
    }

    // MARK: - Kết quả

    var sections: [CleanupSection] { result?.sections ?? [] }

    func section(_ kind: CleanupKind) -> CleanupSection? {
        result?.sections.first { $0.kind == kind }
    }


    private var qualityTask: Task<Void, Never>?

    /// Đặt kết quả mới; giữ lựa chọn của người dùng cho ảnh đã biết nếu `keepSelection`.
    private func apply(_ detected: DetectionResult, keepSelection: Bool) {
        let previouslyKnown = Set(itemIndex.keys)
        let previousSelection = selected
        result = detected
        rebuildIndex()
        if keepSelection {
            var kept = Set<String>()
            for (id, item) in itemIndex {
                if item.isKeeper || item.reason == .keeperElsewhere || item.isFavorite { continue }
                if previouslyKnown.contains(id) {
                    if previousSelection.contains(id) { kept.insert(id) }
                } else if item.preselected {
                    kept.insert(id)
                }
            }
            selected = kept
        } else {
            selected = detected.preselectedIds
        }
    }

    /// Premium: chấm mặt/mắt ở luồng nền (có cache), xong thì đổi ảnh giữ mà không chặn người dùng.
    private func startQualityRefinement() {
        qualityTask?.cancel()
        guard env.detection.qualityEnabled else { return }
        let overrides = preferences.overrides
        qualityTask = Task { [weak self] in
            guard let self else { return }
            let start = ProcessInfo.processInfo.systemUptime
            guard let refined = try? await env.detection.detect(overrides: overrides, applyQuality: true),
                  !Task.isCancelled, !self.isDetecting else { return }
            ScanMetrics.shared.setGrouping(seconds: ProcessInfo.processInfo.systemUptime - start)
            self.apply(refined, keepSelection: true)
        }
    }

    /// Dựng nhóm từ chỉ mục (không quét lại ảnh). Gọi tự động sau khi quét xong.
    /// `keepSelection`: giữ lựa chọn của người dùng cho ảnh đã có ở kết quả cũ (không tick lại ảnh vừa bỏ chọn);
    /// chỉ ảnh mới mới theo gợi ý tự tick. Ảnh nay là ảnh giữ hoặc yêu thích thì không bao giờ còn được chọn.
    func loadResults(keepSelection: Bool = false) async {
        guard !isDetecting else {
            reloadRequested = true
            // Một yêu cầu "đặt lại lựa chọn" (đổi cài đặt) không được bị yêu cầu "giữ lựa chọn" nuốt mất.
            if !keepSelection { reloadWantsFreshSelection = true }
            return
        }
        isDetecting = true
        defer { isDetecting = false }
        do {
            let groupingStart = ProcessInfo.processInfo.systemUptime
            let detected = try await env.detection.detect(overrides: preferences.overrides, applyQuality: false)
            ScanMetrics.shared.setGrouping(seconds: ProcessInfo.processInfo.systemUptime - groupingStart)
            apply(detected, keepSelection: keepSelection && !reloadWantsFreshSelection)
            resultIsPartial = false
            exactSizes = [:]
            startRefiningSizes()
            startQualityRefinement()
        } catch is CancellationError {
            // Bị hủy khi vào nền: giữ kết quả cũ.
        } catch {
            errorMessage = error.localizedDescription
        }
        if reloadRequested {
            reloadRequested = false
            let fresh = reloadWantsFreshSelection
            reloadWantsFreshSelection = false
            isDetecting = false
            await loadResults(keepSelection: !fresh)
        }
    }

    /// Đổi ngưỡng video lớn (MB, tối thiểu 25). Dựng lại kết quả nếu đã có; lựa chọn của người dùng về mặc định gợi ý.
    func setLargeVideoMinMB(_ mb: Int) {
        let value = max(25, mb)
        guard value != preferences.largeVideoMinMB else { return }
        preferences.largeVideoMinMB = value
        defaults.set(value, forKey: PrefKey.largeVideoMB)
        reloadResultsIfPresent()
    }

    /// Đổi tuổi (ngày) để ảnh chụp màn hình vào nhóm "cũ" (tối thiểu 1).
    func setOldScreenshotDays(_ days: Int) {
        let value = max(1, days)
        guard value != preferences.oldScreenshotDays else { return }
        preferences.oldScreenshotDays = value
        defaults.set(value, forKey: PrefKey.oldScreenshotDays)
        reloadResultsIfPresent()
    }

    private func reloadResultsIfPresent() {
        guard result != nil else { return }
        // Đổi cài đặt: lựa chọn về mặc định gợi ý (ngưỡng đổi thì tập ảnh đổi).
        Task { await loadResults(keepSelection: false) }
    }

    /// Xóa chỉ mục và kết quả để quét lại từ đầu. Không đụng tới ảnh trong thư viện. Bỏ qua khi đang quét/dựng nhóm.
    func resetIndex() {
        guard !isScanning, !isDetecting else { return }
        do {
            try env.store.resetAll()
        } catch {
            errorMessage = error.localizedDescription
            return
        }
        resetResults()
    }

    /// Bỏ kết quả hiện có để quay về màn quét.
    func resetResults() {
        refineTask?.cancel()
        result = nil
        itemIndex = [:]
        selected = []
        exactSizes = [:]
        progress = ScanProgress()
        reloadCoverageFromStore()
    }

    private func rebuildIndex() {
        var index: [String: CleanupItem] = [:]
        for section in result?.sections ?? [] {
            for group in section.groups {
                for item in group.items where index[item.id] == nil { index[item.id] = item }
            }
        }
        itemIndex = index
    }

    func item(id: String) -> CleanupItem? { itemIndex[id] }

    /// Đổi ảnh giữ của một nhóm trùng/giống bằng một chạm: ảnh được chọn thành ảnh giữ (bỏ chọn xóa), ảnh giữ cũ
    /// thành ảnh thường nhưng không tự tick (người dùng tự quyết).
    func makeKeeper(_ itemId: String, inGroup groupId: String) {
        guard let current = result else { return }
        var changed = false
        let sections = current.sections.map { section -> CleanupSection in
            guard section.kind.isGrouped else { return section }
            let groups = section.groups.map { group -> CleanupGroup in
                guard group.id == groupId,
                      let new = group.items.first(where: { $0.id == itemId }), !new.isKeeper else { return group }
                changed = true
                return CleanupGroup(id: group.id, kind: group.kind, items: group.items.map {
                    $0.id == itemId ? $0.settingKeeper(true) : ($0.isKeeper ? $0.settingKeeper(false) : $0)
                })
            }
            return CleanupSection(kind: section.kind, groups: groups)
        }
        guard changed else { return }
        result = DetectionResult(sections: sections, generatedAt: current.generatedAt)
        rebuildIndex()
        selected.remove(itemId)
    }

    // MARK: - Dung lượng

    /// Dung lượng mới nhất của một mục: số đúng nếu đã tinh chỉnh, không thì ước tính.
    func sizeInfo(for id: String) -> SizeInfo {
        if let exact = exactSizes[id] { return SizeInfo(bytes: exact, isExact: true) }
        guard let item = itemIndex[id] else { return SizeInfo(bytes: 0, isExact: false) }
        return SizeInfo(bytes: item.byteSize, isExact: !item.sizeIsEstimated)
    }

    func summary(for kind: CleanupKind) -> SectionSummary {
        let section = self.section(kind)
        var reclaimable: Int64 = 0
        var reclaimableEstimated = false
        var selCount = 0
        var selBytes: Int64 = 0
        var selEstimated = false
        for group in section?.groups ?? [] {
            for item in group.items {
                let size = sizeInfo(for: item.id)
                if !item.isKeeper {
                    reclaimable += size.bytes
                    if !size.isExact { reclaimableEstimated = true }
                }
                if selected.contains(item.id) {
                    selCount += 1
                    selBytes += size.bytes
                    if !size.isExact { selEstimated = true }
                }
            }
        }
        return SectionSummary(
            kind: kind, groupCount: section?.groupCount ?? 0, itemCount: section?.itemCount ?? 0,
            reclaimableBytes: reclaimable, reclaimableIsEstimated: reclaimableEstimated,
            selectedCount: selCount, selectedBytes: selBytes, selectedIsEstimated: selEstimated
        )
    }

    /// Tổng các mục đang chọn (mỗi id tính 1 lần dù nằm ở nhiều loại).
    var selection: SelectionSummary {
        var bytes: Int64 = 0
        var estimated = false
        for id in selected {
            let size = sizeInfo(for: id)
            bytes += size.bytes
            if !size.isExact { estimated = true }
        }
        return SelectionSummary(count: selected.count, bytes: bytes, isEstimated: estimated)
    }

    /// Tinh chỉnh dung lượng ảnh (ước tính -> số đúng) trong nền: ưu tiên ảnh đang chọn, tối đa `maxRefinedItems`.
    private func startRefiningSizes() {
        refineTask?.cancel()
        let candidates = itemIndex.values
            .filter { $0.sizeIsEstimated && $0.kind != .largeVideo }
            .sorted { a, b in
                let sa = selected.contains(a.id), sb = selected.contains(b.id)
                if sa != sb { return sa }
                return a.byteSize > b.byteSize
            }
            .prefix(maxRefinedItems)
            .map { $0.id }
        guard !candidates.isEmpty else { return }
        let refiner = env.sizeRefiner
        refineTask = Task { [weak self] in
            await refiner.refine(ids: Array(candidates)) { records in
                await MainActor.run {
                    guard let self else { return }
                    for r in records { self.exactSizes[r.id] = r.bytes }
                }
            }
        }
    }

    // MARK: - Chọn

    func isSelected(_ id: String) -> Bool { selected.contains(id) }

    func setSelected(_ id: String, _ isOn: Bool) {
        if isOn { selected.insert(id) } else { selected.remove(id) }
    }

    func toggle(_ id: String) {
        setSelected(id, !selected.contains(id))
    }

    func binding(for id: String) -> Binding<Bool> {
        Binding(get: { self.selected.contains(id) }, set: { self.setSelected(id, $0) })
    }

    /// Chọn theo `scope` trong một loại (nil = mọi loại). Không bỏ chọn các mục đã chọn trước đó.
    func select(_ scope: SelectionScope, in kind: CleanupKind? = nil) {
        for section in result?.sections ?? [] where kind == nil || section.kind == kind {
            for group in section.groups {
                for item in group.items {
                    switch scope {
                    case .suggested: if item.preselected { selected.insert(item.id) }
                    case .allExceptKeepers:
                        // Không chọn ảnh giữ ở BẤT KỲ nhóm nào (ảnh mờ/chụp màn hình có thể là ảnh giữ của nhóm trùng:
                        // reason == .keeperElsewhere, isKeeper chỉ đúng trong chính nhóm) và không chọn ảnh yêu thích.
                        if !item.isKeeper, item.reason != .keeperElsewhere, !item.isFavorite { selected.insert(item.id) }
                    }
                }
            }
        }
    }

    /// Loại này có mục nào được app tự gợi ý (đủ chắc chắn) không; không có thì "Chọn gợi ý" không làm gì.
    func hasSuggestions(in kind: CleanupKind) -> Bool {
        (section(kind)?.groups ?? []).contains { $0.items.contains { $0.preselected } }
    }

    /// Id đưa vào chế độ vuốt: cùng luật với "chọn tất cả" (không ảnh giữ ở bất kỳ nhóm nào, không ảnh yêu thích).
    func swipeCandidates(for kind: CleanupKind) -> [String] {
        (section(kind)?.groups ?? []).flatMap(\.items)
            .filter { !$0.isKeeper && $0.reason != .keeperElsewhere && !$0.isFavorite }
            .map(\.id)
    }

    /// Bỏ chọn trong một loại (nil = tất cả).
    func deselectAll(in kind: CleanupKind? = nil) {
        guard let kind else { selected = []; return }
        for group in section(kind)?.groups ?? [] {
            for item in group.items { selected.remove(item.id) }
        }
    }

    /// Tổng dung lượng có thể giải phóng: mọi mục không phải ảnh giữ, mỗi id tính 1 lần, bỏ ảnh là ảnh giữ ở BẤT KỲ nhóm nào
    /// (nên có thể nhỏ hơn tổng các loại cộng lại). `count` là số mục.
    var totalReclaimable: SelectionSummary {
        var keepers = Set<String>()
        for section in result?.sections ?? [] {
            for group in section.groups { for item in group.items where item.isKeeper { keepers.insert(item.id) } }
        }
        var seen = Set<String>()
        var bytes: Int64 = 0
        var estimated = false
        for section in result?.sections ?? [] {
            for group in section.groups {
                for item in group.items where !keepers.contains(item.id) && seen.insert(item.id).inserted {
                    let size = sizeInfo(for: item.id)
                    bytes += size.bytes
                    if !size.isExact { estimated = true }
                }
            }
        }
        return SelectionSummary(count: seen.count, bytes: bytes, isEstimated: estimated)
    }

    /// Các mục đang chọn theo thứ tự trong kết quả (mỗi id một lần): dùng cho lưới xem trước khi xóa.
    var selectedItems: [CleanupItem] {
        var seen = Set<String>()
        var out: [CleanupItem] = []
        for section in result?.sections ?? [] {
            for group in section.groups {
                for item in group.items where selected.contains(item.id) && seen.insert(item.id).inserted {
                    out.append(item)
                }
            }
        }
        return out
    }

    /// Id các nhóm trùng/giống mà MỌI ảnh (kể cả ảnh giữ) đang được chọn xóa: UI nên cảnh báo trước khi xóa.
    var fullySelectedGroupIds: [String] {
        var ids: [String] = []
        for section in result?.sections ?? [] where section.kind.isGrouped {
            for group in section.groups where group.items.allSatisfy({ selected.contains($0.id) }) {
                ids.append(group.id)
            }
        }
        return ids
    }

    // MARK: - Xóa

    /// Xóa các mục đang chọn qua PHAssetChangeRequest.deleteAssets (hệ thống tự hiện hộp thoại xác nhận).
    /// Trả số mục và dung lượng đã xóa; `cancelledByUser` khi bấm hủy ở hộp thoại hệ thống.
    @discardableResult
    func deleteSelected() async -> DeletionOutcome {
        await delete(ids: Array(selected))
    }

    /// Xóa đúng các `ids` (tập con của lựa chọn, vd khi hạn mức ngày chỉ cho xóa một phần). Mục không còn trong kết quả vẫn được xóa nếu id hợp lệ.
    @discardableResult
    func delete(ids requested: [String]) async -> DeletionOutcome {
        // Đang có một lần xóa (hộp thoại hệ thống đang mở): không chạy chồng.
        guard !isDeleting else { return DeletionOutcome() }
        isDeleting = true
        defer { isDeleting = false }
        var seen = Set<String>()
        var ids = requested.filter { seen.insert($0).inserted }
        // Chống xóa nhầm (review TODO 47): ảnh được đặt yêu thích SAU lần quét vẫn có thể đang được tick từ kết quả cũ.
        // Đọc lại cờ yêu thích ngay trước khi xóa; ảnh nay là yêu thích mà kết quả quét chưa biết thì bỏ khỏi lần xóa và bỏ chọn.
        let nowFavorite = env.library.currentFavoriteIdentifiers(in: ids)
        let newlyFavorite = nowFavorite.filter { !(item(id: $0)?.isFavorite ?? false) }
        if !newlyFavorite.isEmpty {
            ids.removeAll { newlyFavorite.contains($0) }
            selected.subtract(newlyFavorite)
        }
        var outcome = DeletionOutcome()
        guard !ids.isEmpty else { return outcome }
        // Dung lượng tính trước khi đổi trạng thái; chỉ cộng các ảnh thật sự bị xóa.
        var sizes: [String: SizeInfo] = [:]
        for id in ids { sizes[id] = sizeInfo(for: id) }
        do {
            guard let deleted = try await env.library.deleteAssets(localIdentifiers: ids) else {
                outcome.cancelledByUser = true
                lastDeletion = outcome
                return outcome
            }
            // Mọi id đã gửi đều biến khỏi chỉ mục/kết quả (id không còn trong thư viện cũng là ảnh ma cần gỡ),
            // nhưng chỉ ảnh thật sự bị xóa mới tính vào hạn mức và dung lượng.
            try? env.store.deleteAssets(ids: ids)
            let idSet = Set(ids)
            result = result?.removing(ids: idSet)
            rebuildIndex()
            // Lọc theo kết quả mới: không để lại id không còn tồn tại trong lựa chọn (số trên Dashboard lệch).
            selected = selected.filter { itemIndex[$0] != nil }
            for id in ids { exactSizes[id] = nil }
            reloadCoverageFromStore()
            var bytes: Int64 = 0
            var estimated = false
            for id in deleted {
                if let size = sizes[id] {
                    bytes += size.bytes
                    if !size.isExact { estimated = true }
                }
            }
            outcome.deletedCount = deleted.count
            outcome.freedBytes = bytes
            outcome.freedBytesIsEstimated = estimated
            recordHistory(outcome)
            var tracker = recentlyDeleted
            tracker.record(bytes: bytes, free: DeviceStorage.current()?.free)
            saveRecentlyDeleted(tracker)
        } catch {
            outcome.errorMessage = error.localizedDescription
            errorMessage = error.localizedDescription
        }
        lastDeletion = outcome
        return outcome
    }

    /// Ghi nhận khoản xóa ngoài luồng dọn chính (vd. xóa bản gốc sau khi nén) để thẻ "Đã xóa gần đây" hiện.
    func recordExternalDeletion(bytes: Int64) {
        guard bytes > 0 else { return }
        var tracker = recentlyDeleted
        tracker.record(bytes: bytes, free: DeviceStorage.current()?.free)
        saveRecentlyDeleted(tracker)
    }

    private func saveRecentlyDeleted(_ tracker: RecentlyDeletedTracker) {
        recentlyDeleted = tracker
        defaults.set(try? JSONEncoder().encode(tracker), forKey: Self.recentlyDeletedKey)
    }

    /// Đọc lại và dọn khoản hết hạn / đã được làm trống; gọi khi mở app và khi về trang chủ.
    func refreshRecentlyDeleted() {
        var tracker = recentlyDeleted
        if tracker.entries.isEmpty,
           let data = defaults.data(forKey: Self.recentlyDeletedKey),
           let saved = try? JSONDecoder().decode(RecentlyDeletedTracker.self, from: data) {
            tracker = saved
        }
        tracker.refresh(freeNow: DeviceStorage.current()?.free)
        if tracker != recentlyDeleted || defaults.data(forKey: Self.recentlyDeletedKey) != nil {
            saveRecentlyDeleted(tracker)
        }
    }

    /// Người dùng báo đã làm trống "Đã xóa gần đây".
    func markRecentlyDeletedEmptied() {
        var tracker = recentlyDeleted
        tracker.clear()
        saveRecentlyDeleted(tracker)
    }

    /// Ảnh đã xóa thật rồi nên lỗi ghi lịch sử chỉ ghi log, không báo thành lỗi xóa.
    private func recordHistory(_ outcome: DeletionOutcome) {
        let record = CleanupRecord(
            date: Date(), itemCount: outcome.deletedCount, freedBytes: outcome.freedBytes,
            isEstimated: outcome.freedBytesIsEstimated
        )
        do {
            history = try CleanupHistory.append(record, at: historyURL)
        } catch {
            NSLog("Khong ghi duoc lich su don dep: %@", String(describing: error))
        }
    }

    // MARK: - Nội bộ UI

    private static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        var top = scene?.windows.first { $0.isKeyWindow }?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}
