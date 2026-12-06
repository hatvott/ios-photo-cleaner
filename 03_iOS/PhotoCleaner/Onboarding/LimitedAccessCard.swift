import SwiftUI
import UIKit

/// Thẻ giải thích quyền "Chọn ảnh" (Limited) và nút chọn thêm ảnh. Hiện ở đầu Dashboard khi quyền là Limited.
struct LimitedAccessCard: View {
    @EnvironmentObject private var model: AppViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label {
                Text("Limited photo access").font(.headline)
            } icon: {
                Image(systemName: "photo.badge.exclamationmark").foregroundStyle(.orange)
            }
            if let count = model.coverage.limitedGrantedCount {
                Text("You allowed \(count) items. Results only include those, so duplicates of photos you did not allow cannot be found.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            HStack {
                Button {
                    model.presentLimitedPicker()
                } label: {
                    Text("Select more photos")
                }
                .buttonStyle(.bordered)
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Text("Allow full access")
                }
                .buttonStyle(.bordered)
            }
            .font(.subheadline)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .contain)
    }
}
