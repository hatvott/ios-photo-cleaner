import SwiftUI
import StoreKit

/// Màn chúc mừng sau khi xóa (đồng bộ bản Android, success/SuccessScreen).
/// Dung lượng chỉ trả lại khi album "Đã xóa gần đây" được dọn, nên phải nói rõ ngay trên màn này.
struct SuccessView: View {
    let outcome: DeletionOutcome
    /// Ghi chú thêm: mục không xóa được, mục còn chọn vì hết hạn mức.
    let details: [String]
    let onDone: () -> Void
    /// Còn loại khác để dọn thì hiện nút "Dọn tiếp".
    var onContinue: (() -> Void)?
    /// Hiện thẻ đánh giá nhẹ (chỉ khi PromptState cho phép, tối đa một lần).
    var askRating = false

    @Environment(\.requestReview) private var requestReview
    @Environment(\.openURL) private var openURL
    @State private var rating = 0
    @State private var ratingVisible = false

    var body: some View {
        ZStack {
            Theme.heroGradient.ignoresSafeArea()
            if outcome.deletedCount > 0 {
                Confetti().ignoresSafeArea()
            }
            GeometryReader { proxy in
                // Cuộn được khi chữ lớn hoặc máy nhỏ.
                ScrollView {
                    content
                        .padding(28)
                        .frame(maxWidth: .infinity, minHeight: proxy.size.height)
                }
            }
        }
        .foregroundStyle(.white)
    }

    private var content: some View {
        VStack(spacing: 12) {
            Mascot(size: 112, celebrate: outcome.deletedCount > 0)
            if outcome.deletedCount > 0 {
                Text("All clean!")
                    .font(.headline)
                    .opacity(0.85)
                Text(Fmt.size(outcome.freedBytes, estimated: outcome.freedBytesIsEstimated))
                    .font(.system(size: 52, weight: .heavy))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                Text("about to be freed")
                    .font(.subheadline.weight(.semibold))
                Text("\(outcome.deletedCount) items moved to Recently Deleted")
                    .font(.footnote.weight(.semibold))
                Text("To get the space back now, open Photos, go to Albums > Recently Deleted and delete them there.")
                    .font(.footnote)
                    .opacity(0.85)
            } else {
                Text("Nothing was deleted")
                    .font(.title2.bold())
            }
            ForEach(details, id: \.self) { line in
                Text(verbatim: line)
                    .font(.footnote)
            }
            if askRating, outcome.deletedCount > 0 {
                ratingCard
                    .opacity(ratingVisible ? 1 : 0)
                    .offset(y: ratingVisible ? 0 : 8)
                    .padding(.top, 8)
                    // Hiện sau khi người dùng kịp đọc kết quả, không chen vào khoảnh khắc chúc mừng.
                    .task {
                        try? await Task.sleep(nanoseconds: 1_500_000_000)
                        withAnimation(.easeOut(duration: 0.4)) { ratingVisible = true }
                    }
            }
            HStack(spacing: 10) {
                Button(action: onDone) {
                    pill(Text("Done"), filled: onContinue == nil)
                }
                .accessibilityIdentifier("success.done")
                if let onContinue {
                    Button(action: onContinue) {
                        pill(Text("Clean more"), filled: true)
                    }
                }
            }
            .frame(maxWidth: 320)
            .padding(.top, 14)
        }
        .multilineTextAlignment(.center)
    }

    /// Thẻ đánh giá: chạm sao. 4–5 sao mở hộp đánh giá của hệ thống; 1–3 sao chỉ mời góp ý, không đẩy lên App Store.
    private var ratingCard: some View {
        VStack(spacing: 8) {
            if rating == 0 {
                Text("Enjoying Picgon?").font(.subheadline.weight(.semibold))
                HStack(spacing: 6) {
                    ForEach(1...5, id: \.self) { n in
                        Button { choose(n) } label: {
                            Image(systemName: "star")
                                .font(.title2)
                                .frame(minWidth: 44, minHeight: 44)
                        }
                        .accessibilityLabel(Text(verbatim: "\(n)/5"))
                    }
                }
                Text("Tap a star to rate").font(.caption).opacity(0.8)
            } else if rating >= 4 {
                starRow
                Text("Thanks! Glad it helped.").font(.subheadline.weight(.semibold))
            } else {
                starRow
                Text("Sorry it fell short. Tell us what to improve?").font(.footnote)
                if let url = AboutConfig.feedbackURL {
                    Button { openURL(url) } label: { Text("Send feedback").font(.footnote.weight(.semibold)) }
                        .buttonStyle(.bordered).tint(.white)
                }
            }
        }
        .frame(maxWidth: 320)
        .padding(14)
        .background(Color.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 16))
        .animation(.easeInOut(duration: 0.25), value: rating)
    }

    private var starRow: some View {
        HStack(spacing: 4) {
            ForEach(1...5, id: \.self) { n in
                Image(systemName: n <= rating ? "star.fill" : "star")
                    .foregroundStyle(n <= rating ? Theme.gold : .white)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(rating)/5"))
    }

    private func choose(_ n: Int) {
        rating = n
        if n >= 4 {
            // Chờ nhịp ngắn cho người dùng thấy lời cảm ơn rồi mới hiện hộp của hệ thống.
            Task {
                try? await Task.sleep(nanoseconds: 700_000_000)
                requestReview()
            }
        }
    }

    private func pill(_ title: Text, filled: Bool) -> some View {
        title
            .font(.headline)
            .foregroundStyle(filled ? Theme.primary : Color.white)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(Color.white.opacity(filled ? 1 : 0.2), in: Capsule())
    }
}

/// Pháo giấy rơi một lần. Tắt chuyển động khi người dùng bật Giảm chuyển động.
private struct Confetti: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var fallen = false

    private static let colors: [Color] = [Theme.gold, .white, Color(hex: 0x7CF5C4), Color(hex: 0xFF8FB1)]

    var body: some View {
        GeometryReader { proxy in
            ForEach(0..<36, id: \.self) { i in
                RoundedRectangle(cornerRadius: 2)
                    .fill(Self.colors[i % Self.colors.count])
                    .frame(width: 7, height: 12)
                    .rotationEffect(.degrees(Double(i * 47 % 360) + (fallen ? 180 : 0)))
                    // Vị trí giả ngẫu nhiên cố định theo chỉ số, không đổi mỗi lần dựng lại.
                    .position(
                        x: proxy.size.width * CGFloat((i * 61) % 100) / 100,
                        y: fallen || reduceMotion
                            ? proxy.size.height * CGFloat((i * 37) % 38) / 100
                            : -20
                    )
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 1.4)) { fallen = true }
        }
    }
}
