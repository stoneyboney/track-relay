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
        .background(Theme.sand.ignoresSafeArea())
        .navigationTitle("Race day")
        .onReceive(timer) { date in
            session.updateElapsed(from: date)
        }
    }

    private var clockCard: some View {
        VStack(spacing: 8) {
            Text("Race clock")
                .font(Theme.body(.subheadline))
                .foregroundStyle(Theme.inkSoft)
            Text(TimeFormatting.clock(raceClockElapsed))
                .font(Theme.numeric(.largeTitle, weight: .bold))
                .foregroundStyle(Theme.ink)
            Text("Remaining: \(TimeFormatting.clock(raceClockRemaining))")
                .font(Theme.body(.title3))
                .foregroundStyle(session.isFinished ? Theme.driftwood : Theme.inkSoft)
        }
        .frame(maxWidth: .infinity)
        .themedCard()
    }

    private var runnerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("On track now")
                .font(Theme.body(.subheadline))
                .foregroundStyle(Theme.inkSoft)
            if let runner = currentRunner {
                RunnerBadge(runner: runner, role: plan.role(for: runner.id))
                    .font(.title2)
            }
            Text("Lap \(session.completedLegs.count + (session.isFinished ? 0 : 1)) of \(plan.legs.count)")
                .font(Theme.display(.title3))
                .foregroundStyle(Theme.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themedCard()
    }

    private var exchangeCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            if session.canStartAnotherLap, let next = nextRunner, next.id != currentRunner?.id {
                Label("After this lap: exchange at back straight", systemImage: "arrow.left.arrow.right")
                    .foregroundStyle(Theme.ink)
                RunnerBadge(runner: next, role: plan.role(for: next.id))
            } else if !session.canStartAnotherLap {
                Label("Not enough time for another full lap", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(Theme.clay)
                Text("Partial laps do not count. Do not start another lap.")
                    .font(Theme.body(.footnote))
                    .foregroundStyle(Theme.inkSoft)
            } else {
                Label("Stay on same runner — no exchange this lap", systemImage: "figure.run")
                    .foregroundStyle(Theme.ink)
            }
            if let need = session.nextLapTime {
                Text("Need \(TimeFormatting.lapSplit(need)) for a counted lap.")
                    .font(Theme.body(.footnote))
                    .foregroundStyle(Theme.driftwood)
            }
        }
        .font(Theme.body(.body, weight: .semibold))
        .frame(maxWidth: .infinity, alignment: .leading)
        .themedCard()
    }

    private var actionButtons: some View {
        VStack(spacing: 12) {
            if !session.isRunning && !session.isFinished {
                Button {
                    session.startRace()
                } label: {
                    Text("Start race")
                        .font(Theme.body(.body, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(Theme.oceanMid, in: RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            if session.isRunning {
                Button {
                    session.completeLap()
                } label: {
                    Text("Lap complete")
                        .font(Theme.body(.title3, weight: .bold))
                        .foregroundStyle(canCompleteLap ? Theme.ink : Theme.driftwood)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 20)
                        .background(canCompleteLap ? Theme.sun : Theme.sand, in: RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(!canCompleteLap)

                Button {
                    session.finishRace()
                } label: {
                    Text("End race")
                        .font(Theme.body(.subheadline, weight: .semibold))
                        .foregroundStyle(Theme.clay)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Theme.paper, in: RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous)
                                .stroke(Theme.clay.opacity(0.4), lineWidth: 1.5)
                        )
                }
                .buttonStyle(.plain)
            }

            if session.isFinished {
                Button {
                    session.reset()
                } label: {
                    Text("Reset race")
                        .font(Theme.body(.subheadline, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Theme.paper, in: RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous)
                                .stroke(Theme.sand, lineWidth: 2)
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var progressCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Completed: \(session.completedLegs.count) laps · \(TimeFormatting.distance(kilometers: Double(session.completedLegs.count * RaceRules.lapMeters) / 1000))")
                .font(Theme.body(.body, weight: .medium))
                .foregroundStyle(Theme.ink)
            if let last = session.completedLegs.last {
                Text("Last split: \(TimeFormatting.lapSplit(last.splitSeconds)) at \(TimeFormatting.clock(last.cumulativeSeconds))")
                    .font(Theme.numeric(.footnote))
                    .foregroundStyle(Theme.driftwood)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themedCard()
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
        guard let id = session.nextRunnerID else { return nil }
        return plan.runner(for: id)
    }

    private var canCompleteLap: Bool {
        session.canCompleteLap
    }
}
