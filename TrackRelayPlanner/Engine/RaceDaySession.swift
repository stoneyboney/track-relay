import Foundation
import Observation

@Observable
final class RaceDaySession {
    let plan: RelayPlan
    private(set) var completedLegs: [LapLeg] = []
    private(set) var isRunning = false
    private(set) var isFinished = false
    private(set) var raceStartedAt: Date?
    private(set) var fuelLog: [FuelEntry] = []
    private(set) var dismissedFuelPointIDs: Set<UUID> = []

    var elapsedRaceSeconds: Double = 0

    /// Called after any change worth persisting (race started, lap logged,
    /// race finished or reset). Set by `AppStore` so a lap survives an app
    /// kill the moment it's logged, without views knowing about storage.
    @ObservationIgnored var onStateChange: (() -> Void)?

    init(plan: RelayPlan) {
        self.plan = plan
    }

    // MARK: - Persistence

    var snapshot: RaceDaySessionSnapshot {
        RaceDaySessionSnapshot(
            plan: plan,
            completedLegs: completedLegs,
            fuelLog: fuelLog,
            dismissedFuelPointIDs: dismissedFuelPointIDs,
            isRunning: isRunning,
            isFinished: isFinished,
            raceStartedAt: raceStartedAt,
            finalElapsedSeconds: isFinished ? elapsedRaceSeconds : nil
        )
    }

