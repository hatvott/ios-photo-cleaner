import SwiftUI

/// Hướng dẫn nhanh cách dùng (quét, xem lại, xóa). Khác màn chào (giá trị và xin quyền): hiện 1 lần sau khi có quyền
/// ảnh, bỏ qua được, xem lại từ Cài đặt.
struct GuideView: View {
    static let seenKey = "guide.seen"

    @Environment(\.dismiss) private var dismiss
    @State private var page = 0

    private let lastPage = 2

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Text("Skip").frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityIdentifier("guide.skip")
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)

            TabView(selection: $page) {
                IntroPage(
                    symbol: "sparkles",
                    title: Text("Scan your library"),
                    message: Text("Tap Smart scan and keep the app open. Progress is saved if you stop.")
                ).tag(0)
                IntroPage(
                    symbol: "checklist",
                    title: Text("Review before you delete"),
                    message: Text("Open a category to check each item. Swipe mode lets you go through them one at a time.")
                ).tag(1)
                IntroPage(
                    symbol: "trash",
                    title: Text("Delete safely"),
                    message: Text("iOS asks you to confirm. Deleted items stay in Recently Deleted for 30 days.")
                ).tag(2)
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .interactive))

            Button {
                if page < lastPage {
                    withAnimation { page += 1 }
                } else {
                    dismiss()
                }
            } label: {
                Text(page < lastPage ? LocalizedStringKey("Next") : LocalizedStringKey("Done"))
                    .frame(maxWidth: .infinity, minHeight: 28)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
            .accessibilityIdentifier("guide.next")
        }
        .background(Color(.systemBackground))
    }
}
