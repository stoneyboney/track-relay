import SwiftUI

struct PlanReviewView: View {
    let plan: RelayPlan
    @State private var showAllLaps = false

    private let runnerAColor = Color.blue
    private let runnerBColor = Color.green

    var body: some View {
        List {
            Section("Summary") {
                LabeledContent("Total laps", value: "\(plan.legs.count)")
                BaselineDeltaBadge(totalLaps: plan.legs.count)
                LabeledContent("Distance", value: TimeFormatting.distance(kilometers: Double(plan.legs.count * RaceRules.lapMeters) / 1000))
                LabeledContent("Strategy", value: plan.strategyKind.label)
                if plan.strategyKind == .fixedBlocks {
                    LabeledContent("Blocks", value: "A×\(plan.blockSizeA), B×\(plan.blockSizeB)")
                }
                if let last = plan.legs.last {
                    LabeledContent("Final legal lap ends at", value: TimeFormatting.clock(last.cumulativeSeconds))
                }
            }

            Section("Exchange rule") {
                Label("Handoffs only on the back straight after a full lap", systemImage: "arrow.triangle.swap")
                Label("Partial laps do not count", systemImage: "xmark.circle")
            }

            Section("Lap plan") {
                let visible = showAllLaps ? plan.legs : Array(plan.legs.prefix(20))
                ForEach(visible) { leg in
                    LapRow(leg: leg, plan: plan, color: color(for: leg.runnerID))
                }
                if plan.legs.count > 20 {
                    Button(showAllLaps ? "Show fewer" : "Show all \(plan.legs.count) laps") {
                        showAllLaps.toggle()
                    }
                }
            }
        }
        .navigationTitle("Race Plan")
    }

    private func color(for runnerID: UUID) -> Color {
        runnerID == plan.runnerA.id ? runnerAColor : runnerBColor
    }
}

private struct LapRow: View {
    let leg: LapLeg
    let plan: RelayPlan
    let color: Color

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("Lap \(leg.lapNumber)")
                    .font(.headline)
                if let runner = plan.runner(for: leg.runnerID) {
                    RunnerBadge(runner: runner, color: color)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                Text(TimeFormatting.lapSplit(leg.splitSeconds))
                    .font(.subheadline.monospacedDigit())
                Text(TimeFormatting.clock(leg.cumulativeSeconds))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}
