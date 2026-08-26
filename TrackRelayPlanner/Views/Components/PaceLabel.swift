import SwiftUI

/// The pace equivalent of a lap time, shown as secondary information beside the
/// seconds. Derived display only — never an input.
///
/// One component rather than per-screen styling, so the typeface, tone, and
/// VoiceOver phrasing stay consistent everywhere a lap time appears.
struct PaceLabel: View {
    let lapSeconds: Double

    /// Matches the alignment of whatever the pace sits under.
    var alignment: HorizontalAlignment = .trailing

    var body: some View {
        Text(TimeFormatting.pacePerKilometre(lapSeconds: lapSeconds))
            // Monospaced so digits don't jitter while a stepper is held down.
            .font(Theme.numeric(.caption))
            .foregroundStyle(Theme.driftwood)
            .frame(maxWidth: .infinity, alignment: alignment == .trailing ? .trailing : .leading)
            // Wrap rather than truncate at large accessibility type sizes.
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(TimeFormatting.pacePerKilometreAccessibilityLabel(lapSeconds: lapSeconds))
    }
}
