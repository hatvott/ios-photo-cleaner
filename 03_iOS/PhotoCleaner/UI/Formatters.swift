import Foundation
import SwiftUI
import PhotoCleanerCore

/// Định dạng dung lượng và ngày theo locale của máy.
enum Fmt {
    /// "1,2 GB". Dùng hệ thập phân như màn Cài đặt iOS (countStyle .file).
    static func bytes(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: max(0, value), countStyle: .file)
    }

    /// Dung lượng kèm nhãn "Khoảng" khi là số ước tính (chưa đo đúng).
    static func size(_ value: Int64, estimated: Bool) -> String {
        let text = bytes(value)
        return estimated
            ? String(localized: "About \(text)", comment: "Dung lượng ước tính; %@ là số đã định dạng, vd 1,2 GB")
            : text
    }

    /// Mốc ngưỡng theo MiB (25, 50...) hiển thị là "50 MB".
    static func mebibytes(_ mb: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(mb) * 1_048_576, countStyle: .binary)
    }

    static func date(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .omitted)
    }

    static func dateTime(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .shortened)
    }

    static func duration(_ seconds: Double) -> String {
        let total = Int(seconds.rounded())
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    static func number(_ value: Double, fractionDigits: Int) -> String {
        value.formatted(.number.precision(.fractionLength(fractionDigits)))
    }
}

extension CleanupKind {
    /// SF Symbol cho thẻ loại (có từ iOS 14-15).
    var symbol: String {
        switch self {
        case .duplicate: return "square.on.square"
        case .similar: return "photo.on.rectangle"
        case .blurry: return "eye.slash"
        case .screenshot: return "camera.viewfinder"
        case .oldScreenshot: return "clock.arrow.circlepath"
        case .largeVideo: return "video"
        }
    }

    /// Màu theo bản Android; ảnh chụp màn hình cũ không có bên Android.
    var tint: Color {
        switch self {
        case .duplicate: return Theme.primary
        case .similar: return Color(hex: 0x00BCD4)
        case .blurry: return Color(hex: 0x8B5CF6)
        case .screenshot: return Color(hex: 0xF5A623)
        case .oldScreenshot: return Color(hex: 0xA97142)
        case .largeVideo: return Color(hex: 0xE2549A)
        }
    }

    /// Mô tả ngắn một dòng cho đầu màn hình loại.
    var explanation: String {
        switch self {
        case .duplicate:
            return String(localized: "Photos that look the same. The best one in each group is marked Keep.",
                          comment: "Giải thích loại ảnh trùng")
        case .similar:
            return String(localized: "Photos taken close together that look alike. Nothing is selected for you, so pick what to remove.",
                          comment: "Giải thích loại ảnh giống nhau")
        case .blurry:
            return String(localized: "Photos that look out of focus. Check each one before you delete.",
                          comment: "Giải thích loại ảnh mờ")
        case .screenshot:
            return String(localized: "Recent screenshots. Nothing is selected for you.",
                          comment: "Giải thích loại ảnh chụp màn hình")
        case .oldScreenshot:
            return String(localized: "Screenshots older than the age you set in Settings.",
                          comment: "Giải thích loại ảnh chụp màn hình cũ")
        case .largeVideo:
            return String(localized: "Videos above the size you set in Settings. Nothing is selected for you.",
                          comment: "Giải thích loại video lớn")
        }
    }
}

extension KeeperReason {
    /// Lý do ngắn gọn vì sao ảnh được đề nghị giữ.
    var shortText: String {
        switch self {
        case .favorite: return String(localized: "Favorite", comment: "Lý do giữ: ảnh yêu thích")
        case .resolution: return String(localized: "Highest resolution", comment: "Lý do giữ: độ phân giải cao nhất")
        case .sharpness: return String(localized: "Sharpest", comment: "Lý do giữ: nét nhất")
        case .newer: return String(localized: "Newer", comment: "Lý do giữ: mới hơn")
        case .fileSize: return String(localized: "Larger file", comment: "Lý do giữ: dung lượng lớn hơn")
        case .eyesOpen: return String(localized: "Eyes open", comment: "Lý do giữ: mắt mở")
        case .betterShot: return String(localized: "Best shot", comment: "Lý do giữ: ảnh đẹp hơn theo chất lượng")
        case .tieBreak: return String(localized: "Best match", comment: "Lý do giữ: không có tiêu chí nổi bật")
        }
    }
}

