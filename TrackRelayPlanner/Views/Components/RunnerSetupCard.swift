import SwiftUI

/// Editable card for one runner's name, lap time, and fatigue — themed
/// consistently by `role` (ocean for you, hibiscus for wife).
struct RunnerSetupCard: View {
    @Binding var runner: Runner
    let role: RunnerRole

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

            Stepper(value: $runner.baseLapSeconds, in: 45...180, step: 0.5) {
                row(label: "Lap time", value: TimeFormatting.lapSplit(runner.baseLapSeconds))
            }
            .tint(role.accent)

            Stepper(value: $runner.fatiguePerExtraLapSeconds, in: 0...15, step: 0.5) {
                row(label: "Fatigue per extra lap", value: "+\(TimeFormatting.lapSplit(runner.fatiguePerExtraLapSeconds))")
            }
            .tint(role.accent)

            ValidationNotice(issues: runner.validationIssues)
        }
        .themedCard()
    }

    private func row(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(Theme.body(.subheadline))
                .foregroundStyle(Theme.inkSoft)
            Spacer()
            Text(value)
                .font(Theme.numeric(.subheadline, weight: .bold))
                .foregroundStyle(role.deep)
        }
    }
}
