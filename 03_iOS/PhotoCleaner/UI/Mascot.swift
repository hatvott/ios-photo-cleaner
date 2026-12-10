import SwiftUI

/// Linh vật robot, chép từ bản Android (common/components/Mascot): vẽ trên lưới 100×100.
/// Bản trắng để đặt trên nền gradient xanh.
struct Mascot: View {
    var size: CGFloat = 40
    var celebrate = false

    var body: some View {
        Canvas { context, canvas in
            let s = min(canvas.width, canvas.height) / 100
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * s, y: y * s) }
            func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
                CGRect(x: x * s, y: y * s, width: w * s, height: h * s)
            }
            let face = GraphicsContext.Shading.color(Theme.primary)
            let gold = GraphicsContext.Shading.color(Theme.gold)
            let corner = CGSize(width: 24 * s, height: 24 * s)

            var antenna = Path()
            antenna.move(to: point(50, 17))
            antenna.addLine(to: point(50, 9))
            context.stroke(antenna, with: .color(.white.opacity(0.85)), style: StrokeStyle(lineWidth: 3 * s, lineCap: .round))
            context.fill(Path(ellipseIn: rect(46.4, 3.9, 7.2, 7.2)), with: gold)
            context.fill(Path(roundedRect: rect(16, 18, 68, 62), cornerSize: corner), with: .color(.white))
            for x in [CGFloat(26), 64] {
                context.fill(Path(ellipseIn: rect(x, 54, 10, 10)), with: .color(Theme.primary.opacity(0.22)))
            }

            if celebrate {
                for x in [CGFloat(30), 56] {
                    var eye = Path()
                    eye.move(to: point(x, 47))
                    eye.addQuadCurve(to: point(x + 14, 47), control: point(x + 7, 38))
                    context.stroke(eye, with: face, style: StrokeStyle(lineWidth: 4.5 * s, lineCap: .round))
                }
                context.fill(Path(ellipseIn: rect(43, 57.5, 14, 11)), with: face)
            } else {
                let eyeCorner = CGSize(width: 4.5 * s, height: 4.5 * s)
                for x in [CGFloat(33), 58] {
                    context.fill(Path(roundedRect: rect(x, 37, 9, 17), cornerSize: eyeCorner), with: face)
                }
                var smile = Path()
                smile.move(to: point(43, 62))
                smile.addQuadCurve(to: point(57, 62), control: point(50, 68))
                context.stroke(smile, with: face, style: StrokeStyle(lineWidth: 4 * s, lineCap: .round))
            }

            var sparkle = Path()
            sparkle.addLines([
                point(85, 20), point(87.4, 26), point(93.4, 28.4), point(87.4, 30.8),
                point(85, 36.8), point(82.6, 30.8), point(76.6, 28.4), point(82.6, 26)
            ])
            sparkle.closeSubpath()
            context.fill(sparkle, with: gold)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