extension CleanupItem {
    var isVideo: Bool { kind == .largeVideo }

    /// Giải thích đầy đủ cho màn xem ảnh lớn (dựng từ `reason`/`score`, dịch theo ngôn ngữ máy).
    var note: String {
        switch reason {
        case .keeper:
            if let keeperReason {
                return String(localized: "Suggested to keep: \(keeperReason.shortText)",
                              comment: "Ghi chú ảnh giữ; %@ là lý do ngắn, vd Nét nhất")
            }
            return String(localized: "Suggested to keep", comment: "Ghi chú ảnh nên giữ")
        case .keeperElsewhere:
            return String(localized: "This is the photo to keep in another group.",
                          comment: "Ghi chú: là ảnh giữ của nhóm trùng/giống khác")
        case .favorite:
            return String(localized: "Favorite photo, never selected automatically.",
                          comment: "Ghi chú: ảnh yêu thích không tự chọn")
        case .rotatedMatch:
            return String(localized: "Same picture in a different orientation. Take a closer look.",
                          comment: "Ghi chú: khớp nhờ xoay")
        case .croppedMatch:
            return String(localized: "Looks like a cropped copy of another photo. Take a closer look.",
                          comment: "Ghi chú: khớp nhờ viền cắt")
        case .estimatedSize:
            return String(localized: "The file size is only an estimate. Take a closer look.",
                          comment: "Ghi chú: dung lượng ước tính")
        case .nearThreshold:
            return String(localized: "\(scoreText) (close to the limit, take a closer look)",
                          comment: "Ghi chú sát ngưỡng; %@ là mô tả điểm")
        case .autoSelectOff, .confident:
            return scoreText
        }
    }

    /// Mô tả điểm theo loại: khoảng cách, độ nét, tuổi ảnh chụp màn hình, dung lượng video.
    private var scoreText: String {
        guard let score else { return kind.title }
        switch kind {
        case .duplicate, .similar:
            let value = Fmt.number(score, fractionDigits: 2)
            return String(localized: "Difference \(value)", comment: "Khoảng cách giữa hai ảnh; %@ là số")
        case .blurry:
            let value = Fmt.number(score, fractionDigits: 0)
            return String(localized: "Sharpness score \(value)", comment: "Điểm độ nét; %@ là số")
        case .screenshot, .oldScreenshot:
            let days = Int(score.rounded())
            return String(localized: "Taken \(days) days ago", comment: "Tuổi ảnh chụp màn hình; %lld là số ngày")
        case .largeVideo:
            let size = Fmt.bytes(Int64(score))
            if let duration, duration > 0 {
                let time = Fmt.duration(duration)
                return String(localized: "\(size), \(time)", comment: "Video: dung lượng và thời lượng")
            }
            return size
        }
    }

    /// Mô tả cho VoiceOver: loại, ngày, dung lượng, trạng thái giữ/xem kỹ.
    func accessibilityDescription(size: SizeInfo) -> String {
        var parts: [String] = []
        parts.append(isVideo ? String(localized: "Video", comment: "VoiceOver: loại là video")
                             : String(localized: "Photo", comment: "VoiceOver: loại là ảnh"))
        if let creationDate { parts.append(Fmt.date(creationDate)) }
        parts.append(Fmt.size(size.bytes, estimated: !size.isExact))
        if isKeeper { parts.append(String(localized: "Suggested to keep", comment: "Ghi chú ảnh nên giữ")) }
        if isFavorite { parts.append(String(localized: "Favorite", comment: "Lý do giữ: ảnh yêu thích")) }
        if isBorderline { parts.append(String(localized: "Needs a closer look", comment: "VoiceOver: ảnh cần xem kỹ")) }
        return parts.joined(separator: ", ")
    }
}
