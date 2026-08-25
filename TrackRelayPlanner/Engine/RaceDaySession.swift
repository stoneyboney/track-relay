import Foundation
import Observation

@Observable
final class RaceDaySession {
    let plan: RelayPlan
    private(set) var completedLegs: [LapLeg] = []
    private(set) var isRunning = false
    private(set) var isFinished = false
    private(set) var raceStartedAt: Date?

    var elapsedRaceSeconds: Double = 0

    init(plan: RelayPlan) {
        self.plan = plan
    }

    /// The very next planned leg — `plan.legs[completedLegs.count]` — not a
    /// hypothetical lap beyond the whole remaining plan.
    private var nextPlannedLeg: LapLeg? {
        guard completedLegs.count < plan.legs.count else { return nil }
        return plan.legs[completedLegs.count]
    }

    var nextRunnerID: UUID? {
        nextPlannedLeg?.runnerID
    }

    /// Clock time the next planned lap would take, including an exchange
    /// penalty if it hands off from the last completed leg.
    var nextLapTime: Double? {
        guard let nextPlannedLeg, let runner = plan.runner(for: nextPlannedLeg.runnerID) else { return nil }
        let consecutive: Int
        if completedLegs.last?.runnerID == nextPlannedLeg.runnerID {
            consecutive = RaceSimulator.countTrailingLaps(for: nextPlannedLeg.runnerID, in: completedLegs) + 1
        } else {
            consecutive = 1
        }
        let split = runner.lapTime(consecutiveLap: consecutive)
        let switching = completedLegs.last != nil && completedLegs.last?.runnerID != nextPlannedLeg.runnerID
        return split + (switching ? plan.exchangePenaltySeconds : 0)
    }

    var canStartAnotherLap: Bool {
        guard let nextLapTime else { return false }
        return elapsedRaceSeconds + nextLapTime <= RaceRules.durationSeconds
    }

    var currentRunnerID: UUID? {
        if isFinished { return completedLegs.last?.runnerID }
        if completedLegs.isEmpty { return plan.startingRunnerID }
        return nextRunnerID ?? completedLegs.last?.runnerID
    }

    var canCompleteLap: Bool {
        guard isRunning, !isFinished else { return false }
        guard completedLegs.count < plan.legs.count else { return false }
        guard let nextLapTime else { return false }
        let remaining = RaceRules.durationSeconds - elapsedRaceSeconds
        return remaining >= nextLapTime
    }

    /// Laps completed minus laps the plan expected to be done by now, at the
    /// live clock. Positive means ahead of plan, negative means behind.
    var lapsAheadOfPlan: Int {
        let expectedByNow = plan.legs.filter { $0.cumulativeSeconds <= elapsedRaceSeconds }.count
        return completedLegs.count - expectedByNow
    }

    func startRace() {
        guard !isRunning, !isFinished else { return }
        isRunning = true
        raceStartedAt = Date()
    }

    func updateElapsed(from date: Date) {
        guard isRunning, let raceStartedAt, !isFinished else { return }
        elapsedRaceSeconds = min(RaceRules.durationSeconds, date.timeIntervalSince(raceStartedAt))
        if elapsedRaceSeconds >= RaceRules.durationSeconds {
            finishRace()
        }
    }

    func completeLap(at date: Date = Date()) {
        guard canCompleteLap else { return }
        updateElapsed(from: date)

        let plannedLeg = plan.legs[completedLegs.count]
        let leg = LapLeg(
            lapNumber: plannedLeg.lapNumber,
            runnerID: plannedLeg.runnerID,
            splitSeconds: plannedLeg.splitSeconds,
            cumulativeSeconds: elapsedRaceSeconds
        )
        completedLegs.append(leg)

        if completedLegs.count >= plan.legs.count || !canStartAnotherLap {
            finishRace()
        }
    }

    func finishRace() {
        isRunning = false
        isFinished = true
        elapsedRaceSeconds = min(elapsedRaceSeconds, RaceRules.durationSeconds)
    }

    func reset() {
        completedLegs = []
        isRunning = false
        isFinished = false
        raceStartedAt = nil
        elapsedRaceSeconds = 0
    }
}
