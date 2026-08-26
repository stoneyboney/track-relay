import Foundation

enum RaceSimulator {
    /// Simulates the full 10,000 s race from a lap-by-lap assignment sequence.
    static func simulate(
        runnerA: Runner,
        runnerB: Runner,
        startingRunnerID: UUID,
        exchangePenaltySeconds: Double,
        lapRunnerIDs: [UUID]
    ) -> RaceSimulationResult {
        simulateProgressive(
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: startingRunnerID,
            exchangePenaltySeconds: exchangePenaltySeconds,
            completedLegs: [],
            pendingLapRunnerIDs: lapRunnerIDs
        )
    }

    /// Simulates from an existing partial race state plus optional upcoming laps.
    static func simulateProgressive(
        runnerA: Runner,
        runnerB: Runner,
        startingRunnerID: UUID,
        exchangePenaltySeconds: Double,
        completedLegs: [LapLeg],
        pendingLapRunnerIDs: [UUID]
    ) -> RaceSimulationResult {
        // Clamp once at the boundary: a negative penalty would hand time back
        // on every exchange. Runner paces are clamped by `Runner.lapTime`.
        let exchangePenaltySeconds = RaceRules.effectiveExchangePenalty(exchangePenaltySeconds)
        let runners = [runnerA, runnerB]
        var elapsed = completedLegs.last?.cumulativeSeconds ?? 0
        var legs = completedLegs
        var consecutiveByRunner: [UUID: Int] = [:]
        for runner in runners {
            consecutiveByRunner[runner.id] = 0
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

        for runnerID in pendingLapRunnerIDs {
            guard runners.contains(where: { $0.id == runnerID }) else { continue }

            let consecutive: Int
            if previousRunnerID == runnerID {
                consecutive = (consecutiveByRunner[runnerID] ?? 0) + 1
            } else {
                consecutive = 1
            }

            guard let runner = runners.first(where: { $0.id == runnerID }) else { continue }
            let split = runner.lapTime(consecutiveLap: consecutive)

            let switching = previousRunnerID != nil && previousRunnerID != runnerID
            let exchangePenalty = switching ? exchangePenaltySeconds : 0

            // A lap only counts if the full lap (and exchange) finishes before the clock hits 10,000 s.
            if elapsed + split + exchangePenalty > RaceRules.durationSeconds {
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

            for id in consecutiveByRunner.keys {
                if id == runnerID {
                    consecutiveByRunner[id] = consecutive
                } else {
                    consecutiveByRunner[id] = 0
                }
            }

            previousRunnerID = runnerID
        }

        let secondsRemaining = max(0, RaceRules.durationSeconds - elapsed)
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
            let split = runner.lapTime(consecutiveLap: consecutive)
            let switching = legs.last?.runnerID != nil && legs.last?.runnerID != nextRunnerID
            let exchangePenalty = switching ? exchangePenaltySeconds : 0
            nextLapTime = split + exchangePenalty
            canStart = elapsed + split + exchangePenalty <= RaceRules.durationSeconds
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
    /// Fatigue is modelled per *consecutive* lap and resets whenever a runner
    /// comes off the track, so resuming mid-race — or looking ahead to the next
    /// lap — has to recover how deep into their current stint they already are.
    /// Without this, a runner six laps into a block would be priced as if they
    /// were fresh.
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
}
