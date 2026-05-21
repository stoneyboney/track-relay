import SwiftUI

struct RaceDayView: View {
    @Bindable var session: RaceDaySession
    let plan: RelayPlan

    private let timer = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                clockCard
                runnerCard
                exchangeCard
                actionButtons
                progressCard
            }
            .padding()
        }
        .navigationTitle("Race Day")
        .onReceive(timer) { date in
            session.updateElapsed(from: date)
        }
    }

    private var clockCard: some View {
        VStack(spacing: 8) {
            Text("Race clock")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(TimeFormatting.clock(raceClockElapsed))
                .font(.system(size: 44, weight: .bold, design: .rounded))
                .monospacedDigit()
            Text("Remaining: \(TimeFormatting.clock(raceClockRemaining))")
                .font(.title3)
                .foregroundStyle(session.isFinished ? .secondary : .primary)
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    private var runnerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("On track now")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if let runner = currentRunner {
                RunnerBadge(runner: runner, color: runner.id == plan.runnerA.id ? .blue : .green)
                    .font(.title2)
            }
            Text("Lap \(session.completedLegs.count + (session.isFinished ? 0 : 1)) of \(plan.legs.count)")
                .font(.headline)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    private var exchangeCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            if session.simulation.canStartAnotherLap, let next = nextRunner, next.id != currentRunner?.id {
                Label("After this lap: exchange at back straight", systemImage: "arrow.left.arrow.right")
                RunnerBadge(runner: next, color: next.id == plan.runnerA.id ? .blue : .green)
            } else if !session.simulation.canStartAnotherLap {
                Label("Not enough time for another full lap", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Text("Partial laps do not count. Do not start another lap.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                Label("Stay on same runner — no exchange this lap", systemImage: "figure.run")
            }
            if let need = session.simulation.nextLapTime {
                Text("Need \(TimeFormatting.lapSplit(need)) for a counted lap.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    private var actionButtons: some View {
        VStack(spacing: 12) {
            if !session.isRunning && !session.isFinished {
                Button("Start race") {
                    session.startRace()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }

            if session.isRunning {
                Button("Lap complete") {
                    session.completeLap()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(!canCompleteLap)

                Button("End race") {
                    session.finishRace()
                }
                .buttonStyle(.bordered)
            }

            if session.isFinished {
                Button("Reset race") {
                    session.reset()
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private var progressCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Completed: \(session.completedLegs.count) laps · \(TimeFormatting.distance(kilometers: Double(session.completedLegs.count * RaceRules.lapMeters) / 1000))")
            if let last = session.completedLegs.last {
                Text("Last split: \(TimeFormatting.lapSplit(last.splitSeconds)) at \(TimeFormatting.clock(last.cumulativeSeconds))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    private var raceClockElapsed: Double {
        session.isRunning || session.isFinished ? session.elapsedRaceSeconds : 0
    }

    private var raceClockRemaining: Double {
        max(0, RaceRules.durationSeconds - raceClockElapsed)
    }

    private var currentRunner: Runner? {
        guard let id = session.currentRunnerID else { return nil }
        return plan.runner(for: id)
    }

    private var nextRunner: Runner? {
        guard let id = session.simulation.nextRunnerID else { return nil }
        return plan.runner(for: id)
    }

    private var canCompleteLap: Bool {
        session.canCompleteLap
    }
}
