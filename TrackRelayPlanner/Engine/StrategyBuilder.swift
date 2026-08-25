import Foundation

enum StrategyBuilder {
    static func buildLapSequence(
        runnerA: Runner,
        runnerB: Runner,
        startingRunnerID: UUID,
        exchangePenaltySeconds: Double,
        strategy: StrategyKind,
        blockSizeA: Int,
        blockSizeB: Int,
        manualLapRunnerIDs: [UUID] = []
    ) -> [UUID] {
        switch strategy {
        case .manual:
            return manualLapRunnerIDs
        case .alternateEveryLap:
            return alternateSequence(
                runnerA: runnerA,
                runnerB: runnerB,
                startingRunnerID: startingRunnerID,
                exchangePenaltySeconds: exchangePenaltySeconds
            )
        case .fixedBlocks:
            return blockSequence(
                runnerA: runnerA,
                runnerB: runnerB,
                startingRunnerID: startingRunnerID,
                blockSizeA: max(1, blockSizeA),
                blockSizeB: max(1, blockSizeB)
            )
        case .optimized:
            return optimizedSequence(
                runnerA: runnerA,
                runnerB: runnerB,
                startingRunnerID: startingRunnerID,
                exchangePenaltySeconds: exchangePenaltySeconds
            )
        }
    }

    static func optimize(
        runnerA: Runner,
        runnerB: Runner,
        startingRunnerID: UUID,
        exchangePenaltySeconds: Double
    ) -> (strategy: StrategyKind, blockSizeA: Int, blockSizeB: Int, result: RaceSimulationResult) {
        var bestResult: RaceSimulationResult?
        var bestStrategy: StrategyKind = .alternateEveryLap
        var bestBlockA = 1
        var bestBlockB = 1

        let alternate = alternateSequence(
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: startingRunnerID,
            exchangePenaltySeconds: exchangePenaltySeconds
        )
        let alternateResult = RaceSimulator.simulate(
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: startingRunnerID,
            exchangePenaltySeconds: exchangePenaltySeconds,
            lapRunnerIDs: alternate
        )
        bestResult = alternateResult
        bestStrategy = .alternateEveryLap

        for blockA in 1...6 {
            for blockB in 1...6 {
                let sequence = blockSequence(
                    runnerA: runnerA,
                    runnerB: runnerB,
                    startingRunnerID: startingRunnerID,
                    blockSizeA: blockA,
                    blockSizeB: blockB
                )
                let result = RaceSimulator.simulate(
                    runnerA: runnerA,
                    runnerB: runnerB,
                    startingRunnerID: startingRunnerID,
                    exchangePenaltySeconds: exchangePenaltySeconds,
                    lapRunnerIDs: sequence
                )
                if isBetter(result, than: bestResult) {
                    bestResult = result
                    bestStrategy = .fixedBlocks
                    bestBlockA = blockA
                    bestBlockB = blockB
                }
            }
        }

        let greedy = greedySequence(
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: startingRunnerID,
            exchangePenaltySeconds: exchangePenaltySeconds
        )
        let greedyResult = RaceSimulator.simulate(
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: startingRunnerID,
            exchangePenaltySeconds: exchangePenaltySeconds,
            lapRunnerIDs: greedy
        )
        if isBetter(greedyResult, than: bestResult) {
            bestResult = greedyResult
            bestStrategy = .optimized
            bestBlockA = 1
            bestBlockB = 1
        }

        return (
            bestStrategy,
            bestBlockA,
            bestBlockB,
            bestResult ?? alternateResult
        )
    }

    static func makePlan(
        runnerA: Runner,
        runnerB: Runner,
        startingRunnerID: UUID,
        exchangePenaltySeconds: Double,
        strategy: StrategyKind,
        blockSizeA: Int,
        blockSizeB: Int,
        manualLapRunnerIDs: [UUID] = []
    ) -> RelayPlan {
        let sequence = buildLapSequence(
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: startingRunnerID,
            exchangePenaltySeconds: exchangePenaltySeconds,
            strategy: strategy,
            blockSizeA: blockSizeA,
            blockSizeB: blockSizeB,
            manualLapRunnerIDs: manualLapRunnerIDs
        )
        let simulation = RaceSimulator.simulate(
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: startingRunnerID,
            exchangePenaltySeconds: exchangePenaltySeconds,
            lapRunnerIDs: sequence
        )
        return RelayPlan(
            id: UUID(),
            createdAt: Date(),
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: startingRunnerID,
            exchangePenaltySeconds: exchangePenaltySeconds,
            strategyKind: strategy,
            blockSizeA: blockSizeA,
            blockSizeB: blockSizeB,
            legs: simulation.legs
        )
    }

    /// Projected total laps as runner A's fixed-block stint length varies,
    /// holding runner B's stint, paces, fatigue, and exchange penalty constant.
    static func stintSensitivity(
        runnerA: Runner,
        runnerB: Runner,
        startingRunnerID: UUID,
        exchangePenaltySeconds: Double,
        blockSizeB: Int,
        stintRange: ClosedRange<Int> = 1...10
    ) -> [StintSensitivityPoint] {
        stintRange.map { stint in
            let sequence = blockSequence(
                runnerA: runnerA,
                runnerB: runnerB,
                startingRunnerID: startingRunnerID,
                blockSizeA: stint,
                blockSizeB: max(1, blockSizeB)
            )
            let result = RaceSimulator.simulate(
                runnerA: runnerA,
                runnerB: runnerB,
                startingRunnerID: startingRunnerID,
                exchangePenaltySeconds: exchangePenaltySeconds,
                lapRunnerIDs: sequence
            )
            return StintSensitivityPoint(stint: stint, totalLaps: result.totalLaps)
        }
    }

