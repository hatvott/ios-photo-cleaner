import SwiftUI
import UIKit

/// Ô thumbnail nhỏ, nạp bất đồng bộ từ PhotoKit (không dùng mạng).
struct AssetThumbnailView: View {
    let id: String
    let library: PhotoLibraryService
    var side: CGFloat = 64
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Color.secondary.opacity(0.2)
            }
        }
        .frame(width: side, height: side)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .task(id: id) {
            image = await library.loadDisplayImage(localIdentifier: id, side: side * 3)
        }
    }
}

/// Tổng quan kết quả theo loại + nút sang màn xem trước xóa.
struct ResultsView: View {
    @ObservedObject var model: AppViewModel

    var body: some View {
        List {
            if model.authState == .limited {
                Text("Quyền ảnh đang ở mức giới hạn, kết quả chỉ gồm ảnh bạn đã cho phép.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if let result = model.result {
                Section("Kết quả") {
                    ForEach(result.sections) { section in
                        NavigationLink {
                            GroupListView(model: model, section: section)
                        } label: {
                            HStack {
                                Text(section.kind.title)
                                Spacer()
                                Text(summary(section))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .disabled(section.groups.isEmpty)
                    }
                }
                Section {
                    NavigationLink {
                        DeletePreviewView(model: model)
                    } label: {
                        Text("Xem trước và xóa (\(model.selected.count) ảnh đã chọn)")
                            .bold()
                    }
                    .disabled(model.selected.isEmpty)
                } footer: {
                    Text("Ảnh ở vùng biên ngưỡng không được tự chọn. Ảnh xóa nằm trong Đã xóa gần đây 30 ngày.")
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Quét lại") {
                    model.result = nil
                    model.progress = ScanProgress()
                }
            }
        }
    }

    private func summary(_ section: CleanupSection) -> String {
        switch section.kind {
        case .duplicate, .similar: return "\(section.groups.count) nhóm"
        case .blurry, .screenshot: return "\(section.itemCount) ảnh"
        }
    }
}

/// Danh sách nhóm của một loại.
struct GroupListView: View {
    @ObservedObject var model: AppViewModel
    let section: CleanupSection

    var body: some View {
        List(section.groups) { group in
            NavigationLink {
                GroupDetailView(model: model, group: group)
            } label: {
                HStack(spacing: 6) {
                    ForEach(group.items.prefix(3)) { item in
                        AssetThumbnailView(id: item.id, library: model.library, side: 56)
                    }
                    Spacer()
                    Text("\(group.items.count) ảnh")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle(section.kind.title)
    }
}

/// Chi tiết một nhóm: tick/bỏ tick từng ảnh.
struct GroupDetailView: View {
    @ObservedObject var model: AppViewModel
    let group: CleanupGroup

    var body: some View {
        List(group.items) { item in
            HStack(spacing: 12) {
                AssetThumbnailView(id: item.id, library: model.library, side: 72)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.note)
                    if item.isBorderline {
                        Text("Gần ngưỡng, hãy xem kỹ trước khi chọn")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                }
                Spacer()
                Toggle("Chọn xóa", isOn: model.binding(for: item.id))
                    .labelsHidden()
            }
        }
        .navigationTitle("Chọn ảnh xóa")
    }
}
