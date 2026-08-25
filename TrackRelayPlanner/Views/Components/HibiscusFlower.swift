import SwiftUI

/// A tasteful accent shape ported from the hibiscus SVG in the design
/// reference: five rotated petals around a sun-colored center. Used sparingly
/// — header and empty states, not scattered everywhere.
struct HibiscusFlower: View {
    var size: CGFloat = 24
    var petalColor: Color = Theme.hibiscus
    var centerColor: Color = Theme.sun
    var centerDotColor: Color = Theme.hibiscusDeep

    var body: some View {
        Canvas { context, canvasSize in
            let scale = canvasSize.width / 64
            let center = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
            let petalRect = CGRect(x: (32 - 11) * scale, y: (20 - 16) * scale, width: 22 * scale, height: 32 * scale)

            for angle in stride(from: 0.0, to: 360.0, by: 72.0) {
                var petalContext = context
                petalContext.opacity = 0.92
                petalContext.translateBy(x: center.x, y: center.y)
                petalContext.rotate(by: .degrees(angle))
                petalContext.translateBy(x: -center.x, y: -center.y)
                petalContext.fill(Path(ellipseIn: petalRect), with: .color(petalColor))
            }

            let centerRect = CGRect(x: (32 - 6) * scale, y: (32 - 6) * scale, width: 12 * scale, height: 12 * scale)
            context.fill(Path(ellipseIn: centerRect), with: .color(centerColor))

            let dotRect = CGRect(x: (32 - 2.5) * scale, y: (32 - 2.5) * scale, width: 5 * scale, height: 5 * scale)
            context.fill(Path(ellipseIn: dotRect), with: .color(centerDotColor))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
