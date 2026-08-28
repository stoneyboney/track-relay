import SwiftUI

struct StrategyLabView: View {
    @Bindable var store: AppStore
    #if os(macOS)
    @State private var selectedGridPointID: String?
    #endif

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                strategyCard
                actionsCard
                simulationCard
                sensitivityCard
                #if os(macOS)
                if store.strategyKind == .fixedBlocks {
                    searchGridCard
                }
                #endif
            }
            .padding()
        }
        .background(Theme.sand.ignoresSafeArea())
        .navigationTitle("Strategy")
    }

    /// `.manual` is excluded on iOS: hand-building a lap-by-lap sequence by
    /// touch is fiddly in a way it isn't with a mouse. The engine has
    /// supported it since before either platform had UI for it.
    private var availableStrategyKinds: [StrategyKind] {
        #if os(macOS)
        StrategyKind.allCases
        #else
        StrategyKind.allCases.filter { $0 != .manual }
        #endif
    }

    private var strategyCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Pattern")
                .font(Theme.display(.title3))
                .foregroundStyle(Theme.ink)

            VStack(spacing: 8) {
                ForEach(availableStrategyKinds) { kind in
                    StrategyOptionRow(kind: kind, isSelected: store.strategyKind == kind) {
                        store.strategyKind = kind
                    }
                }
            }

            if store.strategyKind == .fixedBlocks {
                Divider()
                // Bounds match what the optimizer searches, so any pattern it
                // can pick is also one you can dial in and edit by hand.
                // Capped by maxConsecutiveLaps as well as the physiological
                // bound — the same min() the optimizer applies.
                Stepper(
                    value: $store.blockSizeA,
                    in: 1...min(StrategyBuilder.maxUsefulBlock(for: store.runnerA), store.maxConsecutiveLaps)
                ) {
                    row(label: "\(possessive(store.runnerA.name)) block", value: "\(store.blockSizeA) laps", role: .you)
                }
                .tint(RunnerRole.you.accent)

                Stepper(
                    value: $store.blockSizeB,
                    in: 1...min(StrategyBuilder.maxUsefulBlock(for: store.runnerB), store.maxConsecutiveLaps)
                ) {
                    row(label: "\(possessive(store.runnerB.name)) block", value: "\(store.blockSizeB) laps", role: .wife)
                }
                .tint(RunnerRole.wife.accent)
            }

            #if os(macOS)
            if store.strategyKind == .manual {
                Divider()
                ManualRotationEditorView(store: store)
            }
            #endif
        }
        .themedCard()
    }

    #if os(macOS)
    private var searchGridCard: some View {
        let grid = StrategyBuilder.searchGrid(
            runnerA: store.runnerA,
            runnerB: store.runnerB,
            startingRunnerID: store.effectiveStartingRunnerID,
            conditions: store.conditions,
            maxConsecutiveLaps: store.maxConsecutiveLaps
        )
        return VStack(alignment: .leading, spacing: 8) {
            Text("Every block combination searched")
                .font(Theme.display(.title3))
                .foregroundStyle(Theme.ink)
            Text("Every (\(possessive(store.runnerA.name)) block × \(possessive(store.runnerB.name)) block) the optimizer tried, not just the winner. Select a row to try it.")
                .font(Theme.body(.footnote))
                .foregroundStyle(Theme.driftwood)
            Table(grid.points, selection: $selectedGridPointID) {
                TableColumn("\(store.runnerA.name)") { point in
                    Text("\(point.blockA)")
                }
                TableColumn("\(store.runnerB.name)") { point in
                    Text("\(point.blockB)")
                }
                TableColumn("Laps") { point in
                    Text("\(point.totalLaps)")
                        .fontWeight(point.blockA == grid.bestBlockA && point.blockB == grid.bestBlockB ? .bold : .regular)
                }
            }
            .frame(minHeight: 240)
            .onChange(of: selectedGridPointID) { _, newValue in
                guard let newValue, let point = grid.points.first(where: { $0.id == newValue }) else { return }
                store.blockSizeA = point.blockA
                store.blockSizeB = point.blockB
            }
        }
        .themedCard()
    }
    #endif

    /// Two different notices for two different constraints, because they call
    /// for different reactions. The consecutive-lap cap is checked first: when
    /// it's binding, `isAtSearchEdge` is also true (the cap is whichever bound
    /// the search actually used), so showing both would be redundant and the
    /// generic one would misname the reason.
    @ViewBuilder
    private var searchEdgeNotice: some View {
        if store.optimizerHitConsecutiveLapCap {
            Label(
                "Capped by your consecutive-lap limit of \(store.maxConsecutiveLaps). Raising it in Team setup might project more laps — this isn't a physiological boundary.",
                systemImage: "arrow.up.to.line"
            )
            .font(Theme.body(.footnote, weight: .semibold))
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Theme.sun.opacity(0.25), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        } else if store.optimizerHitSearchEdge {
            Label(
                "The best pattern found sits at the edge of the searched range, so a longer block may do better. Treat this as a floor, not a confident optimum.",
                systemImage: "exclamationmark.triangle.fill"
            )
            .font(Theme.body(.footnote, weight: .semibold))
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Theme.sun.opacity(0.25), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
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
                conditions: plan.conditions,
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

            searchEdgeNotice

            HStack(spacing: 16) {
                StrategyStatTile(label: "Distance", value: TimeFormatting.distance(kilometers: result.totalKilometers), role: .you)
                StrategyStatTile(label: "Time remaining", value: TimeFormatting.clock(result.secondsRemaining), role: .wife)
            }

            if let plan = store.plan {
                Divider()
                HStack(spacing: 16) {
                    StrategyStatTile(
                        label: plan.runnerA.name,
                        value: "\(share(for: plan.runnerA.id, in: plan)) laps",
                        role: .you,
                        paceLapSeconds: plan.runnerA.baseLapSeconds
                    )
                    StrategyStatTile(
                        label: plan.runnerB.name,
                        value: "\(share(for: plan.runnerB.id, in: plan)) laps",
                        role: .wife,
                        paceLapSeconds: plan.runnerB.baseLapSeconds
                    )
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
            conditions: store.conditions,
            blockSizeB: store.blockSizeB,
            stintRange: sensitivityRange
        )
    }

    /// Always wide enough to include the current stint — the optimizer can pick
    /// a block well past the old fixed 1...10 window, and a chart that can't
    /// show the selected value is worse than useless. Capped so the bars stay
    /// readable on a phone.
    private var sensitivityRange: ClosedRange<Int> {
        let upper = min(
            StrategyBuilder.maxUsefulBlock(for: store.runnerA),
            max(12, store.blockSizeA + 2)
        )
        return 1...max(2, upper)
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

    /// Set only on the per-runner tiles, where showing that runner's pace makes
    /// the assumption behind the projection visible. Nil on totals like
    /// distance or time remaining, which aren't lap durations.
    var paceLapSeconds: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(Theme.body(.caption, weight: .bold))
                .foregroundStyle(role.deep)
                .fixedSize(horizontal: false, vertical: true)
            Text(value)
                .font(Theme.numeric(.body, weight: .bold))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            if let paceLapSeconds {
                PaceLabel(lapSeconds: paceLapSeconds, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(role.soft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
