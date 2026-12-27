import Foundation
import StoreKit

/// Mua một lần để mở khóa (StoreKit 2, iOS 16+). Tạo 1 lần ở App (`@StateObject`) và sống suốt vòng đời app:
/// init bắt đầu nghe `Transaction.updates` ngay (giao dịch hoàn tất ngoài app, Ask to Buy, hoàn tiền...).
@MainActor
final class StoreService: ObservableObject {
    enum PurchaseOutcome: Equatable {
        case success
        case cancelled
        /// Chờ duyệt (Ask to Buy / xác thực thêm). Khi duyệt xong, `Transaction.updates` sẽ mở khóa.
        case pending
        /// Lỗi (xem `lastError`) hoặc đang có một giao dịch chạy.
        case failed
    }

    private enum StoreError: LocalizedError {
        case productUnavailable
        case nothingToRestore
        case unverified

        var errorDescription: String? {
            switch self {
            case .productUnavailable:
                // Không tải được sản phẩm (mất mạng, chưa cấu hình App Store Connect).
                return String(localized: "The purchase is not available right now. Please check your connection and try again.",
                              comment: "Lỗi: không tải được sản phẩm mua trong app")
            case .nothingToRestore:
                // Khôi phục xong mà Apple ID này không có giao dịch mở khóa.
                return String(localized: "No previous purchase was found for this Apple ID.",
                              comment: "Thông báo: khôi phục mua nhưng không có giao dịch nào")
            case .unverified:
                // Giao dịch không qua được kiểm chữ ký của Apple.
                return String(localized: "We could not verify this purchase with the App Store.",
                              comment: "Lỗi: giao dịch không xác minh được")
            }
        }
    }

    /// Đã mua (từ `Transaction.currentEntitlements`). Mặc định false đến khi kiểm xong, xem `didCheckEntitlements`.
    @Published private(set) var isUnlocked = false
    /// Đã kiểm entitlement ít nhất một lần; UI nên chờ cờ này trước khi chặn người dùng ở giây đầu.
    @Published private(set) var didCheckEntitlements = false
    @Published private(set) var product: Product?
    @Published private(set) var isLoadingProduct = false
    @Published private(set) var isPurchasing = false
    @Published private(set) var isRestoring = false
    @Published private(set) var isPending = false
    /// Thông báo lỗi đã dịch, sẵn để hiện. Xóa bằng `clearError()`.
    @Published private(set) var lastError: String?

    /// Giá đã định dạng theo cửa hàng của người dùng (vd "99.000 ₫"); nil nếu chưa tải được.
    var displayPrice: String? { product?.displayPrice }

    private let productId: String
    // Không có deinit để hủy: StoreService sống suốt vòng đời app (@StateObject ở App).
    // TODO(Mac): nếu sau này cần hủy, dùng isolated deinit hoặc cancel từ chỗ sở hữu.
    private var updatesTask: Task<Void, Never>?
    /// Đã thấy giao dịch mua hợp lệ trong phiên này: currentEntitlements có thể chưa kịp cập nhật ngay sau khi mua,
    /// không được để lần đọc lại đó khóa lại người vừa trả tiền. Chỉ xóa khi thấy giao dịch bị thu hồi (hoàn tiền).
    private var unlockedThisSession = false
    private var loadingTask: Task<Bool, Never>?

    init(productId: String = StoreConfig.unlockProductId) {
        self.productId = productId
        guard StoreConfig.paymentsEnabled else {
            isUnlocked = true
            didCheckEntitlements = true
            return
        }
        startListening()
        Task { [weak self] in
            await self?.refreshEntitlements()
            await self?.loadProduct()
        }
    }

    func clearError() { lastError = nil }

    // MARK: - Sản phẩm

    /// Tải thông tin sản phẩm (giá). Gọi lại được khi lần đầu lỗi. Gọi đồng thời thì chờ lần đang chạy
    /// (tránh `purchase()` báo "không có sản phẩm" chỉ vì lần tải lúc khởi động chưa xong).
    /// `reportError` true chỉ khi người dùng chủ động (bấm mua / thử lại); tải ngầm lúc khởi động không đặt `lastError`,
    /// nếu không hộp thoại lỗi cũ sẽ bật ngay khi mở màn mua.
    func loadProduct(reportError: Bool = false) async {
        let task: Task<Bool, Never>
        if let running = loadingTask {
            task = running
        } else {
            isLoadingProduct = true
            let id = productId
            task = Task { [weak self] in
                do {
                    let products = try await Product.products(for: [id])
                    self?.product = products.first
                    return products.first != nil
                } catch {
                    return false
                }
            }
            loadingTask = task
        }
        let loaded = await task.value
        if loadingTask != nil {
            loadingTask = nil
            isLoadingProduct = false
        }
        if !loaded && reportError { lastError = StoreError.productUnavailable.localizedDescription }
    }

    // MARK: - Ủng hộ (tiêu thụ được, không mở khóa gì)

    @Published private(set) var supportProducts: [Product] = []
    @Published private(set) var isSupporting = false
    /// Tăng mỗi lần ủng hộ thành công để màn Ủng hộ hiện lời cảm ơn.
    @Published private(set) var supportThanksCount = 0

