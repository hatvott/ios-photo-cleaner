import Foundation
import Photos
import AVFoundation
import PhotoCleanerCore

/// Video ứng viên nén (đã đo dung lượng, có trên máy).
struct VideoCandidate: Identifiable, Sendable, Equatable {
    let id: String
    let duration: Double
    let bytes: Int64
}

struct CompressionResult: Sendable {
    let originalId: String
    let newId: String
    let originalBytes: Int64
    let newBytes: Int64
    var savedBytes: Int64 { max(0, originalBytes - newBytes) }
}

enum CompressionError: LocalizedError {
    case notLocal, exportFailed, invalidOutput, saveFailed, cancelled

    var errorDescription: String? {
        switch self {
        case .notLocal: return String(localized: "This video is not downloaded to this iPhone.", comment: "Lỗi nén: video chỉ có trên iCloud")
        case .exportFailed: return String(localized: "Compression failed. Your original video was not changed.", comment: "Lỗi nén video")
        case .invalidOutput: return String(localized: "The compressed video did not pass the check, so it was discarded. Your original is unchanged.", comment: "Bản nén không đạt kiểm tra")
        case .saveFailed: return String(localized: "Could not save the compressed video.", comment: "Lỗi lưu bản nén")
        case .cancelled: return String(localized: "Compression was cancelled. Your original video was not changed.", comment: "Người dùng hủy nén")
        }
    }
}

/// Nén video trên máy (ADR-001: AVAssetExportSession, HEVC). Luôn tạo bản mới trước; không bao giờ xóa gốc ở đây.
/// TODO(Mac/CI): chưa build, chưa đo tỷ lệ nén thật (mục tiêu ≥40%); hệ số ước tính trong CompressionPlanner là giả định.
final class CompressionService: @unchecked Sendable {
    private let library: PhotoLibraryService
    private let lock = NSLock()
    private var session: AVAssetExportSession?
    private var cancelled = false

    init(library: PhotoLibraryService) { self.library = library }

    /// Video dài nhất lên đầu, tối đa `limit`; chỉ lấy video đủ lớn và có trên máy.
    func loadCandidates(limit: Int = 40) async -> [VideoCandidate] {
        let opts = PHFetchOptions()
        opts.sortDescriptors = [NSSortDescriptor(key: "duration", ascending: false)]
        let fetched = PHAsset.fetchAssets(with: .video, options: opts)
        var ids: [(String, Double)] = []
        fetched.enumerateObjects { a, i, stop in
            ids.append((a.localIdentifier, a.duration))
            if i >= limit * 3 { stop.pointee = true }
        }
        var out: [VideoCandidate] = []
        for (id, duration) in ids {
            if Task.isCancelled { break }
            guard let bytes = await library.videoFileSize(localIdentifier: id) else { continue }
            let c = CompressionCandidate(id: id, kind: .video, byteSize: bytes, isLocal: true)
            if CompressionPlanner.isEligible(c) { out.append(VideoCandidate(id: id, duration: duration, bytes: bytes)) }
        }
        let plan = CompressionPlanner.plan(out.map { CompressionCandidate(id: $0.id, kind: .video, byteSize: $0.bytes, isLocal: true) })
        let order = Dictionary(uniqueKeysWithValues: plan.enumerated().map { ($1.id, $0) })
        return out.sorted { (order[$0.id] ?? 0) < (order[$1.id] ?? 0) }.prefix(limit).map { $0 }
    }

    func cancel() {
        lock.lock(); cancelled = true; let s = session; lock.unlock()
        s?.cancelExport()
    }

    /// Nén, kiểm bản mới (thời lượng ±0,5 giây, nhỏ hơn gốc), rồi lưu vào thư viện (giữ ngày chụp, vị trí).
    func compress(_ video: VideoCandidate, progress: @escaping @Sendable (Double) -> Void) async throws -> CompressionResult {
        lock.lock(); cancelled = false; lock.unlock()
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [video.id], options: nil).firstObject else {
            throw CompressionError.notLocal
        }
        let avAsset = try await loadAVAsset(asset)
        let outURL = FileManager.default.temporaryDirectory.appendingPathComponent("picgon-\(UUID().uuidString).mov")
        defer { try? FileManager.default.removeItem(at: outURL) }
        try await export(avAsset, to: outURL, progress: progress)

        let newBytes = Int64((try? outURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        let newDuration = (try? await AVURLAsset(url: outURL).load(.duration).seconds) ?? 0
        guard CompressionPlanner.isValidOutput(originalDuration: video.duration, newDuration: newDuration,
                                               originalBytes: video.bytes, newBytes: newBytes) else {
            throw CompressionError.invalidOutput
        }
        let newId = try await save(outURL, like: asset)
        return CompressionResult(originalId: video.id, newId: newId, originalBytes: video.bytes, newBytes: newBytes)
    }

    // MARK: - Chi tiết

    private func loadAVAsset(_ asset: PHAsset) async throws -> AVAsset {
        let options = PHVideoRequestOptions()
        options.isNetworkAccessAllowed = false
        options.version = .original
        options.deliveryMode = .highQualityFormat
        return try await withCheckedThrowingContinuation { (c: CheckedContinuation<AVAsset, Error>) in
            PHImageManager.default().requestAVAsset(forVideo: asset, options: options) { avAsset, _, _ in
                if let avAsset { c.resume(returning: avAsset) } else { c.resume(throwing: CompressionError.notLocal) }
            }
        }
    }

    private func export(_ asset: AVAsset, to url: URL, progress: @escaping @Sendable (Double) -> Void) async throws {
        let preset = AVAssetExportPresetHEVC1920x1080
        guard let s = AVAssetExportSession(asset: asset, presetName: preset) else { throw CompressionError.exportFailed }
        s.outputURL = url
        s.outputFileType = .mov
        s.shouldOptimizeForNetworkUse = false
        lock.lock(); session = s; let wasCancelled = cancelled; lock.unlock()
        if wasCancelled { throw CompressionError.cancelled }
        let ticker = Task {
            while !Task.isCancelled {
                progress(Double(s.progress))
                try? await Task.sleep(nanoseconds: 300_000_000)
            }
        }
        defer { ticker.cancel(); lock.lock(); session = nil; lock.unlock() }
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            s.exportAsynchronously { c.resume() }
        }
        switch s.status {
        case .completed: progress(1)
        case .cancelled: throw CompressionError.cancelled
        default: throw CompressionError.exportFailed
        }
    }

    private func save(_ url: URL, like original: PHAsset) async throws -> String {
        var placeholderId: String?
        do {
            try await PHPhotoLibrary.shared().performChanges {
                let req = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
                req?.creationDate = original.creationDate
                req?.location = original.location
                placeholderId = req?.placeholderForCreatedAsset?.localIdentifier
            }
        } catch { throw CompressionError.saveFailed }
        guard let id = placeholderId else { throw CompressionError.saveFailed }
        return id
    }
}