    /// Rebuilds a session from a snapshot, recomputing the race clock from the
    /// stored wall-clock start rather than trusting a persisted counter — time
    /// that passed while the app was suspended or terminated still counts.
    ///
    /// Returns nil for an unrecognized schema version, so a stale file degrades
    /// to a fresh start instead of half-restoring.
    convenience init?(snapshot: RaceDaySessionSnapshot, now: Date = Date()) {
        guard snapshot.schemaVersion == SnapshotSchema.current else { return nil }
        self.init(plan: snapshot.plan)

        completedLegs = snapshot.completedLegs
        fuelLog = snapshot.fuelLog
        dismissedFuelPointIDs = snapshot.dismissedFuelPointIDs
        isRunning = snapshot.isRunning
        isFinished = snapshot.isFinished
        raceStartedAt = snapshot.raceStartedAt

        if snapshot.isFinished {
            elapsedRaceSeconds = min(snapshot.finalElapsedSeconds ?? 0, RaceRules.durationSeconds)
        } else if let startedAt = snapshot.raceStartedAt, snapshot.isRunning {
            elapsedRaceSeconds = min(RaceRules.durationSeconds, now.timeIntervalSince(startedAt))
            // The 10,000 s may have run out while the app was dead. Close the
            // race out with the laps that were actually logged rather than
            // resuming a race whose clock already expired.
            if elapsedRaceSeconds >= RaceRules.durationSeconds {
                finishRace()
            }
        } else {
            elapsedRaceSeconds = 0
        }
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
        let plannedStintLaps = RaceSimulator.stintLengths(for: plan.legs.map(\.runnerID))[completedLegs.count]
        let split = runner.lapTime(
            consecutiveLap: consecutive,
            plannedStintLaps: plannedStintLaps,
            accumulatedRunningSeconds: completedLegs
                .filter { $0.runnerID == runner.id }
                .reduce(0) { $0 + $1.splitSeconds },
            conditions: plan.conditions
        )
        let switching = completedLegs.last != nil && completedLegs.last?.runnerID != nextPlannedLeg.runnerID
        return split + (switching ? plan.conditions.exchange.totalSeconds : 0)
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

    /// Where the race actually finishes if the rest of it continues at
    /// today's observed pace, blended against the pre-race plan. Recomputed
    /// on every access rather than cached — cheap (one simulation pass over
    /// at most a few hundred laps) and it means the display can never go
    /// stale after a lap is logged.
    var liveProjection: ObservedPaceEstimator.LiveProjection {
        ObservedPaceEstimator.project(plan: plan, completedLegs: completedLegs)
    }

    // MARK: - Fuelling

    /// The fuel point attached to the lap just completed, if it hasn't
    /// already been logged or dismissed. `nil` most of the time — only a
    /// handful of laps in the whole race are fuel points at all.
    var nextFuelPoint: FuelPoint? {
        guard let last = completedLegs.last else { return nil }
        return plan.fuelPoints.first { point in
            point.afterLapNumber == last.lapNumber
                && !dismissedFuelPointIDs.contains(point.id)
                && !fuelLog.contains { entry in entry.fuelPointID == point.id }
        }
    }

    /// Confirms the scheduled dose was taken. One tap records the point's own
    /// target as the amount logged — see `FuelEntry`'s doc comment for why
    /// there's no separate quantity entry.
    func logFuel(_ point: FuelPoint) {
        guard !fuelLog.contains(where: { $0.fuelPointID == point.id }) else { return }
        fuelLog.append(FuelEntry(
            id: UUID(),
            fuelPointID: point.id,
            carbsGrams: point.targetCarbsGrams,
            fluidMl: point.targetFluidMl,
            raceElapsedSeconds: elapsedRaceSeconds
        ))
        onStateChange?()
    }

    /// One-tap dismissal. Never blocks `completeLap` — a dismissed or
    /// unactioned fuel point simply stops being `nextFuelPoint` once its lap
    /// is behind you.
    func dismissFuelPoint(_ point: FuelPoint) {
        guard !dismissedFuelPointIDs.contains(point.id) else { return }
        dismissedFuelPointIDs.insert(point.id)
        onStateChange?()
    }

    var cumulativeCarbsGrams: Double {
        fuelLog.reduce(0) { $0 + $1.carbsGrams }
    }

    var cumulativeFluidMl: Double {
        fuelLog.reduce(0) { $0 + $1.fluidMl }
    }

    /// What the target rate implies for *elapsed race time so far* — the
    /// useful comparison for "am I on pace," as opposed to the fixed
    /// whole-race total in `plan.fuelPlan`.
    var targetCarbsGramsToNow: Double {
        plan.fuelPlan.carbsPerHourGrams * (elapsedRaceSeconds / 3600)
    }

    var targetFluidMlToNow: Double {
        plan.fuelPlan.fluidMlPerHour * (elapsedRaceSeconds / 3600)
    }

    func startRace() {
        guard !isRunning, !isFinished else { return }
        isRunning = true
        raceStartedAt = Date()
        onStateChange?()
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

        // The runner for this lap still comes from the plan's rotation — race
        // day doesn't let you log an arbitrary runner — but the *time* is real.
        // This used to store the planned split unconditionally, which meant
        // measured pace was never retained anywhere: `cumulativeSeconds` held
        // real wall-clock time but `splitSeconds` held a number from before the
        // race started. Nothing could ever be fitted from that.
        let plannedLeg = plan.legs[completedLegs.count]
        let previousCumulative = completedLegs.last?.cumulativeSeconds ?? 0
        let switching = completedLegs.last != nil && completedLegs.last?.runnerID != plannedLeg.runnerID
        let handoffCost = switching ? plan.conditions.exchange.totalSeconds : 0
        // The gap between two taps includes the handoff if one happened; strip
        // it out so `splitSeconds` means the same thing here as everywhere
        // else in the engine — this runner's own running time.
        let measuredSplit = max(0, (elapsedRaceSeconds - previousCumulative) - handoffCost)

        let leg = LapLeg(
            lapNumber: plannedLeg.lapNumber,
            runnerID: plannedLeg.runnerID,
            splitSeconds: measuredSplit,
            cumulativeSeconds: elapsedRaceSeconds
        )
        completedLegs.append(leg)

        if completedLegs.count >= plan.legs.count || !canStartAnotherLap {
            finishRace()
        } else {
            onStateChange?()
        }
    }

    func finishRace() {
        isRunning = false
        isFinished = true
        elapsedRaceSeconds = min(elapsedRaceSeconds, RaceRules.durationSeconds)
        onStateChange?()
    }

    func reset() {
        completedLegs = []
        fuelLog = []
        dismissedFuelPointIDs = []
        isRunning = false
        isFinished = false
        raceStartedAt = nil
        elapsedRaceSeconds = 0
        onStateChange?()
    }
}