    func loadSupportProducts() async {
        guard supportProducts.isEmpty else { return }
        do {
            let products = try await Product.products(for: StoreConfig.supportProductIds)
            let order = StoreConfig.supportProductIds
            supportProducts = products.sorted { (order.firstIndex(of: $0.id) ?? 0) < (order.firstIndex(of: $1.id) ?? 0) }
        } catch {
            supportProducts = []
        }
    }

    @discardableResult
    func purchaseSupport(_ product: Product) async -> PurchaseOutcome {
        guard !isSupporting, !isPurchasing else { return .failed }
        isSupporting = true
        defer { isSupporting = false }
        do {
            switch try await product.purchase() {
            case .success(.verified(let transaction)):
                await transaction.finish()
                supportThanksCount += 1
                return .success
            case .success(.unverified):
                lastError = StoreError.unverified.localizedDescription
                return .failed
            case .userCancelled: return .cancelled
            case .pending: return .pending
            @unknown default: return .failed
            }
        } catch {
            lastError = error.localizedDescription
            return .failed
        }
    }

    // MARK: - Mua

    @discardableResult
    func purchase() async -> PurchaseOutcome {
        guard !isPurchasing else { return .failed }
        isPurchasing = true
        defer { isPurchasing = false }

        if product == nil { await loadProduct(reportError: true) }
        guard let product else { return .failed }  // loadProduct đã đặt lastError

        do {
            switch try await product.purchase() {
            case .success(let verification):
                switch verification {
                case .verified(let transaction):
                    // Giao hàng (mở khóa) xong mới finish, theo hướng dẫn của Apple. Mở khóa thẳng từ giao dịch vừa
                    // xác minh, không đọc lại currentEntitlements (có thể chưa kịp cập nhật và làm người vừa trả tiền vẫn bị khóa).
                    guard transaction.productID == productId, transaction.revocationDate == nil else {
                        await transaction.finish()
                        lastError = StoreError.productUnavailable.localizedDescription
                        return .failed
                    }
                    unlockedThisSession = true
                    isUnlocked = true
                    didCheckEntitlements = true
                    isPending = false
                    await transaction.finish()
                    return .success
                case .unverified:
                    lastError = StoreError.unverified.localizedDescription
                    return .failed
                }
            case .userCancelled:
                return .cancelled
            case .pending:
                isPending = true
                return .pending
            @unknown default:
                lastError = StoreError.productUnavailable.localizedDescription
                return .failed
            }
        } catch {
            lastError = error.localizedDescription
            return .failed
        }
    }

    // MARK: - Khôi phục

    /// Đồng bộ giao dịch với App Store (có thể hiện hộp thoại đăng nhập Apple ID), rồi kiểm lại entitlement.
    func restore() async {
        guard !isRestoring else { return }
        isRestoring = true
        defer { isRestoring = false }
        var cancelled = false
        do {
            try await AppStore.sync()
        } catch StoreKitError.userCancelled {   // TODO(Mac): kiểm AppStore.sync() thật sự ném lỗi này khi hủy đăng nhập
            // Người dùng hủy đăng nhập: không coi là lỗi, cũng không báo "không có gì để khôi phục".
            cancelled = true
        } catch {
            lastError = error.localizedDescription
        }
        await refreshEntitlements()
        // Báo rõ khi không có gì để khôi phục (không thì bấm xong mà không có phản hồi nào).
        if !isUnlocked && !cancelled && lastError == nil { lastError = StoreError.nothingToRestore.localizedDescription }
    }

    // MARK: - Entitlement

    /// Đọc `Transaction.currentEntitlements` (chạy được khi offline từ dữ liệu đã có trên máy).
    func refreshEntitlements() async {
        guard StoreConfig.paymentsEnabled else { isUnlocked = true; didCheckEntitlements = true; return }
        var unlocked = false
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            if transaction.productID == productId && transaction.revocationDate == nil {
                unlocked = true
            }
        }
        #if DEBUG
        // UI test trên Simulator: coi như đã mua Premium để chụp/thử tính năng bị khóa.
        if ProcessInfo.processInfo.arguments.contains("-smokePremium") { unlockedThisSession = true }
        #endif
        isUnlocked = unlocked || unlockedThisSession
        if isUnlocked { isPending = false }
        didCheckEntitlements = true
    }

    // MARK: - Transaction.updates

    private func startListening() {
        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                guard let self else { return }
                await self.handleUpdate(result)
            }
        }
    }

    private func handleUpdate(_ result: VerificationResult<Transaction>) async {
        switch result {
        case .verified(let transaction):
            if StoreConfig.supportProductIds.contains(transaction.productID) {
                await transaction.finish()   // gói ủng hộ không mở khóa gì
                return
            }
            if transaction.productID == productId {
                // Hoàn tiền/thu hồi: khóa lại; giao dịch hợp lệ (vd. "chờ duyệt" vừa được duyệt): mở khóa ngay.
                unlockedThisSession = transaction.revocationDate == nil
            }
            await refreshEntitlements()
            await transaction.finish()
        case .unverified:
            // Không mở khóa, không finish: để Apple gửi lại ở lần khởi động sau.
            lastError = StoreError.unverified.localizedDescription
        }
    }
}
