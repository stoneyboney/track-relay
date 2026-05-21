import SwiftUI

struct TrackExchangeDiagram: View {
    var highlightExchange = true

    var body: some View {
        ZStack {
            StadiumTrackShape()
                .stroke(Color.primary.opacity(0.25), lineWidth: 3)

            if highlightExchange {
                BackStraightHighlight()
            }
        }
        .aspectRatio(2.2, contentMode: .fit)
        .accessibilityLabel("400 meter track. Exchange zone on the back straight.")
    }
}

private struct StadiumTrackShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let inset: CGFloat = 12
        let r = CGRect(x: inset, y: inset, width: rect.width - inset * 2, height: rect.height - inset * 2)
        let corner = min(r.width, r.height) * 0.22
        path.addRoundedRect(in: r, cornerSize: CGSize(width: corner, height: corner))
        return path
    }
}

private struct BackStraightHighlight: View {
    var body: some View {
        GeometryReader { geo in
            let rect = geo.frame(in: .local)
            RoundedRectangle(cornerRadius: 4)
                .fill(Color.orange.opacity(0.35))
                .frame(width: rect.width * 0.36, height: 10)
                .position(x: rect.midX, y: rect.minY + 18)
            Text("Exchange")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.orange)
                .position(x: rect.midX, y: rect.minY + 32)
        }
    }
}
