import SwiftUI
import UIKit
import Photos

@MainActor
final class AppViewModel: ObservableObject {
    @Published var authState: LibraryAuthState
    @Published var progress = ScanProgress()
    @Published var isScanning = false
    @Published var result: DetectionResult?
    @Published var isDetecting = false
    @Published var selected: Set<String> = []
    @Published var errorMessage: String?

    let env: AppEnvironment
    private var scanTask: Task<Void, Never>?

    init(env: AppEnvironment) {
        self.env = env
        self.authState = PhotoLibraryService.currentAuthState()
    }

    var library: PhotoLibraryService { env.library }
    var hasAccess: Bool { authState == .authorized || authState == .limited }

    // MARK: - Quyền

    func requestPermission() async {
        authState = await PhotoLibraryService.requestAuthorization()
    }

    func refreshAuthState() {
        authState = PhotoLibraryService.currentAuthState()
    }

    // MARK: - Quét

    func startScan() {
        guard !isScanning, hasAccess else { return }
        isScanning = true
        errorMessage = nil
        // Giữ màn hình sáng trong lúc quét foreground.
        UIApplication.shared.isIdleTimerDisabled = true
        scanTask = Task { [weak self] in
            guard let self else { return }
            let outcome = await self.env.coordinator.run(mode: .full) { [weak self] p in
                Task { @MainActor in self?.progress = p }
            }
            self.progress = outcome
            self.isScanning = false
            UIApplication.shared.isIdleTimerDisabled = false
            if outcome.phase == .finished {
                await self.loadResults()
            } else if outcome.phase == .failed {
                self.errorMessage = outcome.message
            }
        }
    }

    func cancelScan() {
        scanTask?.cancel()
    }

    func loadResults() async {
        isDetecting = true
        defer { isDetecting = false }
        do {
            let detected = try await env.detection.detect()
            result = detected
            selected = detected.preselectedIds
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Chọn và xóa

    func binding(for id: String) -> Binding<Bool> {
        Binding(
            get: { self.selected.contains(id) },
            set: { isOn in
                if isOn { self.selected.insert(id) } else { self.selected.remove(id) }
            }
        )
    }

    /// Xóa các ảnh đang chọn. Trả true nếu đã xóa.
    func deleteSelected() async -> Bool {
        let ids = Array(selected)
        guard !ids.isEmpty else { return false }
        do {
            let done = try await env.library.deleteAssets(localIdentifiers: ids)
            guard done else { return false }
            try? env.store.deleteAssets(ids: ids)
            result = result?.removing(ids: Set(ids))
            selected.subtract(ids)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    // MARK: - Limited Access

    /// Mở bộ chọn ảnh của hệ thống khi quyền là .limited.
    func presentLimitedPicker() {
        guard let root = Self.topViewController() else { return }
        PHPhotoLibrary.shared().presentLimitedLibraryPicker(from: root)
    }

    private static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        var top = scene?.windows.first { $0.isKeyWindow }?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}
