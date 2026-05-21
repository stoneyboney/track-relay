import SwiftUI

struct SetupView: View {
    @Bindable var store: AppStore

    var body: some View {
        Form {
            Section {
                Text("10,000 second team relay on a 400 m track. Only full laps count. Exchange on the back straight.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                TrackExchangeDiagram()
                    .frame(height: 120)
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
            }

            Section("Runner A") {
                TextField("Name", text: $store.runnerA.name)
                LapTimeField(title: "Lap time", seconds: $store.runnerA.baseLapSeconds)
                FatigueField(seconds: $store.runnerA.fatiguePerExtraLapSeconds)
            }

            Section("Runner B") {
                TextField("Name", text: $store.runnerB.name)
                LapTimeField(title: "Lap time", seconds: $store.runnerB.baseLapSeconds)
                FatigueField(seconds: $store.runnerB.fatiguePerExtraLapSeconds)
            }

            Section("Race setup") {
                Picker("Who starts?", selection: startingRunnerBinding) {
                    Text(store.runnerA.name).tag(store.runnerA.id)
                    Text(store.runnerB.name).tag(store.runnerB.id)
                }
                Stepper(
                    "Exchange penalty: \(TimeFormatting.lapSplit(store.exchangePenaltySeconds))",
                    value: $store.exchangePenaltySeconds,
                    in: 0...5,
                    step: 0.5
                )
            }

            Section("Quick preview") {
                let preview = store.previewSimulation()
                LabeledContent("Projected laps", value: "\(preview.totalLaps)")
                LabeledContent("Distance", value: TimeFormatting.distance(kilometers: preview.totalKilometers))
                LabeledContent("Clock used", value: TimeFormatting.clock(preview.elapsedSeconds))
            }
        }
        .navigationTitle("Team Setup")
    }

    private var startingRunnerBinding: Binding<UUID> {
        Binding(
            get: { store.effectiveStartingRunnerID },
            set: { store.startingRunnerID = $0 }
        )
    }
}

private struct LapTimeField: View {
    let title: String
    @Binding var seconds: Double

    var body: some View {
        Stepper(
            "\(title): \(TimeFormatting.lapSplit(seconds))",
            value: $seconds,
            in: 45...180,
            step: 0.5
        )
    }
}

private struct FatigueField: View {
    @Binding var seconds: Double

    var body: some View {
        Stepper(
            "Fatigue per extra lap: +\(TimeFormatting.lapSplit(seconds))",
            value: $seconds,
            in: 0...15,
            step: 0.5
        )
    }
}