    private static func isBetter(_ candidate: RaceSimulationResult, than current: RaceSimulationResult?) -> Bool {
        guard let current else { return true }
        if candidate.totalLaps != current.totalLaps {
            return candidate.totalLaps > current.totalLaps
        }
        return candidate.elapsedSeconds < current.elapsedSeconds
    }

    private static func alternateSequence(
        runnerA: Runner,
        runnerB: Runner,
        startingRunnerID: UUID,
        exchangePenaltySeconds: Double
    ) -> [UUID] {
        var sequence: [UUID] = []
        var elapsed: Double = 0
        var current = startingRunnerID
        var other: UUID { current == runnerA.id ? runnerB.id : runnerA.id }
        var consecutiveA = 0
        var consecutiveB = 0
        var previous: UUID?

        while elapsed < RaceRules.durationSeconds && sequence.count < 250 {
            let pick = previous == nil ? current : other
            let consecutive = pick == runnerA.id ? consecutiveA + 1 : consecutiveB + 1
            let runner = pick == runnerA.id ? runnerA : runnerB
            let split = runner.lapTime(consecutiveLap: consecutive)
            let penalty = previous != nil && previous != pick ? exchangePenaltySeconds : 0
            if elapsed + split + penalty > RaceRules.durationSeconds { break }

            elapsed += split + penalty
            sequence.append(pick)

            if pick == runnerA.id {
                consecutiveA += 1
                consecutiveB = 0
            } else {
                consecutiveB += 1
                consecutiveA = 0
            }
            previous = pick
            current = pick
        }

        return sequence
    }

    private static func blockSequence(
        runnerA: Runner,
        runnerB: Runner,
        startingRunnerID: UUID,
        blockSizeA: Int,
        blockSizeB: Int
    ) -> [UUID] {
        var sequence: [UUID] = []
        var current = startingRunnerID
        var blockRemaining = current == runnerA.id ? blockSizeA : blockSizeB

        while sequence.count < 250 {
            sequence.append(current)
            blockRemaining -= 1
            if blockRemaining == 0 {
                current = current == runnerA.id ? runnerB.id : runnerA.id
                blockRemaining = current == runnerA.id ? blockSizeA : blockSizeB
            }
        }
        return sequence
    }

    private static func greedySequence(
        runnerA: Runner,
        runnerB: Runner,
        startingRunnerID: UUID,
        exchangePenaltySeconds: Double,
        forceAlternate: Bool = false
    ) -> [UUID] {
        var sequence: [UUID] = []
        var elapsed: Double = 0
        var current = startingRunnerID
        var consecutiveA = 0
        var consecutiveB = 0
        var previous: UUID?

        while elapsed < RaceRules.durationSeconds && sequence.count < 250 {
            let other = current == runnerA.id ? runnerB.id : runnerA.id

            let pick: UUID
            if forceAlternate, previous != nil {
                pick = other
            } else {
                let consecutiveCurrent = current == runnerA.id ? consecutiveA + 1 : consecutiveB + 1
                let consecutiveOther = other == runnerA.id ? consecutiveA + 1 : consecutiveB + 1
                let timeCurrent = (current == runnerA.id ? runnerA : runnerB)
                    .lapTime(consecutiveLap: consecutiveCurrent)
                let timeOther = (other == runnerA.id ? runnerA : runnerB)
                    .lapTime(consecutiveLap: consecutiveOther)
                let penaltyCurrent = previous != nil && previous != current ? exchangePenaltySeconds : 0
                let penaltyOther = previous != nil && previous != other ? exchangePenaltySeconds : 0

                if elapsed + timeCurrent + penaltyCurrent <= RaceRules.durationSeconds,
                   elapsed + timeOther + penaltyOther <= RaceRules.durationSeconds {
                    pick = (timeCurrent + penaltyCurrent) <= (timeOther + penaltyOther) ? current : other
                } else if elapsed + timeCurrent + penaltyCurrent <= RaceRules.durationSeconds {
                    pick = current
                } else if elapsed + timeOther + penaltyOther <= RaceRules.durationSeconds {
                    pick = other
                } else {
                    break
                }
            }

            let consecutive = pick == runnerA.id ? consecutiveA + 1 : consecutiveB + 1
            let runner = pick == runnerA.id ? runnerA : runnerB
            let split = runner.lapTime(consecutiveLap: consecutive)
            let penalty = previous != nil && previous != pick ? exchangePenaltySeconds : 0
            if elapsed + split + penalty > RaceRules.durationSeconds { break }

            elapsed += split + penalty
            sequence.append(pick)

            if pick == runnerA.id {
                consecutiveA += 1
                consecutiveB = 0
            } else {
                consecutiveB += 1
                consecutiveA = 0
            }
            previous = pick
            current = pick
        }

        return sequence
    }

    private static func optimizedSequence(
        runnerA: Runner,
        runnerB: Runner,
        startingRunnerID: UUID,
        exchangePenaltySeconds: Double
    ) -> [UUID] {
        greedySequence(
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: startingRunnerID,
            exchangePenaltySeconds: exchangePenaltySeconds
        )
    }
}
