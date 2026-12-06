import SwiftUI

/// Xem trước toàn bộ mục sẽ xóa. Chạm ảnh để bỏ chọn. Kiểm hạn mức ngày (DeletionQuota) trước khi gọi PhotoKit.
///
/// Hành vi hạn mức (bản miễn phí, `StoreConfig.freeDailyDeleteLimit` = 50 ảnh/ngày):
/// - Số chọn <= số còn lại hôm nay (hoặc đã mở khóa): hộp xác nhận rồi xóa tất cả.
/// - Số chọn > số còn lại và còn >= 1: hỏi "xóa N ảnh dung lượng lớn nhất" hoặc "mở khóa"; phần còn lại giữ nguyên trong lựa chọn.
/// - Còn 0: hiện thẳng PaywallView.
/// Chỉ ghi nhận vào hạn mức khi PhotoKit báo xóa thành công (không tính khi người dùng bấm Hủy ở hộp thoại hệ thống).
struct DeletePreviewView: View {
    @EnvironmentObject private var model: AppViewModel
    @EnvironmentObject private var store: StoreService
    @EnvironmentObject private var quota: DeletionQuota
    @Environment(\.dismiss) private var dismiss

    @State private var viewer: ViewerRequest?
    @State private var showConfirm = false
    @State private var showQuotaChoice = false
    @State private var showPaywall = false
    @State private var isDeleting = false
    @State private var report: DeletionOutcome?
    @ScaledMetric(relativeTo: .body) private var minCell: CGFloat = 96

    var body: some View {
        let items = model.selectedItems
        let selection = model.selection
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
        .confirmationDialog(
            Text("Delete \(selection.count) items?"),
            isPresented: $showConfirm,
            titleVisibility: .visible
        ) {
            Button(role: .destructive) {
                run(ids: items.map(\.id))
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
            if let remaining = quota.remainingToday, remaining > 0 {
                Button(role: .destructive) {
                    run(ids: largestFirst(items, limit: remaining))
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
            Text("You selected \(selection.count), but the free plan allows \(quota.remainingToday ?? 0) more today. The rest stay selected for tomorrow.")
        }
        .alert(
            Text("Done"),
            isPresented: Binding(get: { report != nil }, set: { if !$0 { report = nil } })
        ) {
            Button {
                report = nil
                if model.selected.isEmpty { dismiss() }
            } label: {
                Text("OK")
            }
        } message: {
            Text(reportMessage)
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
        if let remaining = quota.remainingToday, count > remaining {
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
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
    }

    // MARK: - Hành động

    private func tapDelete(count: Int) async {
        guard count > 0 else { return }
        // Giây đầu sau khi mở app chưa kiểm xong giao dịch: chờ để người đã mua không bị chặn nhầm.
        if !store.didCheckEntitlements { await store.refreshEntitlements() }
        if let remaining = quota.remainingToday, count > remaining {
            if remaining == 0 { showPaywall = true } else { showQuotaChoice = true }
        } else {
            showConfirm = true
        }
    }

    private func run(ids: [String]) {
        guard !ids.isEmpty, !isDeleting else { return }
        isDeleting = true
        Task {
            let outcome = await model.delete(ids: ids)
            isDeleting = false
            if outcome.deletedCount > 0 {
                quota.recordDeletion(count: outcome.deletedCount)
                report = outcome
            }
            // Hủy ở hộp thoại hệ thống: không ghi hạn mức, không báo. Lỗi: alert chung của RootView.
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

    private var reportMessage: String {
        guard let report else { return "" }
        let size = Fmt.size(report.freedBytes, estimated: report.freedBytesIsEstimated)
        let base = String(localized: "\(report.deletedCount) deleted. About \(size) will be freed once Recently Deleted is emptied.",
                          comment: "Kết quả xóa; %lld là số mục, %@ là dung lượng")
        let note = String(localized: "To get the space back now, open Photos, go to Albums > Recently Deleted and delete them there.",
                          comment: "Hướng dẫn dọn album Đã xóa gần đây")
        if let remaining = quota.remainingToday, !model.selected.isEmpty {
            let left = String(localized: "Still selected: \(model.selected.count). Free deletions left today: \(remaining).",
                              comment: "Còn mục đang chọn sau khi xóa một phần")
            return [base, note, left].joined(separator: "\n\n")
        }
        return [base, note].joined(separator: "\n\n")
    }
}
