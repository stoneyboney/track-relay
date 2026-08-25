import Charts
import SwiftUI

/// Bar chart of projected total laps as "my" laps-per-stint varies, with the
/// currently selected stint length called out.
struct StintSensitivityChart: View {
    let points: [StintSensitivityPoint]
    let currentStint: Int

    var body: some View {
        Chart(points) { point in
            BarMark(
                x: .value("Stint", point.stint),
                y: .value("Total laps", point.totalLaps)
            )
            .foregroundStyle(point.stint == currentStint ? Theme.ocean : Theme.oceanSoft)
            .annotation(position: .top) {
                Text("\(point.totalLaps)")
                    .font(Theme.numeric(.caption2, weight: point.stint == currentStint ? .bold : .regular))
                    .foregroundStyle(point.stint == currentStint ? Theme.oceanDeep : Theme.driftwood)
            }
        }
        .chartXScale(domain: (points.first?.stint ?? 1)...(points.last?.stint ?? 10))
        .chartXAxis {
            AxisMarks(values: points.map(\.stint)) { _ in
                AxisValueLabel()
                    .font(Theme.body(.caption2, weight: .semibold))
                    .foregroundStyle(Theme.driftwood)
            }
        }
        .chartYAxis(.hidden)
        .frame(height: 160)
        .accessibilityLabel("Total laps by your stint length, from \(points.first?.stint ?? 1) to \(points.last?.stint ?? 10) laps per turn")
    }
}
