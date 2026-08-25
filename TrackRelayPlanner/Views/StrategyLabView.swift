import SwiftUI

struct StrategyLabView: View {
    @Bindable var store: AppStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                strategyCard
                actionsCard
                simulationCard
                sensitivityCard
            }
            .padding()
        }
        .background(Theme.sand.ignoresSafeArea())
        .navigationTitle("Strategy")
    }

    private var strategyCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Pattern")
                .font(Theme.display(.title3))
                .foregroundStyle(Theme.ink)

            VStack(spacing: 8) {
                ForEach(StrategyKind.allCases.filter { $0 != .manual }) { kind in
                    StrategyOptionRow(kind: kind, isSelected: store.strategyKind == kind) {
                        store.strategyKind = kind
                    }
                }
            }

            if store.strategyKind == .fixedBlocks {
                Divider()
                Stepper(value: $store.blockSizeA, in: 1...8) {
                    row(label: "\(possessive(store.runnerA.name)) block", value: "\(store.blockSizeA) laps", role: .you)
                }
                .tint(RunnerRole.you.accent)

                Stepper(value: $store.blockSizeB, in: 1...8) {
                    row(label: "\(possessive(store.runnerB.name)) block", value: "\(store.blockSizeB) laps", role: .wife)
                }
                .tint(RunnerRole.wife.accent)
            }
        }
        .themedCard()
    }

    private var actionsCard: some View {
        VStack(spacing: 12) {
            Button {
                store.optimizeStrategy()
            } label: {
                Text("Find best strategy")
                    .font(Theme.body(.body, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Theme.oceanMid, in: RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous))
            }
            .buttonStyle(.plain)

            Button {
                store.buildPlan()
            } label: {
                Text("Build plan from selection")
                    .font(Theme.body(.body, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Theme.paper, in: RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous)
                            .stroke(Theme.sand, lineWidth: 2)
                    )
            }
            .buttonStyle(.plain)
        }
    }

    private var simulationCard: some View {
        let result = store.plan.map { plan in
            RaceSimulator.simulate(
                runnerA: plan.runnerA,
                runnerB: plan.runnerB,
                startingRunnerID: plan.startingRunnerID,
                exchangePenaltySeconds: plan.exchangePenaltySeconds,
                lapRunnerIDs: plan.legs.map(\.runnerID)
            )
        } ?? store.previewSimulation()

        return VStack(alignment: .leading, spacing: 14) {
            Text("Together you'd cover")
                .font(Theme.body(.caption, weight: .bold))
                .foregroundStyle(Theme.inkSoft)
                .textCase(.uppercase)

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("\(result.totalLaps)")
                    .font(Theme.display(.largeTitle, weight: .black))
                    .foregroundStyle(Theme.ink)
                Text("laps")
                    .font(Theme.body(.subheadline, weight: .bold))
                    .foregroundStyle(Theme.inkSoft)
            }

            BaselineDeltaBadge(totalLaps: result.totalLaps)

            HStack(spacing: 16) {
                StrategyStatTile(label: "Distance", value: TimeFormatting.distance(kilometers: result.totalKilometers), role: .you)
                StrategyStatTile(label: "Time remaining", value: TimeFormatting.clock(result.secondsRemaining), role: .wife)
            }

            if let plan = store.plan {
                Divider()
                HStack(spacing: 16) {
                    StrategyStatTile(label: plan.runnerA.name, value: "\(share(for: plan.runnerA.id, in: plan)) laps", role: .you)
                    StrategyStatTile(label: plan.runnerB.name, value: "\(share(for: plan.runnerB.id, in: plan)) laps", role: .wife)
                }
            }
        }
        .themedCard()
    }

    private var sensitivityCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Stint length sensitivity")
                .font(Theme.display(.title3))
                .foregroundStyle(Theme.ink)
            Text("How total laps change as \(possessive(store.runnerA.name)) turn length varies, holding everything else fixed.")
                .font(Theme.body(.footnote))
                .foregroundStyle(Theme.driftwood)
            StintSensitivityChart(points: sensitivityPoints, currentStint: store.blockSizeA)
        }
        .themedCard()
    }

    private var sensitivityPoints: [StintSensitivityPoint] {
        StrategyBuilder.stintSensitivity(
            runnerA: store.runnerA,
            runnerB: store.runnerB,
            startingRunnerID: store.effectiveStartingRunnerID,
            exchangePenaltySeconds: store.exchangePenaltySeconds,
            blockSizeB: store.blockSizeB
        )
    }

    private func row(label: String, value: String, role: RunnerRole) -> some View {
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

    private func share(for runnerID: UUID, in plan: RelayPlan) -> Int {
        plan.legs.filter { $0.runnerID == runnerID }.count
    }

    private func possessive(_ name: String) -> String {
        name.lowercased() == "you" ? "Your" : "\(name)'s"
    }
}

private struct StrategyOptionRow: View {
    let kind: StrategyKind
    let isSelected: Bool
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            HStack {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? Theme.oceanDeep : Theme.driftwood)
                Text(kind.label)
                    .font(Theme.body(.body, weight: isSelected ? .bold : .regular))
                    .foregroundStyle(Theme.ink)
                Spacer()
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(isSelected ? Theme.oceanSoft : Color.clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}

private struct StrategyStatTile: View {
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
