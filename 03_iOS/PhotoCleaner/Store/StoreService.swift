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
        case unverified

        var errorDescription: String? {
            switch self {
            case .productUnavailable:
                // Không tải được sản phẩm (mất mạng, chưa cấu hình App Store Connect).
                return String(localized: "The purchase is not available right now. Please check your connection and try again.",
                              comment: "Lỗi: không tải được sản phẩm mua trong app")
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

    init(productId: String = StoreConfig.unlockProductId) {
        self.productId = productId
        startListening()
        Task { [weak self] in
            await self?.refreshEntitlements()
            await self?.loadProduct()
        }
    }

    func clearError() { lastError = nil }

    // MARK: - Sản phẩm

    /// Tải thông tin sản phẩm (giá). Gọi lại được khi lần đầu lỗi.
    func loadProduct() async {
        guard !isLoadingProduct else { return }
        isLoadingProduct = true
        defer { isLoadingProduct = false }
        do {
            let products = try await Product.products(for: [productId])
            product = products.first
            if product == nil { lastError = StoreError.productUnavailable.localizedDescription }
        } catch {
            lastError = StoreError.productUnavailable.localizedDescription
        }
    }

    // MARK: - Mua

    @discardableResult
    func purchase() async -> PurchaseOutcome {
        guard !isPurchasing else { return .failed }
        isPurchasing = true
        defer { isPurchasing = false }

        if product == nil { await loadProduct() }
        guard let product else {
            lastError = StoreError.productUnavailable.localizedDescription
            return .failed
        }

        do {
            switch try await product.purchase() {
            case .success(let verification):
                switch verification {
                case .verified(let transaction):
                    // Giao hàng (mở khóa) xong mới finish, theo hướng dẫn của Apple.
                    await refreshEntitlements()
                    await transaction.finish()
                    isPending = false
                    return isUnlocked ? .success : .failed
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
        do {
            try await AppStore.sync()
        } catch StoreKitError.userCancelled {   // TODO(Mac): kiểm AppStore.sync() thật sự ném lỗi này khi hủy đăng nhập
            // Người dùng hủy đăng nhập: không coi là lỗi.
        } catch {
            lastError = error.localizedDescription
        }
        await refreshEntitlements()
    }

    // MARK: - Entitlement

    /// Đọc `Transaction.currentEntitlements` (chạy được khi offline từ dữ liệu đã có trên máy).
    func refreshEntitlements() async {
        var unlocked = false
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            if transaction.productID == productId && transaction.revocationDate == nil {
                unlocked = true
            }
        }
        isUnlocked = unlocked
        if unlocked { isPending = false }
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
            await refreshEntitlements()
            await transaction.finish()
        case .unverified:
            // Không mở khóa, không finish: để Apple gửi lại ở lần khởi động sau.
            lastError = StoreError.unverified.localizedDescription
        }
    }
}
