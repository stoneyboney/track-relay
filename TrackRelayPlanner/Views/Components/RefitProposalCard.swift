import SwiftUI

/// Offers to update a runner's fade rate from the race that just finished.
///
/// Shows before *and* after, and does nothing until one of the two buttons is
/// pressed. A calibration is a claim about what someone can hold; overwriting
/// it silently from a single race — which might have been run sick, or in
/// heat, or with a long stop nobody recorded — is exactly the unexamined
/// confidence this whole feature is built to avoid.
struct RefitProposalCard: View {
    let proposal: RefitProposal
    let role: RunnerRole
    let onAccept: () -> Void
    let onDecline: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Update \(proposal.runnerName)'s calibration?", systemImage: "chart.line.uptrend.xyaxis")
                .font(Theme.display(.title3))
                .foregroundStyle(Theme.ink)

            Text("This race demonstrated \(TimeFormatting.lapSplit(proposal.demonstratedSecondsPer400m)) per 400 m over \(TimeFormatting.distance(kilometers: proposal.newAnchor.distanceMeters / 1000)).")
                .font(Theme.body(.subheadline))
                .foregroundStyle(Theme.inkSoft)

            if let proposed = proposal.proposedExponent {
                HStack(spacing: 16) {
                    beforeAfterTile("Now", value: proposal.currentExponent.value, isAfter: false)
                    Image(systemName: "arrow.right")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Theme.driftwood)
                    beforeAfterTile("After", value: proposed.value, isAfter: true)
                }

                Text(directionSentence(from: proposal.currentExponent.value, to: proposed.value))
                    .font(Theme.body(.footnote))
                    .foregroundStyle(Theme.inkSoft)
            } else if proposal.extendsDemonstratedRange {
                Text("This is further than she'd previously walked, so accepting moves part of her estimate from extrapolated to measured. Walkers have no fade rate to fit — the result itself is what's worth keeping.")
                    .font(Theme.body(.footnote))
                    .foregroundStyle(Theme.inkSoft)
            }

            // The one thing no code can check for them.
            Label(
                "Worth a look first: a lap where you stopped is recorded as a slow lap, not as a stop. If this race had a long break in it, decline.",
                systemImage: "eye.fill"
            )
            .font(Theme.body(.caption))
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Theme.sun.opacity(0.25), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            HStack(spacing: 12) {
                Button(action: onAccept) {
                    Text("Update")
                        .font(Theme.body(.body, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(role.mid, in: RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous))
                }
                .buttonStyle(.plain)

                Button(action: onDecline) {
                    Text("Keep as is")
                        .font(Theme.body(.body, weight: .semibold))
                        .foregroundStyle(Theme.inkSoft)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Theme.paper, in: RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous)
                                .stroke(Theme.sand, lineWidth: 2)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .themedCard()
    }

    private func beforeAfterTile(_ label: String, value: Double, isAfter: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(Theme.body(.caption, weight: .bold))
                .foregroundStyle(isAfter ? role.deep : Theme.inkSoft)
                .textCase(.uppercase)
            Text(String(format: "%.3f", value))
                .font(Theme.numeric(.title3, weight: .bold))
                .foregroundStyle(Theme.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(
            isAfter ? role.soft : Theme.sand,
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
    }

    /// Says what the change *means*, not just which way the number moved — a
    /// bare "1.289 → 1.357" tells you nothing about how to pace.
    private func directionSentence(from before: Double, to after: Double) -> String {
        if after > before {
            return "You faded more than the model expected, so it will suggest slightly slower paces for long efforts from now on."
        }
        if after < before {
            return "You held on better than the model expected, so it will suggest slightly faster paces for long efforts from now on."
        }
        return "This race matched the model almost exactly."
    }
}
