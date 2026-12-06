import SwiftUI

/// Xem trước toàn bộ ảnh sẽ xóa. Chạm vào ảnh để bỏ chọn. Xóa qua PHAssetChangeRequest.deleteAssets
/// (hệ thống tự hiện hộp thoại xác nhận riêng).
struct DeletePreviewView: View {
    @ObservedObject var model: AppViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var showConfirm = false
    @State private var isDeleting = false

    private let columns = [GridItem(.adaptive(minimum: 90), spacing: 6)]

    private var selectedIds: [String] {
        // Giữ thứ tự theo kết quả để lưới ổn định.
        guard let result = model.result else { return [] }
        var seen = Set<String>()
        var ids: [String] = []
        for section in result.sections {
            for group in section.groups {
                for item in group.items where model.selected.contains(item.id) && !seen.contains(item.id) {
                    seen.insert(item.id)
                    ids.append(item.id)
                }
            }
        }
        return ids
    }

    var body: some View {
        let ids = selectedIds
        VStack(spacing: 0) {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 6) {
                    ForEach(ids, id: \.self) { id in
                        AssetThumbnailView(id: id, library: model.library, side: 90)
                            .overlay(alignment: .topTrailing) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.white, .red)
                                    .padding(4)
                            }
                            .onTapGesture { model.selected.remove(id) }
                    }
                }
                .padding(8)
            }
            Divider()
            VStack(spacing: 8) {
                Text("Chạm vào ảnh để bỏ chọn.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button(role: .destructive) {
                    showConfirm = true
                } label: {
                    Text("Xóa \(ids.count) ảnh").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .disabled(ids.isEmpty || isDeleting)
            }
            .padding()
        }
        .navigationTitle("Xem trước xóa")
        .confirmationDialog(
            "Xóa \(ids.count) ảnh?",
            isPresented: $showConfirm,
            titleVisibility: .visible
        ) {
            Button("Xóa", role: .destructive) {
                isDeleting = true
                Task {
                    let done = await model.deleteSelected()
                    isDeleting = false
                    if done { dismiss() }
                }
            }
            Button("Hủy", role: .cancel) {}
        } message: {
            Text("Ảnh được chuyển vào Đã xóa gần đây và giữ 30 ngày.")
        }
    }
}
