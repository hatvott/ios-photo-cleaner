import SwiftUI

/// Xem trước toàn bộ mục sẽ xóa. Chạm ảnh để bỏ chọn. Kiểm hạn mức ngày (DeletionQuota) trước khi gọi PhotoKit.
///
/// Hành vi hạn mức (bản miễn phí, `StoreConfig.freeDailyDeleteLimit` = 50 ảnh/ngày):
/// - Số chọn <= số còn lại hôm nay (hoặc đã mở khóa): hộp xác nhận rồi xóa tất cả.
/// - Số chọn > số còn lại và còn >= 1: hỏi "xóa N ảnh dung lượng lớn nhất" hoặc "mở khóa"; phần còn lại giữ nguyên trong lựa chọn.
/// - Còn 0: hiện thẳng PaywallView.
/// Chỉ ghi nhận vào hạn mức khi PhotoKit báo xóa thành công (không tính khi người dùng bấm Hủy ở hộp thoại hệ thống).
struct DeletePreviewView: View {
    /// Chuyển thẳng sang loại còn mục để dọn (từ màn chúc mừng).
    var onContinue: (CleanupKind) -> Void = { _ in }

    @EnvironmentObject private var model: AppViewModel
    @EnvironmentObject private var store: StoreService
    @EnvironmentObject private var quota: DeletionQuota
    @EnvironmentObject private var prompts: PromptState
    @Environment(\.dismiss) private var dismiss

    @State private var viewer: ViewerRequest?
    @State private var showConfirm = false
    @State private var showQuotaChoice = false
    @State private var showPaywall = false
    @State private var showSupport = false
    @State private var isDeleting = false
    @State private var report: DeletionOutcome?
    /// Số mục bị bỏ khỏi lần xóa vì nay là ảnh yêu thích (AppViewModel.delete lọc lại ngay trước khi xóa).
    @State private var skippedCount = 0
    /// Lần xóa này được mời đánh giá (thẻ nhẹ trên màn chúc mừng, thay cho hộp hệ thống bật ngay lúc xóa).
    @State private var askRating = false
    @ScaledMetric(relativeTo: .body) private var minCell: CGFloat = 96

