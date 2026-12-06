import Foundation

/// Tinh chỉnh dung lượng ảnh từ ước tính (theo pixel) thành số đúng, lười và có thể hủy.
/// Đọc byte của tệp qua PHAssetResourceManager nên chậm: chỉ chạy cho ảnh có trong kết quả, theo thứ tự ưu tiên người gọi đưa.
/// Kết quả được ghi vào chỉ mục nên lần sau không phải đọc lại.
final class SizeRefiner: @unchecked Sendable {
    private let library: PhotoLibraryService
    private let store: IndexStore

    init(library: PhotoLibraryService, store: IndexStore) {
        self.library = library
        self.store = store
    }

    /// `ids` theo thứ tự ưu tiên. Gọi `onBatch` sau mỗi lô đã ghi. Dừng khi Task bị hủy.
    func refine(
        ids: [String], batchSize: Int = 8, maxConcurrent: Int = 2,
        onBatch: @Sendable ([SizeRecord]) async -> Void
    ) async {
        var index = 0
        while index < ids.count {
            if Task.isCancelled { return }
            let batch = Array(ids[index..<min(ids.count, index + batchSize)])
            index += batch.count
            let records = await measure(batch, maxConcurrent: maxConcurrent)
            if records.isEmpty { continue }
            try? store.saveSizes(records)
            await onBatch(records)
        }
    }

    private func measure(_ ids: [String], maxConcurrent: Int) async -> [SizeRecord] {
        await withTaskGroup(of: SizeRecord?.self) { group -> [SizeRecord] in
            var iterator = ids.makeIterator()
            var started = 0
            while started < max(1, maxConcurrent), let id = iterator.next() {
                group.addTask { await self.measureOne(id) }
                started += 1
            }
            var out: [SizeRecord] = []
            while let record = await group.next() {
                if let record { out.append(record) }
                if Task.isCancelled { continue }
                if let id = iterator.next() { group.addTask { await self.measureOne(id) } }
            }
            return out
        }
    }

    private func measureOne(_ id: String) async -> SizeRecord? {
        guard let bytes = await library.imageFileSize(localIdentifier: id) else { return nil }
        return SizeRecord(id: id, bytes: bytes, isExact: true)
    }
}
