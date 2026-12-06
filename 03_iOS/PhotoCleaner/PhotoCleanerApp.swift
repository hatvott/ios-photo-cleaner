import SwiftUI
import PhotoCleanerCore

/// Gom các dịch vụ dùng chung. Tạo 1 lần khi app khởi động.
final class AppEnvironment {
    let thresholds: Thresholds
    let library: PhotoLibraryService
    let store: IndexStore
    let featurePrints: FeaturePrintService
    let coordinator: ScanCoordinator
    let detection: DetectionService

    init(thresholds: Thresholds, store: IndexStore) {
        self.thresholds = thresholds
        self.store = store
        let library = PhotoLibraryService(thumbnailLongSide: CGFloat(thresholds.thumbnailLongSide))
        self.library = library
        let featurePrints = FeaturePrintService(library: library, store: store)
        self.featurePrints = featurePrints
        self.coordinator = ScanCoordinator(
            library: library,
            store: store,
            config: ScanConfig(algoVersion: thresholds.algorithmVersion, blurGrid: thresholds.blurGrid)
        )
        self.detection = DetectionService(store: store, featurePrints: featurePrints, thresholds: thresholds)
    }

    static func make() throws -> AppEnvironment {
        AppEnvironment(thresholds: loadThresholds(), store: try IndexStore.defaultStore())
    }

    /// Đọc thresholds.json trong bundle; lỗi thì dùng giá trị tạm trong code.
    static func loadThresholds() -> Thresholds {
        guard let url = Bundle.main.url(forResource: "thresholds", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let decoded = try? Thresholds.decode(from: data)
        else { return Thresholds.fallback }
        return decoded
    }
}

@main
struct PhotoCleanerApp: App {
    private let startup: Result<AppEnvironment, Error>

    init() {
        let result = Result { try AppEnvironment.make() }
        startup = result
        if case .success(let environment) = result {
            BackgroundScan.register(coordinator: environment.coordinator)
        }
    }

    var body: some Scene {
        WindowGroup {
            switch startup {
            case .success(let environment):
                RootView(env: environment)
            case .failure(let error):
                Text("Không mở được chỉ mục: \(error.localizedDescription)")
                    .padding()
            }
        }
    }
}
