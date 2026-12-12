import SwiftUI

/// Bản xem mờ của tính năng Premium: nội dung hiện mờ, không chạm được, kèm nút mở màn Premium.
/// Đã mua Premium thì hiện nội dung bình thường.
struct PremiumGate<Content: View>: View {
    @EnvironmentObject private var store: StoreService
    @State private var showPaywall = false
    private let content: Content

    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        if store.isUnlocked || !store.didCheckEntitlements {
            content
        } else {
            content
                .blur(radius: 10)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .overlay {
                    VStack(spacing: 12) {
                        Image(systemName: "lock.fill").font(.largeTitle)
                        Text("This is a Premium feature", comment: "Tiêu đề khóa tính năng Premium")
                            .font(.headline)
                        Button { showPaywall = true } label: {
                            Text("See Premium", comment: "Nút mở màn Premium").frame(minWidth: 160, minHeight: 28)
                        }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("premium.see")
                    }
                    .padding(24)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
                .sheet(isPresented: $showPaywall) { PaywallView() }
        }
    }
}
