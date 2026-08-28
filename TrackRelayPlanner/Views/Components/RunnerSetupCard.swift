import SwiftUI

/// Editable card for one runner's name, lap time, and fatigue — themed
/// consistently by `role` (ocean for you, hibiscus for wife).
struct RunnerSetupCard: View {
    @Binding var runner: Runner
    let role: RunnerRole

    /// Optional pace suggestion for this runner, and a way to open the screen
    /// that produces it. Nil when the caller doesn't offer the feature — the
    /// card works exactly as before in that case, since manual lap-time entry
    /// is the primary path and this is an accessory to it.
    var suggestion: PaceSuggestion?
    var openPrognosis: (() -> Void)?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Circle().fill(role.accent).frame(width: 12, height: 12)
                Text(role.label)
                    .font(Theme.display(.title3))
                    .foregroundStyle(Theme.ink)
            }

            TextField("Name", text: $runner.name)
                .font(Theme.body(.body, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .padding(.vertical, 10)
                .padding(.horizontal, 14)
                .background(Theme.sand, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            Stepper(
                value: $runner.baseLapSeconds,
                in: RaceRules.lapSecondsRange,
                step: RaceRules.lapSecondsStep
            ) {
                row(
                    label: "Lap time",
                    value: TimeFormatting.lapSplit(runner.baseLapSeconds),
                    paceLapSeconds: runner.baseLapSeconds
                )
            }
            .tint(role.accent)

            // No pace here: fatigue is a per-lap increment, not a lap duration,
            // so a per-kilometre rate of it would be meaningless.
            Stepper(
                value: $runner.fatiguePerExtraLapSeconds,
                in: RaceRules.fatigueSecondsRange,
                step: RaceRules.fatigueSecondsStep
            ) {
                row(label: "Fatigue per extra lap", value: "+\(TimeFormatting.lapSplit(runner.fatiguePerExtraLapSeconds))")
            }
            .tint(role.accent)

            ValidationNotice(issues: runner.validationIssues)

            if let openPrognosis {
                Divider()
                Button(action: openPrognosis) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Pace prognosis")
                                .font(Theme.body(.subheadline, weight: .semibold))
                                .foregroundStyle(role.deep)
                            Text(suggestionSummary)
                                .font(Theme.body(.caption))
                                .foregroundStyle(Theme.driftwood)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Theme.driftwood)
                    }
                    .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
            }
        }
        .themedCard()
    }

    /// Deliberately never shows a bare number: a range plus its confidence, or
    /// an invitation to add inputs. A single confident-looking figure here is
    /// exactly what the prognosis feature is built to avoid.
    private var suggestionSummary: String {
        guard let suggestion else {
            return "Optional — suggest a pace from physiology."
        }
        return "Suggests \(TimeFormatting.lapSplit(suggestion.fastestSecondsPer400m))–"
            + "\(TimeFormatting.lapSplit(suggestion.slowestSecondsPer400m)) · \(suggestion.confidence.label)"
    }

    /// Pass `paceLapSeconds` only for values that are genuine lap durations;
    /// leave it nil for increments like fatigue.
    ///
    /// Side by side normally, but stacked at accessibility type sizes: keeping
    /// the label and value on one line there squeezes both into a narrow column
    /// and breaks them mid-token ("5:25/" above "km"), which is harder to read
    /// than simply stacking.
    @ViewBuilder
    private func row(label: String, value: String, paceLapSeconds: Double? = nil) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 2) {
                rowLabel(label)
                rowValue(value)
                if let paceLapSeconds {
                    PaceLabel(lapSeconds: paceLapSeconds, alignment: .leading)
                }
            }
        } else {
            HStack(alignment: .firstTextBaseline) {
                rowLabel(label)
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    rowValue(value)
                    if let paceLapSeconds {
                        PaceLabel(lapSeconds: paceLapSeconds)
                    }
                }
            }
        }
    }

    private func rowLabel(_ label: String) -> some View {
        Text(label)
            .font(Theme.body(.subheadline))
            .foregroundStyle(Theme.inkSoft)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func rowValue(_ value: String) -> some View {
        Text(value)
            .font(Theme.numeric(.subheadline, weight: .bold))
            .foregroundStyle(role.deep)
            .fixedSize(horizontal: false, vertical: true)
    }
}
