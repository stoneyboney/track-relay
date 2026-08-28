import SwiftUI

#if os(macOS)
/// Compare multiple full, named setups side by side — total laps, longest
/// gap between a runner's turns, and fuel feed count. A deliberate,
/// sit-down-and-decide activity ("is a shorter cap actually worth it? what
/// does lane 1 change?"), not something the phone's single-live-setup model
/// needs.
struct ScenarioComparisonView: View {
    @Bindable var store: AppStore

    @State private var isPresentingSaveAlert = false
    @State private var newScenarioName = ""

    private struct ScenarioRow: Identifiable {
        var id: UUID { scenario.id }
        var scenario: SavedScenario
        var metrics: StrategyBuilder.ScenarioMetrics
    }

    private var rows: [ScenarioRow] {
        store.savedScenarios.map { scenario in
            ScenarioRow(scenario: scenario, metrics: StrategyBuilder.metrics(for: scenario.configuration))
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Saved scenarios")
                    .font(Theme.display(.title2))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Button {
                    isPresentingSaveAlert = true
                } label: {
                    Label("Save current setup…", systemImage: "plus.circle.fill")
                }
            }

            if rows.isEmpty {
                ContentUnavailableView {
                    Label("No saved scenarios", systemImage: "square.stack.3d.up")
                } description: {
                    Text("Save the current setup to start comparing alternatives.")
                }
            } else {
                Table(rows) {
                    TableColumn("Name") { row in
                        Text(row.scenario.name)
                    }
                    TableColumn("Laps") { row in
                        Text("\(row.metrics.totalLaps)")
                    }
                    TableColumn("Longest gap") { row in
                        Text(TimeFormatting.clock(row.metrics.longestGapSeconds))
                    }
                    TableColumn("Fuel feeds") { row in
                        Text("\(row.metrics.fuelFeedCount)")
                    }
                    TableColumn("") { row in
                        HStack(spacing: 12) {
                            Button("Load") {
                                store.loadScenario(row.scenario)
                            }
                            Button(role: .destructive) {
                                store.deleteScenario(row.scenario.id)
                            } label: {
                                Image(systemName: "trash")
                            }
                        }
                    }
                }
            }
        }
        .padding()
        .background(Theme.sand.ignoresSafeArea())
        .navigationTitle("Scenarios")
        .alert("Save current setup", isPresented: $isPresentingSaveAlert) {
            TextField("Name", text: $newScenarioName)
            Button("Save") {
                let name = newScenarioName.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty else { return }
                store.saveCurrentAsScenario(name: name)
                newScenarioName = ""
            }
            Button("Cancel", role: .cancel) {
                newScenarioName = ""
            }
        }
    }
}
#endif