    var body: some View {
        // Đếm theo đúng các mục hiển thị (selectedItems), không theo model.selected: tập chọn có thể còn id mồ côi
        // (mục đã rời kết quả) làm số trên nút khác số ảnh thật sự bị xóa.
        let items = model.selectedItems
        let selection = summary(of: items)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                summaryBlock(count: selection.count, bytes: selection.bytes, estimated: selection.isEstimated)
                groupWarning
                quotaNotice(count: selection.count)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: minCell), spacing: 8, alignment: .top)], spacing: 12) {
                    ForEach(items) { item in
                        AssetCell(item: item) { viewer = ViewerRequest(ids: items.map(\.id), start: item.id) }
                    }
                }
                Text("Tap a photo to deselect it. Deleted photos go to Recently Deleted for 30 days. The space is only given back when you empty that album in the Photos app.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding()
        }
        // Nền nhóm để thẻ secondarySystemGroupedBackground nổi lên ở giao diện sáng.
        .background(Color(.systemGroupedBackground))
        .navigationTitle(Text("Review before deleting"))
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) { deleteBar(count: selection.count) }
        .fullScreenCover(item: $viewer) { PhotoViewerView(request: $0) }
        .sheet(isPresented: $showPaywall) { PaywallView() }
        .sheet(isPresented: $showSupport) { SupportView() }
        .confirmationDialog(
            Text("Delete \(selection.count) items?"),
            isPresented: $showConfirm,
            titleVisibility: .visible
        ) {
            Button(role: .destructive) {
                // Đọc lại lựa chọn tại thời điểm bấm, không dùng `items` đã chụp lúc dựng hộp thoại.
                run(ids: model.selectedItems.map(\.id))
            } label: {
                Text("Delete")
            }
            Button(role: .cancel) {} label: { Text("Cancel") }
        } message: {
            Text("They move to Recently Deleted and stay there for 30 days. iOS will ask you to confirm once more.")
        }
        .confirmationDialog(
            Text("Daily free limit"),
            isPresented: $showQuotaChoice,
            titleVisibility: .visible
        ) {
            if let remaining = remainingToday, remaining > 0 {
                Button(role: .destructive) {
                    run(ids: largestFirst(model.selectedItems, limit: remaining))
                } label: {
                    Text("Delete the \(remaining) largest")
                }
            }
            Button {
                showPaywall = true
            } label: {
                Text("Unlock unlimited cleanup")
            }
            Button(role: .cancel) {} label: { Text("Cancel") }
        } message: {
            Text("You selected \(selection.count), but the free plan allows \(remainingToday ?? 0) more today. The rest stay selected for tomorrow.")
        }
        .fullScreenCover(isPresented: Binding(get: { report != nil }, set: { if !$0 { report = nil } })) {
            if let report {
                SuccessView(outcome: report, details: reportDetails, onDone: {
                    self.report = nil
                    if model.selectedItems.isEmpty { dismiss() }
                }, onContinue: nextKind.map { kind in
                    {
                        self.report = nil
                        onContinue(kind)
                    }
                }, askRating: askRating)
            }
        }
    }

    // MARK: - Khối giao diện

    private func summaryBlock(count: Int, bytes: Int64, estimated: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(count) items selected")
                .font(.title2.bold())
            Text("Frees \(Fmt.size(bytes, estimated: estimated))")
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    /// Cảnh báo khi một nhóm trùng/giống bị chọn xóa hết (kể cả ảnh giữ), kèm nút giữ lại 1 ảnh mỗi nhóm.
    @ViewBuilder
    private var groupWarning: some View {
        let groupIds = model.fullySelectedGroupIds
        if !groupIds.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Label {
                    Text("\(groupIds.count) groups have every photo selected. Deleting would remove all copies.")
                        .font(.subheadline.weight(.semibold))
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
                Button {
                    keepOnePerGroup(groupIds)
                } label: {
                    Text("Keep one photo in each group")
                }
                .buttonStyle(.bordered)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
        }
    }

    @ViewBuilder
    private func quotaNotice(count: Int) -> some View {
        if let remaining = remainingToday, count > remaining {
            Label {
                Text("Free plan: \(remaining) left to delete today. You selected \(count).")
                    .font(.subheadline)
            } icon: {
                Image(systemName: "lock.fill").foregroundStyle(.secondary)
            }
        }
    }

    private func deleteBar(count: Int) -> some View {
        Button(role: .destructive) {
            Task { await tapDelete(count: count) }
        } label: {
            Text("Delete \(count) items").frame(maxWidth: .infinity, minHeight: 28)
        }
        .buttonStyle(.borderedProminent)
        .tint(.red)
        .controlSize(.large)
        .disabled(count == 0 || isDeleting)
        .accessibilityIdentifier("preview.delete")
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
    }

    // MARK: - Hành động

    private func tapDelete(count: Int) async {
        guard count > 0 else { return }
        // Giây đầu sau khi mở app chưa kiểm xong giao dịch: chờ để người đã mua không bị chặn nhầm.
        if !store.didCheckEntitlements { await store.refreshEntitlements() }
        if let remaining = remainingToday, count > remaining {
            if remaining == 0 { showPaywall = true } else { showQuotaChoice = true }
        } else {
            showConfirm = true
        }
    }

    /// Số ảnh còn được xóa hôm nay; nil = không giới hạn. Đọc `store.isUnlocked` trực tiếp để không phụ thuộc
    /// nhịp đồng bộ sang `quota.isUnlocked` (người đã mua không bị chặn nhầm).
    private var remainingToday: Int? {
        store.isUnlocked ? nil : quota.remainingToday
    }

    private func summary(of items: [CleanupItem]) -> SelectionSummary {
        var bytes: Int64 = 0
        var estimated = false
        for item in items {
            let size = model.sizeInfo(for: item.id)
            bytes += size.bytes
            if !size.isExact { estimated = true }
        }
        return SelectionSummary(count: items.count, bytes: bytes, isEstimated: estimated)
    }

    private func run(ids: [String]) {
        guard !ids.isEmpty, !isDeleting else { return }
        // Kiểm lại hạn mức ngay trước khi xóa (hộp thoại xác nhận có thể mở từ trước khi đổi trạng thái).
        if let remaining = remainingToday, ids.count > remaining {
            if remaining == 0 { showPaywall = true } else { showQuotaChoice = true }
            return
        }
        isDeleting = true
        Task {
            let outcome = await model.delete(ids: ids)
            isDeleting = false
            if outcome.deletedCount > 0 {
                quota.recordDeletion(count: outcome.deletedCount)
                // Lần xóa 1: thẻ đánh giá trên màn chúc mừng; lần xóa 2: mời ủng hộ (mỗi lời nhắc đúng một lần).
                switch prompts.recordSuccessfulDeletion() {
                case .review: askRating = true
                case .support: if StoreConfig.paymentsEnabled { showSupport = true }
                case nil: break
                }
            }
            // Hủy ở hộp thoại hệ thống: không ghi hạn mức, không báo. Lỗi: alert chung của RootView.
            // Mục bị lọc vì nay là ảnh yêu thích: phải nói cho người dùng biết, không thì nút xóa như không làm gì.
            let skipped = (outcome.cancelledByUser || outcome.errorMessage != nil) ? 0 : max(0, ids.count - outcome.deletedCount)
            if outcome.deletedCount > 0 || skipped > 0 {
                skippedCount = skipped
                report = outcome
            }
        }
    }

    /// `limit` mục dung lượng lớn nhất (giải phóng nhiều nhất khi chỉ được xóa một phần).
    private func largestFirst(_ items: [CleanupItem], limit: Int) -> [String] {
        items
            .sorted { model.sizeInfo(for: $0.id).bytes > model.sizeInfo(for: $1.id).bytes }
            .prefix(limit)
            .map(\.id)
    }

    /// Bỏ chọn ảnh giữ ở các nhóm bị chọn hết.
    private func keepOnePerGroup(_ groupIds: [String]) {
        let wanted = Set(groupIds)
        for section in model.sections where section.kind.isGrouped {
            for group in section.groups where wanted.contains(group.id) {
                if let keeper = group.items.first(where: { $0.isKeeper }) {
                    model.setSelected(keeper.id, false)
                }
            }
        }
    }

    /// Loại đầu tiên còn mục để dọn.
    private var nextKind: CleanupKind? {
        CleanupKind.allCases.first { model.summary(for: $0).itemCount > 0 }
    }

    /// Ghi chú riêng của lần xóa này (mục bị bỏ qua, mục còn chọn vì hết hạn mức).
    private var reportDetails: [String] {
        guard let report else { return [] }
        var parts: [String] = []
        if skippedCount > 0 {
            parts.append(String(localized: "Not deleted: \(skippedCount) (marked as favorite or no longer in the library).",
                                comment: "Số mục không xóa vì vừa được đánh dấu yêu thích hoặc không còn trong thư viện"))
        }
        if report.deletedCount > 0 {
            let stillSelected = model.selectedItems.count
            if let remaining = remainingToday, stillSelected > 0 {
                parts.append(String(localized: "Still selected: \(stillSelected). Free deletions left today: \(remaining).",
                                    comment: "Còn mục đang chọn sau khi xóa một phần"))
            }
        }
        return parts
    }
}
