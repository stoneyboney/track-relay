import SwiftUI

struct PlanReviewView: View {
    let plan: RelayPlan
    @State private var showAllLaps: Bool

    /// `initialShowAllLaps` lets the print/PDF path (which wants the full
    /// lap list, not the on-screen default of the first 20) opt in without
    /// adding a second view.
    init(plan: RelayPlan, initialShowAllLaps: Bool = false) {
        self.plan = plan
        self._showAllLaps = State(initialValue: initialShowAllLaps)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                summaryCard
                exchangeRuleCard
                lapPlanCard
            }
            .padding()
        }
        .background(Theme.sand.ignoresSafeArea())
        .navigationTitle("Race plan")
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Together you'd cover")
                .font(Theme.body(.caption, weight: .bold))
                .foregroundStyle(Theme.inkSoft)
                .textCase(.uppercase)

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("\(plan.legs.count)")
                    .font(Theme.display(.largeTitle, weight: .black))
                    .foregroundStyle(Theme.ink)
                Text("laps")
                    .font(Theme.body(.subheadline, weight: .bold))
                    .foregroundStyle(Theme.inkSoft)
            }

            BaselineDeltaBadge(totalLaps: plan.legs.count)

            VStack(spacing: 8) {
                summaryRow("Distance", TimeFormatting.distance(kilometers: Double(plan.legs.count * RaceRules.lapMeters) / 1000))
                summaryRow("Strategy", plan.strategyKind.label)
                if plan.strategyKind == .fixedBlocks {
                    summaryRow("Blocks", "\(plan.runnerA.name) ×\(plan.blockSizeA), \(plan.runnerB.name) ×\(plan.blockSizeB)")
                }
                if let last = plan.legs.last {
                    summaryRow("Final legal lap ends at", TimeFormatting.clock(last.cumulativeSeconds))
                }
                if !plan.fuelPoints.isEmpty {
                    summaryRow("Fuel points", "\(plan.fuelPoints.count) × \(Int(plan.fuelPoints[0].targetCarbsGrams)) g, \(Int(plan.fuelPoints[0].targetFluidMl)) ml")
                }
            }
        }
        .themedCard()
    }

    private func summaryRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(Theme.body(.subheadline))
                .foregroundStyle(Theme.inkSoft)
            Spacer()
            Text(value)
                .font(Theme.numeric(.subheadline, weight: .bold))
                .foregroundStyle(Theme.ink)
        }
    }

    private var exchangeRuleCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Handoffs only on the back straight after a full lap", systemImage: "arrow.triangle.swap")
            Label("Partial laps do not count", systemImage: "xmark.circle")
        }
        .font(Theme.body(.footnote, weight: .medium))
        .foregroundStyle(Theme.inkSoft)
        .themedCard()
    }

    private var lapPlanCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Lap plan")
                .font(Theme.display(.title3))
                .foregroundStyle(Theme.ink)

            let visible = showAllLaps ? plan.legs : Array(plan.legs.prefix(20))
            VStack(spacing: 6) {
                ForEach(visible) { leg in
                    LapRow(leg: leg, plan: plan, role: plan.role(for: leg.runnerID))
                }
            }

            if plan.legs.count > 20 {
                Button(showAllLaps ? "Show fewer" : "Show all \(plan.legs.count) laps") {
                    showAllLaps.toggle()
                }
                .font(Theme.body(.subheadline, weight: .semibold))
                .foregroundStyle(Theme.oceanDeep)
                .frame(maxWidth: .infinity, minHeight: 44)
            }
        }
        .themedCard()
    }
}

private struct LapRow: View {
    let leg: LapLeg
    let plan: RelayPlan
    let role: RunnerRole

    private var isFuelPoint: Bool {
        plan.fuelPoints.contains { $0.afterLapNumber == leg.lapNumber }
    }

    var body: some View {
        HStack {
            RoundedRectangle(cornerRadius: 2)
                .fill(role.accent)
                .frame(width: 4, height: 32)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text("Lap \(leg.lapNumber)")
                        .font(Theme.body(.subheadline, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    if isFuelPoint {
                        Image(systemName: "fork.knife")
                            .font(.caption)
                            .foregroundStyle(Theme.oceanDeep)
                            .accessibilityLabel("Fuel point")
                    }
                }
                if let runner = plan.runner(for: leg.runnerID) {
                    RunnerBadge(runner: runner, role: role)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(TimeFormatting.lapSplit(leg.splitSeconds))
                    .font(Theme.numeric(.subheadline, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                PaceLabel(lapSeconds: leg.splitSeconds, metersPerLap: plan.conditions.metersPerCountedLap)
                Text(TimeFormatting.clock(leg.cumulativeSeconds))
                    .font(Theme.numeric(.caption))
                    .foregroundStyle(Theme.driftwood)
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
    }
}
