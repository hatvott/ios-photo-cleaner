import SwiftUI

/// Một yêu cầu mở ảnh lớn: danh sách id để vuốt qua lại và ảnh bắt đầu.
struct ViewerRequest: Identifiable {
    let id = UUID()
    let ids: [String]
    let start: String
}

/// Danh sách một loại. Nhóm trùng/giống: mỗi nhóm một thẻ có lưới ảnh. Loại khác: một lưới phẳng.
struct CategoryView: View {
    @EnvironmentObject private var model: AppViewModel
    let kind: CleanupKind
    @EnvironmentObject private var store: StoreService
    @State private var viewer: ViewerRequest?
    @State private var showPaywall = false
    @ScaledMetric(relativeTo: .body) private var minCell: CGFloat = 104

    private var columns: [GridItem] { [GridItem(.adaptive(minimum: minCell), spacing: 8, alignment: .top)] }

    var body: some View {
        let section = model.section(kind)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16, pinnedViews: []) {
                Text(kind.explanation)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal)
                if section?.groups.isEmpty == false, !model.hasSuggestions(in: kind) {
                    Text("Nothing is suggested automatically here. Use Select all to pick items yourself.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal)
                }
                if section?.groups.contains(where: { $0.items.contains(where: { $0.isBorderline }) }) == true {
                    Label("Review means a close call: the app is not sure, so it did not tick it. Take a look before deleting.", systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                        .padding(.horizontal)
                }
                if !model.swipeCandidates(for: kind).isEmpty {
                    NavigationLink(value: AppRoute.swipe(kind)) {
                        Label("Swipe to review", systemImage: "hand.draw")
                            .frame(maxWidth: .infinity, minHeight: 28)
                    }
                    .buttonStyle(.bordered)
                    .padding(.horizontal)
                    .accessibilityIdentifier("category.swipe")
                }
                if let section, !section.groups.isEmpty {
                    if kind.isGrouped {
                        ForEach(Array(section.groups.enumerated()), id: \.element.id) { index, group in
                            GroupCard(group: group, number: index + 1) { id in open(id, in: group.items.map(\.id)) }
                        }
                    } else if let group = section.groups.first {
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(group.items) { item in
                                AssetCell(item: item) { open(item.id, in: group.items.map(\.id)) }
                            }
                        }
                        .padding(.horizontal)
                    }
                } else {
                    Text("Nothing to clean here.")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 40)
                }
            }
            .padding(.vertical)
        }
        // Nền nhóm để thẻ secondarySystemGroupedBackground nổi lên ở giao diện sáng.
        .background(Color(.systemGroupedBackground))
        .navigationTitle(kind.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) { selectionMenu }
        }
        .safeAreaInset(edge: .bottom) { SelectionBar(kind: kind) }
        .sheet(isPresented: $showPaywall) { PaywallView() }
        .fullScreenCover(item: $viewer) { request in
            // Video mở thẳng trình phát; ảnh vào màn xem lớn vuốt qua lại.
            if model.item(id: request.start)?.isVideo == true {
                VideoPlayerScreen(id: request.start)
            } else {
                PhotoViewerView(request: request)
            }
        }
    }

    private func open(_ id: String, in ids: [String]) {
        viewer = ViewerRequest(ids: ids, start: id)
    }

    // MARK: - Chọn

    /// Chọn hàng loạt một chạm là tính năng Premium; chọn gợi ý và chọn tay vẫn miễn phí.
    private func bulkSelect() {
        if store.isUnlocked || !store.didCheckEntitlements {
            model.select(.allExceptKeepers, in: kind)
        } else {
            showPaywall = true
        }
    }

    private var selectionMenu: some View {
        Menu {
            Button {
                model.select(.suggested, in: kind)
            } label: {
                Label("Select suggested", systemImage: "checkmark.circle")
            }
            .disabled(!model.hasSuggestions(in: kind))
            if kind.isGrouped {
                Button {
                    bulkSelect()
                } label: {
                    Label("Select all except Keep", systemImage: "checkmark.circle.badge.xmark")
                }
            } else {
                Button {
                    bulkSelect()
                } label: {
                    Label("Select all", systemImage: "checkmark.circle.fill")
                }
            }
            Button(role: .destructive) {
                model.deselectAll(in: kind)
            } label: {
                Label("Deselect all", systemImage: "circle")
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .accessibilityLabel(Text("Selection options"))
    }
}

/// Thanh đáy: số mục đang chọn của một loại và nút sang màn xem lại (dùng ở danh sách và chế độ vuốt).
struct SelectionBar: View {
    @EnvironmentObject private var model: AppViewModel
    let kind: CleanupKind

    var body: some View {
        let summary = model.summary(for: kind)
        if summary.selectedCount > 0 {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(summary.selectedCount) selected")
                        .font(.headline)
                    Text("Frees \(Fmt.size(summary.selectedBytes, estimated: summary.selectedIsEstimated))")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                NavigationLink(value: AppRoute.preview) {
                    Text("Review")
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
            .background(.bar)
        }
    }
}

/// Thẻ một nhóm trùng/giống: tiêu đề, dung lượng giải phóng, lưới ảnh.
private struct GroupCard: View {
    @EnvironmentObject private var model: AppViewModel
    let group: CleanupGroup
    let number: Int
    let onZoom: (String) -> Void
    @ScaledMetric(relativeTo: .body) private var minCell: CGFloat = 104

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Group \(number)")
                    .font(.headline)
                Text("\(group.items.count) photos")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(Fmt.size(group.reclaimableBytes, estimated: group.reclaimableIsEstimated))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            LazyVGrid(columns: [GridItem(.adaptive(minimum: minCell), spacing: 8, alignment: .top)], spacing: 8) {
                ForEach(group.items) { item in
                    AssetCell(item: item, groupId: group.id) { onZoom(item.id) }
                }
            }
        }
        .padding(12)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal)
    }
}
