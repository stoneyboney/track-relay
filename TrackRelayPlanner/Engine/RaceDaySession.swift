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

    var simulation: RaceSimulationResult {
        RaceSimulator.simulateProgressive(
            runnerA: plan.runnerA,
            runnerB: plan.runnerB,
            startingRunnerID: plan.startingRunnerID,
            exchangePenaltySeconds: plan.exchangePenaltySeconds,
            completedLegs: completedLegs,
            pendingLapRunnerIDs: remainingPlannedRunnerIDs
        )
    }

    var currentRunnerID: UUID? {
        if isFinished { return completedLegs.last?.runnerID }
        if completedLegs.isEmpty { return plan.startingRunnerID }
        return simulation.nextRunnerID ?? completedLegs.last?.runnerID
    }

    var canCompleteLap: Bool {
        guard isRunning, !isFinished else { return false }
        guard completedLegs.count < plan.legs.count else { return false }
        guard let nextLapTime = simulation.nextLapTime else { return false }
        let remaining = RaceRules.durationSeconds - elapsedRaceSeconds
        return remaining >= nextLapTime
    }

    private var remainingPlannedRunnerIDs: [UUID] {
        Array(plan.legs.dropFirst(completedLegs.count).map(\.runnerID))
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

        if completedLegs.count >= plan.legs.count || !canCompleteAnotherLapAfterCompletion {
            finishRace()
        }
    }

    private var canCompleteAnotherLapAfterCompletion: Bool {
        let pending = RaceSimulator.simulateProgressive(
            runnerA: plan.runnerA,
            runnerB: plan.runnerB,
            startingRunnerID: plan.startingRunnerID,
            exchangePenaltySeconds: plan.exchangePenaltySeconds,
            completedLegs: completedLegs,
            pendingLapRunnerIDs: remainingPlannedRunnerIDs
        )
        guard let nextLapTime = pending.nextLapTime else { return false }
        return (RaceRules.durationSeconds - elapsedRaceSeconds) >= nextLapTime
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
