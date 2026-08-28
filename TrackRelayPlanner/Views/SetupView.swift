import SwiftUI

struct SetupView: View {
    @Bindable var store: AppStore

    /// Which runner's prognosis screen is open, if any. Presented as a sheet
    /// rather than a nav push because `SetupView` is also used as the root of
    /// the macOS Settings scene, which has no navigation stack to push onto.
    @State private var prognosisRole: RunnerRole?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                introCard
                RunnerSetupCard(
                    runner: $store.runnerA,
                    role: .you,
                    suggestion: store.paceSuggestion(for: store.runnerA),
                    openPrognosis: { prognosisRole = .you }
                )
                RunnerSetupCard(
                    runner: $store.runnerB,
                    role: .wife,
                    suggestion: store.paceSuggestion(for: store.runnerB),
                    openPrognosis: { prognosisRole = .wife }
                )
                raceSetupCard
                fuellingCard
                previewCard
            }
            .padding()
        }
        .background(Theme.sand.ignoresSafeArea())
        .navigationTitle("Team setup")
        .sheet(item: $prognosisRole) { role in
            NavigationStack {
                PacePrognosisView(store: store, role: role)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { prognosisRole = nil }
                        }
                    }
            }
        }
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

            VStack(alignment: .leading, spacing: 6) {
                // The picker gets its own row rather than sharing one with the
                // label: the longest option ("2025 measured · 428 m") wraps to
                // two lines in a side-by-side layout and collides with the
                // caption below it.
                Text("Lap distance")
                    .font(Theme.body(.subheadline))
                    .foregroundStyle(Theme.inkSoft)
                Picker("Lap distance", selection: $store.metersPerCountedLap) {
                    ForEach(RaceRules.lapDistanceOptions(including: store.metersPerCountedLap), id: \.self) { meters in
                        Text("\(RaceRules.laneLabel(forMeters: meters)) · \(String(format: "%.0f", meters)) m")
                            .tag(meters)
                    }
                }
                .pickerStyle(.menu)
                .tint(Theme.oceanDeep)
                .frame(maxWidth: .infinity, alignment: .leading)
                // The single highest-leverage setting here: a counted lap in an
                // outer lane covers more ground for the same credit, which is
                // worth more laps than any rotation choice the app can make.
                Text("A counted lap in lane 1 is 400 m. Further out covers more ground for the same lap.")
                    .font(Theme.body(.caption))
                    .foregroundStyle(Theme.driftwood)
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

            VStack(alignment: .leading, spacing: 6) {
                Stepper(
                    value: $store.maxConsecutiveLaps,
                    in: RaceRules.maxConsecutiveLapsRange
                ) {
                    HStack {
                        Text("Max consecutive laps")
                            .font(Theme.body(.subheadline))
                            .foregroundStyle(Theme.inkSoft)
                        Spacer()
                        Text("\(store.maxConsecutiveLaps)")
                            .font(Theme.numeric(.subheadline, weight: .bold))
                            .foregroundStyle(Theme.ink)
                    }
                }
                .tint(Theme.sun)
                // A guardrail for what no curve models: fuelling logistics,
                // mental tolerance for laps of a 400 m oval, a bathroom break,
                // and a teammate who is a participant, not a rounding error.
                Text("A practical limit, not a physiological one — applies to both runners.")
                    .font(Theme.body(.caption))
                    .foregroundStyle(Theme.driftwood)
            }
        }
        .themedCard()
    }

    private var fuellingCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Fuelling")
                .font(Theme.display(.title3))
                .foregroundStyle(Theme.ink)
            Text(feedSpacingDescription)
                .font(Theme.body(.footnote))
                .foregroundStyle(Theme.inkSoft)

            Stepper(
                value: $store.fuelPlan.carbsPerHourGrams,
                in: RaceRules.carbsPerHourGramsRange,
                step: RaceRules.carbsPerHourGramsStep
            ) {
                HStack {
                    Text("Carbohydrate")
                        .font(Theme.body(.subheadline))
                        .foregroundStyle(Theme.inkSoft)
                    Spacer()
                    Text("\(Int(store.fuelPlan.carbsPerHourGrams)) g/hour")
                        .font(Theme.numeric(.subheadline, weight: .bold))
                        .foregroundStyle(Theme.ink)
                }
            }
            .tint(Theme.sun)

            Stepper(
                value: $store.fuelPlan.fluidMlPerHour,
                in: RaceRules.fluidMlPerHourRange,
                step: RaceRules.fluidMlPerHourStep
            ) {
                HStack {
                    Text("Fluid")
                        .font(Theme.body(.subheadline))
                        .foregroundStyle(Theme.inkSoft)
                    Spacer()
                    Text("\(Int(store.fuelPlan.fluidMlPerHour)) ml/hour")
                        .font(Theme.numeric(.subheadline, weight: .bold))
                        .foregroundStyle(Theme.ink)
                }
            }
            .tint(Theme.sun)

            // Fluid has no citation behind it the way the carb range does —
            // flagged here rather than presented as if it were equally
            // well-founded. See FuelPlan's doc comment.
            Text("Fluid rate is a warm-weather estimate, not a fitted number.")
                .font(Theme.body(.caption))
                .foregroundStyle(Theme.driftwood)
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

    /// "Every 1 exchanges" reads as a typo, not a setting — spell out the
    /// n = 1 case in words rather than let the number stand for itself.
    private var feedSpacingDescription: String {
        let n = store.fuelPlan.feedEveryNHandoffs
        return n <= 1
            ? "Prompted at every exchange where you're free."
            : "Prompted at exchanges where you're free — every \(n) or so."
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
