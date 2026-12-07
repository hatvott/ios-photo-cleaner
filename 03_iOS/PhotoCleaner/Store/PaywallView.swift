import SwiftUI

/// Màn mở khóa. Cần `StoreService` và `DeletionQuota` trong environment (xem TICH_HOP.md).
/// Chuỗi dùng key tiếng Anh; bản dịch vi/en nằm ở String Catalog (comment tiếng Việt cho người dịch).
struct PaywallView: View {
    @EnvironmentObject private var store: StoreService
    @EnvironmentObject private var quota: DeletionQuota
    @Environment(\.dismiss) private var dismiss
    @State private var dismissTask: Task<Void, Never>?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header
                benefits
                if store.isUnlocked {
                    unlockedNotice
                } else {
                    purchaseSection
                }
                legalLinks
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color(.systemBackground))
        .overlay(alignment: .topTrailing) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title2)
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.secondary)
                    .padding(16)
            }
            .accessibilityLabel(Text("Close", comment: "Nút đóng màn mở khóa"))
        }
        // TODO(Mac): kiểm overload alert(_ title: Text, isPresented:, actions:, message:) biên dịch đúng.
        .alert(
            Text("Something went wrong", comment: "Tiêu đề hộp thoại lỗi mua hàng"),
            isPresented: Binding(
                get: { store.lastError != nil },
                set: { if !$0 { store.clearError() } }
            )
        ) {
            Button(role: .cancel) {} label: { Text("OK", comment: "Nút đóng hộp thoại") }
        } message: {
            Text(verbatim: store.lastError ?? "")
        }
        .task {
            // Lỗi cũ (vd tải giá lúc khởi động) không được bật hộp thoại ngay khi mở màn; chưa có giá thì thử tải lại.
            store.clearError()
            if store.product == nil { await store.loadProduct() }
        }
        .onChange(of: store.isUnlocked) { unlocked in
            // Mua hoặc khôi phục thành công: đóng sau một nhịp để người dùng thấy xác nhận.
            // Hủy khi màn đã đóng (người dùng bấm X trước), tránh dismiss nhầm lần mở sau.
            dismissTask?.cancel()
            guard unlocked else { return }
            dismissTask = Task {
                try? await Task.sleep(nanoseconds: 1_200_000_000)
                if !Task.isCancelled { dismiss() }
            }
        }
        .onDisappear { dismissTask?.cancel() }
    }

    // MARK: - Phần giao diện

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: "sparkles")
                .font(.system(size: 44))
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            Text("Unlock unlimited cleanup", comment: "Tiêu đề màn mở khóa")
                .font(.largeTitle.bold())
            if let remaining = quota.remainingToday {
                Text("You can delete \(remaining) more photos today on the free plan.",
                     comment: "Số ảnh còn được xóa miễn phí hôm nay")
                    .font(.body)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.top, 24)
    }

    private var benefits: some View {
        VStack(alignment: .leading, spacing: 14) {
            BenefitRow(text: Text("No daily limit on deleting photos",
                                  comment: "Lợi ích: bỏ giới hạn 50 ảnh/ngày"))
            BenefitRow(text: Text("One-time purchase, no subscription",
                                  comment: "Lợi ích: mua một lần, không thuê bao"))
            BenefitRow(text: Text("No ads, ever",
                                  comment: "Lợi ích: không quảng cáo"))
            BenefitRow(text: Text("Photos are analyzed on your device and never uploaded",
                                  comment: "Lợi ích: ảnh xử lý trên máy, không gửi đi"))
        }
    }

    private var purchaseSection: some View {
        VStack(spacing: 12) {
            Button {
                Task { await store.purchase() }
            } label: {
                Group {
                    if store.isPurchasing {
                        ProgressView().accessibilityLabel(Text("Purchasing…"))
                    } else if let price = store.displayPrice {
                        Text("Unlock for \(price)", comment: "Nút mua; %@ là giá đã định dạng, vd 99.000 ₫")
                    } else {
                        Text("Unlock", comment: "Nút mua khi chưa có giá")
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 28)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(store.isPurchasing || store.isRestoring || (store.product == nil && store.isLoadingProduct))

            if store.product == nil && !store.isLoadingProduct {
                Button {
                    Task { await store.loadProduct(reportError: true) }
                } label: {
                    Text("Retry loading price", comment: "Nút thử tải lại giá khi lỗi mạng")
                }
                .font(.footnote)
            }

            if store.isPending {
                Text("Your purchase is waiting for approval. It will unlock automatically once approved.",
                     comment: "Giao dịch đang chờ duyệt (Ask to Buy)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            Button {
                Task { await store.restore() }
            } label: {
                if store.isRestoring {
                    ProgressView()
                } else {
                    Text("Restore purchase", comment: "Nút khôi phục giao dịch đã mua")
                }
            }
            .disabled(store.isPurchasing || store.isRestoring)
        }
    }

    private var unlockedNotice: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.seal.fill")
                .foregroundStyle(.green)
                .accessibilityHidden(true)
            Text("Unlocked. Thank you for your support!", comment: "Đã mở khóa, lời cảm ơn")
                .font(.headline)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }

    private var legalLinks: some View {
        HStack(spacing: 16) {
            // Ẩn khi URL còn là placeholder example.com (xem StoreConfig).
            if StoreConfig.showPrivacyPolicyLink {
                Link(destination: StoreConfig.privacyPolicyURL) {
                    Text("Privacy Policy", comment: "Liên kết chính sách quyền riêng tư")
                }
            }
            if StoreConfig.showTermsOfUseLink {
                Link(destination: StoreConfig.termsOfUseURL) {
                    Text("Terms of Use", comment: "Liên kết điều khoản sử dụng")
                }
            }
        }
        .font(.footnote)
        .frame(maxWidth: .infinity)
    }
}

private struct BenefitRow: View {
    let text: Text

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            text
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
