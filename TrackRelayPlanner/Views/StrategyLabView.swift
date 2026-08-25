import SwiftUI

struct StrategyLabView: View {
    @Bindable var store: AppStore

    var body: some View {
        Form {
            Section("Strategy") {
                Picker("Pattern", selection: $store.strategyKind) {
                    ForEach(StrategyKind.allCases.filter { $0 != .manual }) { kind in
                        Text(kind.label).tag(kind)
                    }
                }
                .pickerStyle(.inline)

                if store.strategyKind == .fixedBlocks {
                    Stepper("Runner A block: \(store.blockSizeA) laps", value: $store.blockSizeA, in: 1...8)
                    Stepper("Runner B block: \(store.blockSizeB) laps", value: $store.blockSizeB, in: 1...8)
                }
            }

            Section {
                Button("Find best strategy") {
                    store.optimizeStrategy()
                }
                .font(.headline)

                Button("Build plan from selection") {
                    store.buildPlan()
                }
            }

            Section("Simulation") {
                let result = store.plan.map { plan in
                    RaceSimulator.simulate(
                        runnerA: plan.runnerA,
                        runnerB: plan.runnerB,
                        startingRunnerID: plan.startingRunnerID,
                        exchangePenaltySeconds: plan.exchangePenaltySeconds,
                        lapRunnerIDs: plan.legs.map(\.runnerID)
                    )
                } ?? store.previewSimulation()

                LabeledContent("Total laps", value: "\(result.totalLaps)")
                BaselineDeltaBadge(totalLaps: result.totalLaps)
                LabeledContent("Distance", value: TimeFormatting.distance(kilometers: result.totalKilometers))
                LabeledContent("Time on clock", value: TimeFormatting.clock(result.elapsedSeconds))
                LabeledContent("Time remaining", value: TimeFormatting.clock(result.secondsRemaining))

                if let plan = store.plan {
                    let shareA = share(for: plan.runnerA.id, in: plan)
                    let shareB = share(for: plan.runnerB.id, in: plan)
                    LabeledContent(plan.runnerA.name, value: "\(shareA) laps")
                    LabeledContent(plan.runnerB.name, value: "\(shareB) laps")
                }
            }

            Section("Stint length sensitivity") {
                Text("How total laps change as \(store.runnerA.name)'s turn length varies, holding everything else fixed.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                StintSensitivityChart(points: sensitivityPoints, currentStint: store.blockSizeA)
            }
        }
        .navigationTitle("Strategy")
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

    private func share(for runnerID: UUID, in plan: RelayPlan) -> Int {
        plan.legs.filter { $0.runnerID == runnerID }.count
    }
}
