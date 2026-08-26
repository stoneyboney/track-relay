import SwiftUI

/// The pace equivalent of a lap time, shown as secondary information beside the
/// seconds. Derived display only — never an input.
///
/// One component rather than per-screen styling, so the typeface, tone, and
/// VoiceOver phrasing stay consistent everywhere a lap time appears.
struct PaceLabel: View {
    let lapSeconds: Double

    /// Ground covered by this lap. Defaults to the nominal 400 m, which is
    /// right for a pace entered per 400 m; pass the real distance when the
    /// value is a *counted lap* split — see `RelayPlan.pace(for:)`.
    var metersPerLap: Double = Double(RaceRules.lapMeters)

    /// Matches the alignment of whatever the pace sits under.
    var alignment: HorizontalAlignment = .trailing

    var body: some View {
        Text(TimeFormatting.pacePerKilometre(lapSeconds: lapSeconds, metersPerLap: metersPerLap))
            // Monospaced so digits don't jitter while a stepper is held down.
            .font(Theme.numeric(.caption))
            .foregroundStyle(Theme.driftwood)
            .frame(maxWidth: .infinity, alignment: alignment == .trailing ? .trailing : .leading)
            // Wrap rather than truncate at large accessibility type sizes.
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(TimeFormatting.pacePerKilometreAccessibilityLabel(lapSeconds: lapSeconds, metersPerLap: metersPerLap))
    }
}
