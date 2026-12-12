import SwiftUI
import StoreKit

/// Màn Ủng hộ tác giả: mua tự nguyện, không mở khóa gì. Hiện sau lần xóa thứ 2 (một lần) và ở mục cuối trang chủ.
struct SupportView: View {
    @EnvironmentObject private var store: StoreService
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Text("Thank you for using ECleanup AI", comment: "Tiêu đề màn ủng hộ")
                        .font(.title2.bold())
                        .multilineTextAlignment(.center)
                    Text("The app is free to clean up. If it saved you space, you can support the developer. Optional, one-time, nothing is locked.",
                         comment: "Mô tả màn ủng hộ: tự nguyện, không khóa gì")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    if store.supportThanksCount > 0 {
                        Label {
                            Text("Thank you for your support!", comment: "Lời cảm ơn sau khi ủng hộ")
                        } icon: { Image(systemName: "heart.fill").foregroundStyle(.pink) }
                            .font(.headline)
                    }
                    if store.supportProducts.isEmpty {
                        ProgressView().padding()
                    } else {
                        ForEach(store.supportProducts, id: \.id) { product in
                            Button {
                                Task { await store.purchaseSupport(product) }
                            } label: {
                                HStack {
                                    Text(product.displayName)
                                    Spacer()
                                    Text(product.displayPrice).bold()
                                }
                                .padding(14)
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .background(Theme.success.opacity(0.13), in: RoundedRectangle(cornerRadius: 14))
                            }
                            .buttonStyle(.plain)
                            .disabled(store.isSupporting)
                        }
                    }
                    Button { dismiss() } label: {
                        Text("Maybe later", comment: "Nút đóng màn ủng hộ").frame(maxWidth: .infinity, minHeight: 44)
                    }
                }
                .padding(24)
            }
            .task { await store.loadSupportProducts() }
        }
    }
}
