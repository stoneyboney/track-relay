import Foundation

enum RaceSimulator {
    /// Simulates the full 10,000 s race from a lap-by-lap assignment sequence.
    static func simulate(
        runnerA: Runner,
        runnerB: Runner,
        startingRunnerID: UUID,
        conditions: RaceConditions,
        lapRunnerIDs: [UUID]
    ) -> RaceSimulationResult {
        simulateProgressive(
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: startingRunnerID,
            conditions: conditions,
            completedLegs: [],
            pendingLapRunnerIDs: lapRunnerIDs
        )
    }

    /// Simulates from an existing partial race state plus optional upcoming laps.
    static func simulateProgressive(
        runnerA: Runner,
        runnerB: Runner,
        startingRunnerID: UUID,
        conditions: RaceConditions,
        completedLegs: [LapLeg],
        pendingLapRunnerIDs: [UUID]
    ) -> RaceSimulationResult {
        let runners = [runnerA, runnerB]
        let availableSeconds = conditions.availableSeconds
        var elapsed = completedLegs.last?.cumulativeSeconds ?? 0
        var legs = completedLegs
        var consecutiveByRunner: [UUID: Int] = [:]

        // Cumulative durability decay is a function of each runner's own
        // running time across the whole race, so resuming mid-race has to
        // recover how much running each of them has already done — not just
        // how deep into the current stint they are.
        var runningSecondsByRunner: [UUID: Double] = [:]
        for runner in runners {
            consecutiveByRunner[runner.id] = 0
            runningSecondsByRunner[runner.id] = 0
        }
        for leg in completedLegs {
            runningSecondsByRunner[leg.runnerID, default: 0] += leg.splitSeconds
        }

        if let last = completedLegs.last {
            consecutiveByRunner[last.runnerID, default: 0] = countTrailingLaps(for: last.runnerID, in: completedLegs)
            let otherID = runners.first { $0.id != last.runnerID }?.id
            if let otherID {
                consecutiveByRunner[otherID] = 0
            }
        }

        var previousRunnerID: UUID? = completedLegs.last?.runnerID
        var lapNumber = completedLegs.count

        // Scanned over completed + pending together, not pending alone: a
        // stint can straddle that boundary (mid-race resume, or a
        // recommendation search that continues a stint already underway —
        // see ObservedPaceEstimator), same reason `countTrailingLaps` looks
        // at the full history rather than just what's left to simulate.
        let combinedRunnerIDs = completedLegs.map(\.runnerID) + pendingLapRunnerIDs
        let stints = stintLengths(for: combinedRunnerIDs)

        for (pendingIndex, runnerID) in pendingLapRunnerIDs.enumerated() {
            guard runners.contains(where: { $0.id == runnerID }) else { continue }

            let consecutive: Int
            if previousRunnerID == runnerID {
                consecutive = (consecutiveByRunner[runnerID] ?? 0) + 1
            } else {
                consecutive = 1
            }

            guard let runner = runners.first(where: { $0.id == runnerID }) else { continue }
            let split = runner.lapTime(
                consecutiveLap: consecutive,
                plannedStintLaps: stints[completedLegs.count + pendingIndex],
                accumulatedRunningSeconds: runningSecondsByRunner[runnerID] ?? 0,
                conditions: conditions
            )

            let switching = previousRunnerID != nil && previousRunnerID != runnerID
            let exchangePenalty = switching ? conditions.exchange.totalSeconds : 0

            // A lap only counts if the full lap (and exchange) finishes before the clock hits 10,000 s.
            if elapsed + split + exchangePenalty > availableSeconds {
                break
            }

            elapsed += split + exchangePenalty
            lapNumber += 1

            let leg = LapLeg(
                lapNumber: lapNumber,
                runnerID: runnerID,
                splitSeconds: split,
                cumulativeSeconds: elapsed
            )
            legs.append(leg)

            // Only running time accrues here. Time spent standing at the
            // exchange deliberately does not count toward durability decay.
            runningSecondsByRunner[runnerID, default: 0] += split

            for id in consecutiveByRunner.keys {
                if id == runnerID {
                    consecutiveByRunner[id] = consecutive
                } else {
                    consecutiveByRunner[id] = 0
                }
            }

            previousRunnerID = runnerID
        }

        let secondsRemaining = max(0, availableSeconds - elapsed)
        let nextRunnerID = pendingLapRunnerIDs.dropFirst(max(0, legs.count - completedLegs.count)).first
            ?? legs.last.map { last in
                runners.first { $0.id != last.runnerID }?.id ?? last.runnerID
            }

        var nextLapTime: Double?
        var canStart = false

        if let nextRunnerID,
           let runner = runners.first(where: { $0.id == nextRunnerID }) {
            let consecutive: Int
            if legs.last?.runnerID == nextRunnerID {
                consecutive = (consecutiveByRunner[nextRunnerID] ?? 0) + 1
            } else {
                consecutive = 1
            }
            // `legs.count` is where this hypothetical lap would land in
            // `combinedRunnerIDs`. That only lines up with `stints` when the
            // lookahead is actually the next entry of `pendingLapRunnerIDs`
            // (the normal case) rather than the synthetic "ran out of plan,
            // guess the other runner" fallback above — in which case there is
            // genuinely no planned stint length to report, so fall back to 1
            // rather than read past the array or read the wrong runner's run.
            let lookaheadIndex = legs.count
            let nextStintLaps = (lookaheadIndex < stints.count && combinedRunnerIDs[lookaheadIndex] == nextRunnerID)
                ? stints[lookaheadIndex]
                : 1
            let split = runner.lapTime(
                consecutiveLap: consecutive,
                plannedStintLaps: nextStintLaps,
                accumulatedRunningSeconds: runningSecondsByRunner[nextRunnerID] ?? 0,
                conditions: conditions
            )
            let switching = legs.last?.runnerID != nil && legs.last?.runnerID != nextRunnerID
            let exchangePenalty = switching ? conditions.exchange.totalSeconds : 0
            nextLapTime = split + exchangePenalty
            canStart = elapsed + split + exchangePenalty <= availableSeconds
        }

        return RaceSimulationResult(
            legs: legs,
            totalLaps: legs.count,
            totalMeters: legs.count * RaceRules.lapMeters,
            elapsedSeconds: elapsed,
            secondsRemaining: secondsRemaining,
            nextLapTime: nextLapTime,
            nextRunnerID: nextRunnerID,
            canStartAnotherLap: canStart
        )
    }

