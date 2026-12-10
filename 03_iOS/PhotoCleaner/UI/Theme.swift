import SwiftUI
import UIKit

/// Màu theo bản Android (presentation/theme/Color.kt, Theme.kt).
enum Theme {
    static let primary = Color(hex: 0x2E6FF2)
    static let success = Color(hex: 0x1DB954)
    static let gold = Color(hex: 0xFFD25E)

    static let background = Color(light: 0xF7F9FC, dark: 0x0F1318)
    static let surface = Color(light: 0xFFFFFF, dark: 0x1A212B)
    static let line = Color(light: 0xE4E9F1, dark: 0x2A3340)
    /// Chữ xanh lá trên nền xanh nhạt: đậm hơn ở giao diện sáng để đọc được.
    static let successText = Color(light: 0x0E7A34, dark: 0x2BD468)

    static let heroGradient = LinearGradient(
        stops: [
            .init(color: Color(hex: 0x4F9BF5), location: 0),
            .init(color: primary, location: 0.55),
            .init(color: Color(hex: 0x2949AC), location: 1)
        ],
        startPoint: .top, endPoint: .bottom
    )
}

extension Color {
    init(hex: UInt32) {
        self.init(uiColor: UIColor(hex: hex))
    }

    /// Màu đổi theo giao diện sáng/tối.
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}
