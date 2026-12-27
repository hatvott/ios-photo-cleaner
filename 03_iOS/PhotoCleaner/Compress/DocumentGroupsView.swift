import SwiftUI
import PhotoCleanerCore

/// Màn "Documents & chat" (BRD-1, US-5): gợi ý nhóm, xem miễn phí, xóa theo nhóm là Premium, luôn qua hộp thoại xác nhận của hệ thống.
struct DocumentGroupsView: View {
    @EnvironmentObject private var model: AppViewModel
    @EnvironmentObject private var store: StoreService
    @State private var hits: [DocumentHit] = []
    @State private var scanning = false
    @State private var scanned = false
    @State private var progress = 0.0
    @State private var selected: Set<String> = []
    @State private var showPaywall = false
    @State private var errorText: String?
    @State private var scanTask: Task<Void, Never>?

    private func title(_ c: DocumentCategory) -> String {
        switch c {
        case .document: return String(localized: "Documents", comment: "Nhóm ảnh tài liệu")
        case .receipt: return String(localized: "Receipts", comment: "Nhóm ảnh hóa đơn")
        case .chat: return String(localized: "Chat photos", comment: "Nhóm ảnh nhận qua chat")
        }
    }

    var body: some View {
        List {
            Section {
                Text("Suggestions only. Nothing is deleted until you confirm. Photos are analyzed on this iPhone.")
                    .font(.footnote).foregroundStyle(.secondary)
                if scanning {
                    ProgressView(value: progress)
                    Button("Cancel") { scanTask?.cancel() }
                } else {
                    Button(scanned ? "Scan again" : "Find documents and chat photos") { start() }
                        .accessibilityIdentifier("docs.scan")
                }
            }
            ForEach(DocumentCategory.allCases, id: \.self) { cat in
                let group = hits.filter { $0.category == cat }
                if !group.isEmpty {
                    Section("\(title(cat)) (\(group.count))") {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 4), spacing: 4) {
                            ForEach(group) { h in
                                AssetThumbnailView(id: h.id, library: model.library)
                                    .overlay(alignment: .topTrailing) {
                                        Image(systemName: selected.contains(h.id) ? "checkmark.circle.fill" : "circle")
                                            .padding(4).foregroundStyle(.white, .blue)
                                    }
                                    .onTapGesture { toggle(h.id) }
                                    .accessibilityAddTraits(.isButton)
                            }
                        }
                        Button("Select all") { selected.formUnion(group.map(\.id)) }
                    }
                }
            }
            if scanned && hits.isEmpty && !scanning {
                Text("Nothing found.")
            }
            if !selected.isEmpty {
                Section {
                    Button(role: .destructive) { deleteSelected() } label: {
                        Text("Delete \(selected.count) selected")
                    }
                    .accessibilityIdentifier("docs.delete")
                }
            }
        }
        .navigationTitle("Documents & chat")
        .sheet(isPresented: $showPaywall) { PaywallView() }
        .alert("Delete", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(errorText ?? "") }
        .onDisappear { scanTask?.cancel() }
    }

    private func toggle(_ id: String) {
        if selected.contains(id) { selected.remove(id) } else { selected.insert(id) }
    }

    private func start() {
        scanning = true; progress = 0; selected = []
        let svc = DocumentScanService(library: model.library)
        scanTask = Task {
            let r = await svc.scan { p in Task { @MainActor in progress = p } }
            hits = r.sorted { $0.id < $1.id }
            scanning = false; scanned = true
        }
    }

    private func deleteSelected() {
        guard store.isUnlocked else { showPaywall = true; return }
        let ids = Array(selected)
        Task {
            do {
                // nil = người dùng hủy ở hộp thoại hệ thống: giữ nguyên danh sách.
                if let deleted = try await model.library.deleteAssets(localIdentifiers: ids) {
                    hits.removeAll { deleted.contains($0.id) }
                    selected.subtract(deleted)
                }
            } catch { errorText = error.localizedDescription }
        }
    }
}
