import SwiftUI
import Photos
import PhotoCleanerCore

/// Màn Nén video (BRD-1, US-1..3). Xem ước tính miễn phí; nén và xóa gốc là Premium.
/// TODO(Mac/CI): chưa build; thêm bản dịch vi vào Localizable.xcstrings.
struct CompressionView: View {
    @EnvironmentObject private var model: AppViewModel
    @EnvironmentObject private var store: StoreService
    @State private var items: [VideoCandidate] = []
    @State private var photos: [PhotoCandidate] = []
    @State private var photoService = PhotoCompressionService()
    @State private var loading = true
    @State private var showPaywall = false
    @State private var working: String?
    @State private var progress: Double = 0
    @State private var pending: CompressionResult?
    @State private var errorText: String?
    @State private var service: CompressionService?

    private var estimates: [String: CompressionEstimate] {
        Dictionary(uniqueKeysWithValues: items.map {
            ($0.id, CompressionPlanner.estimate(.init(id: $0.id, kind: .video, byteSize: $0.bytes, isLocal: true)))
        })
    }

    var body: some View {
        List {
            Section {
                if loading {
                    ProgressView()
                } else if items.isEmpty {
                    Text("No large videos to compress.")
                } else {
                    Text("About \(Fmt.bytes(CompressionPlanner.totalSaved(Array(estimates.values)))) can be freed. Estimates are approximate.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            ForEach(items) { v in
                let est = estimates[v.id]
                HStack(spacing: 12) {
                    AssetThumbnailView(id: v.id, library: model.library).frame(width: 56, height: 56).cornerRadius(8)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Fmt.duration(v.duration)).font(.headline)
                        Text("\(Fmt.bytes(v.bytes)) → about \(Fmt.bytes(est?.estimatedBytes ?? 0))")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if working == v.id {
                        ProgressView(value: progress).frame(width: 60)
                        Button("Cancel") { service?.cancel() }
                    } else {
                        Button("Compress") { start(v) }
                            .buttonStyle(.bordered)
                            .disabled(working != nil)
                            .accessibilityIdentifier("compress.start")
                    }
                }
            }
            if !photos.isEmpty {
                Section("Large photos") {
                    ForEach(photos) { ph in
                        HStack(spacing: 12) {
                            AssetThumbnailView(id: ph.id, library: model.library).frame(width: 56, height: 56).cornerRadius(8)
                            Text("\(Fmt.bytes(ph.bytes)) → about \(Fmt.bytes(CompressionPlanner.estimate(.init(id: ph.id, kind: .photo, byteSize: ph.bytes, isLocal: true)).estimatedBytes))")
                                .font(.footnote).foregroundStyle(.secondary)
                            Spacer()
                            Button("Compress") { startPhoto(ph) }
                                .buttonStyle(.bordered)
                                .disabled(working != nil)
                        }
                    }
                }
            }
        }
        .navigationTitle("Compress")
        .task { await load() }
        .sheet(isPresented: $showPaywall) { PaywallView() }
        .alert("Delete the original?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } })) {
            Button("Delete original, free \(Fmt.bytes(pending?.savedBytes ?? 0))", role: .destructive) { deleteOriginal() }
            Button("Keep both", role: .cancel) { pending = nil }
        } message: {
            Text("The compressed copy is saved. The original goes to Recently Deleted and can be restored for 30 days.")
        }
        .alert("Compress", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(errorText ?? "") }
    }

    private func load() async {
        let svc = CompressionService(library: model.library)
        service = svc
        items = await svc.loadCandidates()
        loading = false
        photos = await photoService.loadCandidates()
    }

    private func start(_ v: VideoCandidate) {
        guard store.isUnlocked else { showPaywall = true; return }
        guard let service else { return }
        working = v.id; progress = 0
        Task {
            do {
                let r = try await service.compress(v) { p in Task { @MainActor in progress = p } }
                pending = r
            } catch {
                errorText = error.localizedDescription
            }
            working = nil
        }
    }

    private func startPhoto(_ p: PhotoCandidate) {
        guard store.isUnlocked else { showPaywall = true; return }
        working = p.id
        Task {
            do { pending = try await photoService.compress(p) } catch { errorText = error.localizedDescription }
            working = nil
        }
    }

    private func deleteOriginal() {
        guard let r = pending else { return }
        pending = nil
        Task {
            do {
                // nil = người dùng hủy ở hộp thoại hệ thống; chỉ bỏ khỏi danh sách khi đã xóa thật.
                if let deleted = try await model.library.deleteAssets(localIdentifiers: [r.originalId]), deleted.contains(r.originalId) {
                    model.recordExternalDeletion(bytes: r.originalBytes)
                    items.removeAll { $0.id == r.originalId }
                    photos.removeAll { $0.id == r.originalId }
                }
            } catch { errorText = error.localizedDescription }
        }
    }
}
