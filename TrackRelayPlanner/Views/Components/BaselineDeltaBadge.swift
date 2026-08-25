import SwiftUI

/// Prominent "+N vs my solo result" delta, the number that actually answers
/// whether teaming up beats going it alone.
struct BaselineDeltaBadge: View {
    let totalLaps: Int

    private var delta: Int { SoloBaseline.delta(totalLaps: totalLaps) }

    var body: some View {
        Label(text, systemImage: symbolName)
            .font(Theme.body(.subheadline, weight: .bold))
            .foregroundStyle(color)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(color.opacity(0.15), in: Capsule())
            .accessibilityLabel(accessibilityText)
    }

    private var text: String {
        if delta > 0 { "+\(delta) vs solo" }
        else if delta < 0 { "\(delta) vs solo" }
        else { "matches solo" }
    }

    private var accessibilityText: String {
        if delta > 0 { "\(delta) more laps than the solo result" }
        else if delta < 0 { "\(abs(delta)) fewer laps than the solo result" }
        else { "Matches the solo result" }
    }

    private var symbolName: String {
        if delta > 0 { "arrow.up" }
        else if delta < 0 { "arrow.down" }
        else { "equal" }
    }

    private var color: Color {
        if delta > 0 { Theme.palm }
        else if delta < 0 { Theme.clay }
        else { Theme.driftwood }
    }
}
