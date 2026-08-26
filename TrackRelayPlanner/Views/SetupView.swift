import SwiftUI

struct SetupView: View {
    @Bindable var store: AppStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                introCard
                RunnerSetupCard(runner: $store.runnerA, role: .you)
                RunnerSetupCard(runner: $store.runnerB, role: .wife)
                raceSetupCard
                previewCard
            }
            .padding()
        }
        .background(Theme.sand.ignoresSafeArea())
        .navigationTitle("Team setup")
    }

    private var introCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("10,000 second team relay on a 400 m track. Only full laps count. Exchange on the back straight.")
                .font(Theme.body(.subheadline))
                .foregroundStyle(Theme.inkSoft)
            TrackExchangeDiagram()
                .frame(height: 120)
        }
        .themedCard()
    }

    private var raceSetupCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Race setup")
                .font(Theme.display(.title3))
                .foregroundStyle(Theme.ink)

            VStack(alignment: .leading, spacing: 8) {
                Text("Who starts?")
                    .font(Theme.body(.subheadline))
                    .foregroundStyle(Theme.inkSoft)
                StartingRunnerPicker(
                    runnerA: store.runnerA,
                    runnerB: store.runnerB,
                    selection: startingRunnerBinding
                )
            }

            Stepper(
                value: $store.exchangePenaltySeconds,
                in: RaceRules.exchangePenaltyRange,
                step: RaceRules.exchangePenaltyStep
            ) {
                HStack {
                    Text("Exchange penalty")
                        .font(Theme.body(.subheadline))
                        .foregroundStyle(Theme.inkSoft)
                    Spacer()
                    Text(TimeFormatting.lapSplit(store.exchangePenaltySeconds))
                        .font(Theme.numeric(.subheadline, weight: .bold))
                        .foregroundStyle(Theme.ink)
                }
            }
            .tint(Theme.sun)

            ValidationNotice(
                issues: [RaceRules.exchangePenaltyIssue(store.exchangePenaltySeconds)].compactMap { $0 }
            )
        }
        .themedCard()
    }

    private var previewCard: some View {
        let preview = store.previewSimulation()
        return VStack(alignment: .leading, spacing: 12) {
            Text("Quick preview")
                .font(Theme.display(.title3))
                .foregroundStyle(Theme.ink)

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("\(preview.totalLaps)")
                    .font(Theme.display(.largeTitle, weight: .black))
                    .foregroundStyle(Theme.ink)
                Text("laps")
                    .font(Theme.body(.subheadline, weight: .bold))
                    .foregroundStyle(Theme.inkSoft)
            }
            BaselineDeltaBadge(totalLaps: preview.totalLaps)

            HStack(spacing: 16) {
                StatTile(label: "Distance", value: TimeFormatting.distance(kilometers: preview.totalKilometers), role: .you)
                StatTile(label: "Clock used", value: TimeFormatting.clock(preview.elapsedSeconds), role: .wife)
            }
        }
        .themedCard()
    }

    private var startingRunnerBinding: Binding<UUID> {
        Binding(
            get: { store.effectiveStartingRunnerID },
            set: { store.startingRunnerID = $0 }
        )
    }
}

private struct StatTile: View {
    let label: String
    let value: String
    let role: RunnerRole

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(Theme.body(.caption, weight: .bold))
                .foregroundStyle(role.deep)
            Text(value)
                .font(Theme.numeric(.body, weight: .bold))
                .foregroundStyle(Theme.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(role.soft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