    /// Length of the runner's current unbroken streak of laps, counting back
    /// from the end of `legs`.
    ///
    /// The *within-stint* fatigue term resets whenever a runner comes off the
    /// track, so resuming mid-race — or looking ahead to the next lap — has to
    /// recover how deep into their current stint they already are. Note this
    /// governs only the small term; cumulative durability decay is tracked
    /// separately and does not reset here.
    static func countTrailingLaps(for runnerID: UUID, in legs: [LapLeg]) -> Int {
        var count = 0
        for leg in legs.reversed() {
            if leg.runnerID == runnerID {
                count += 1
            } else {
                break
            }
        }
        return count
    }

    /// For each lap in `runnerIDs`, the total length of the unbroken run of
    /// the same runner it belongs to — the *planned* stint length, not the
    /// position within it. Companion to `countTrailingLaps`, which looks
    /// backward from the end of a partial race; this classifies every lap in
    /// a known sequence in one forward pass.
    ///
    /// Achievable pace now depends on stint length (`Runner.stintPaceSeconds`),
    /// so every caller of `Runner.lapTime` needs this to know which stint a
    /// given lap belongs to — not just how deep into it that lap is.
    static func stintLengths(for runnerIDs: [UUID]) -> [Int] {
        guard !runnerIDs.isEmpty else { return [] }
        var lengths = [Int](repeating: 0, count: runnerIDs.count)
        var runStart = 0
        for index in 1...runnerIDs.count {
            let runEnded = index == runnerIDs.count || runnerIDs[index] != runnerIDs[runStart]
            if runEnded {
                let length = index - runStart
                for j in runStart..<index { lengths[j] = length }
                runStart = index
            }
        }
        return lengths
    }
}
