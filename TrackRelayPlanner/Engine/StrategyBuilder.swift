import Foundation

enum StrategyBuilder {
    static func buildLapSequence(
        runnerA: Runner,
        runnerB: Runner,
        startingRunnerID: UUID,
        conditions: RaceConditions,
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
                conditions: conditions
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
                conditions: conditions
            )
        }
    }

    /// Hard ceiling on how wide the block search can get. The real bound comes
    /// from the race (see `maxUsefulBlock(for:)`); this only stops a
    /// pathologically fast lap time from deriving an enormous search space.
    static let maxSearchedBlock = 60

    /// The longest block worth considering for a runner: you cannot use more
    /// consecutive laps than could fit in the whole race. Derived from the
    /// race rather than hardcoded, so it adapts if the duration or paces change.
    static func maxUsefulBlock(for runner: Runner) -> Int {
        // The runner's fastest possible lap is now a 1-lap stint, not the flat
        // base — `stintPaceSeconds` only ever speeds a runner up relative to
        // their base, so using it here can only widen this bound, never
        // wrongly narrow it.
        let lapSeconds = max(RaceRules.minimumLapSeconds, runner.stintPaceSeconds(stintLaps: 1))
        let lapsThatFit = Int(RaceRules.durationSeconds / lapSeconds)
        return min(max(1, lapsThatFit), maxSearchedBlock)
    }

    struct OptimizationResult {
        var strategy: StrategyKind
        var blockSizeA: Int
        var blockSizeB: Int
        var result: RaceSimulationResult
        var searchedBlockA: ClosedRange<Int>
        var searchedBlockB: ClosedRange<Int>
        var maxConsecutiveLaps: Int

        /// True when the winning block pattern sat on the boundary of what was
        /// searched, which means a longer block might do better and this
        /// shouldn't be presented as a confident optimum.
        var isAtSearchEdge: Bool {
            guard strategy == .fixedBlocks else { return false }
            return blockSizeA == searchedBlockA.upperBound || blockSizeB == searchedBlockB.upperBound
        }

        /// True when the winning block size is pinned by the practical
        /// consecutive-lap limit rather than by how many laps could physically
        /// fit in the race. Distinguished from `isAtSearchEdge` because the
        /// two call for different reactions: "this is a hard physiological
        /// boundary" versus "raise your own limit if you want more."
        var isAtConsecutiveLapCap: Bool {
            guard strategy == .fixedBlocks else { return false }
            return blockSizeA == maxConsecutiveLaps || blockSizeB == maxConsecutiveLaps
        }
    }

    struct SearchGridPoint: Identifiable {
        var id: String { "\(blockA)x\(blockB)" }
        var blockA: Int
        var blockB: Int
        var totalLaps: Int
    }

    struct SearchGrid {
        var points: [SearchGridPoint]
        var rangeA: ClosedRange<Int>
        var rangeB: ClosedRange<Int>
        var bestBlockA: Int
        var bestBlockB: Int
        var bestResult: RaceSimulationResult
    }

    /// Every `(blockSizeA, blockSizeB)` fixed-blocks combination in the
    /// searched range, not just the winner — `optimize()` only needs the
    /// winner, but a Mac-sized screen can show the whole grid, so this is
    /// split out rather than have `optimize()` throw the other cells away.
    static func searchGrid(
        runnerA: Runner,
        runnerB: Runner,
        startingRunnerID: UUID,
        conditions: RaceConditions,
        maxConsecutiveLaps: Int = maxSearchedBlock
    ) -> SearchGrid {
        let rangeA = 1...min(maxUsefulBlock(for: runnerA), maxConsecutiveLaps)
        let rangeB = 1...min(maxUsefulBlock(for: runnerB), maxConsecutiveLaps)

        var points: [SearchGridPoint] = []
        points.reserveCapacity(rangeA.count * rangeB.count)
        var bestResult: RaceSimulationResult?
        var bestBlockA = rangeA.lowerBound
        var bestBlockB = rangeB.lowerBound

        for blockA in rangeA {
            for blockB in rangeB {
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
                    conditions: conditions,
                    lapRunnerIDs: sequence
                )
                points.append(SearchGridPoint(blockA: blockA, blockB: blockB, totalLaps: result.totalLaps))
                if isBetter(result, than: bestResult) {
                    bestResult = result
                    bestBlockA = blockA
                    bestBlockB = blockB
                }
            }
        }

        return SearchGrid(
            points: points,
            rangeA: rangeA,
            rangeB: rangeB,
            bestBlockA: bestBlockA,
            bestBlockB: bestBlockB,
            bestResult: bestResult ?? RaceSimulator.simulate(
                runnerA: runnerA,
                runnerB: runnerB,
                startingRunnerID: startingRunnerID,
                conditions: conditions,
                lapRunnerIDs: blockSequence(
                    runnerA: runnerA, runnerB: runnerB, startingRunnerID: startingRunnerID,
                    blockSizeA: rangeA.lowerBound, blockSizeB: rangeB.lowerBound
                )
            )
        )
    }

    static func optimize(
        runnerA: Runner,
        runnerB: Runner,
        startingRunnerID: UUID,
        conditions: RaceConditions,
        maxConsecutiveLaps: Int = maxSearchedBlock
    ) -> OptimizationResult {
        let alternate = alternateSequence(
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: startingRunnerID,
            conditions: conditions
        )
        let alternateResult = RaceSimulator.simulate(
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: startingRunnerID,
            conditions: conditions,
            lapRunnerIDs: alternate
        )
        // Alternate is the baseline, exactly as before this was refactored to
        // share `searchGrid`'s loop: the grid's best only replaces it on a
        // strict win, so a tie still favors alternate the same way it always
        // has, rather than silently flipping tie-breaking order.
        var bestResult: RaceSimulationResult = alternateResult
        var bestStrategy: StrategyKind = .alternateEveryLap
        var bestBlockA = 1
        var bestBlockB = 1

        let grid = searchGrid(
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: startingRunnerID,
            conditions: conditions,
            maxConsecutiveLaps: maxConsecutiveLaps
        )
        let rangeA = grid.rangeA
        let rangeB = grid.rangeB

        if isBetter(grid.bestResult, than: bestResult) {
            bestResult = grid.bestResult
            bestStrategy = .fixedBlocks
            bestBlockA = grid.bestBlockA
            bestBlockB = grid.bestBlockB
        }

        let greedy = greedySequence(
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: startingRunnerID,
            conditions: conditions
        )
        let greedyResult = RaceSimulator.simulate(
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: startingRunnerID,
            conditions: conditions,
            lapRunnerIDs: greedy
        )
        if isBetter(greedyResult, than: bestResult) {
            bestResult = greedyResult
            bestStrategy = .optimized
            bestBlockA = 1
            bestBlockB = 1
        }

        return OptimizationResult(
            strategy: bestStrategy,
            blockSizeA: bestBlockA,
            blockSizeB: bestBlockB,
            result: bestResult,
            searchedBlockA: rangeA,
            searchedBlockB: rangeB,
            maxConsecutiveLaps: maxConsecutiveLaps
        )
    }

    static func makePlan(
        runnerA: Runner,
        runnerB: Runner,
        startingRunnerID: UUID,
        conditions: RaceConditions,
        strategy: StrategyKind,
        blockSizeA: Int,
        blockSizeB: Int,
        manualLapRunnerIDs: [UUID] = [],
        fuelPlan: FuelPlan = .default
    ) -> RelayPlan {
        let sequence = buildLapSequence(
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: startingRunnerID,
            conditions: conditions,
            strategy: strategy,
            blockSizeA: blockSizeA,
            blockSizeB: blockSizeB,
            manualLapRunnerIDs: manualLapRunnerIDs
        )
        let simulation = RaceSimulator.simulate(
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: startingRunnerID,
            conditions: conditions,
            lapRunnerIDs: sequence
        )
        let fuelPoints = FuelScheduling.schedule(
            legs: simulation.legs,
            runnerA: runnerA,
            runnerB: runnerB,
            conditions: conditions,
            fuelPlan: fuelPlan
        )
        return RelayPlan(
            id: UUID(),
            createdAt: Date(),
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: startingRunnerID,
            conditions: conditions,
            strategyKind: strategy,
            blockSizeA: blockSizeA,
            blockSizeB: blockSizeB,
            legs: simulation.legs,
            fuelPlan: fuelPlan,
            fuelPoints: fuelPoints
        )
    }

    /// Projected total laps as runner A's fixed-block stint length varies,
    /// holding runner B's stint, paces, fatigue, and exchange penalty constant.
    static func stintSensitivity(
        runnerA: Runner,
        runnerB: Runner,
        startingRunnerID: UUID,
        conditions: RaceConditions,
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
                conditions: conditions,
                lapRunnerIDs: sequence
            )
            return StintSensitivityPoint(stint: stint, totalLaps: result.totalLaps)
        }
    }

    struct ScenarioMetrics {
        var totalLaps: Int
        var longestGapSeconds: Double
        var fuelFeedCount: Int
    }

    /// Computed on demand from a saved configuration rather than stored
    /// alongside it, so a comparison table can never show numbers that have
    /// drifted from what the configuration would actually produce.
    static func metrics(for configuration: ScenarioConfiguration) -> ScenarioMetrics {
        let plan = makePlan(
            runnerA: configuration.runnerA,
            runnerB: configuration.runnerB,
            startingRunnerID: configuration.startingRunnerID ?? configuration.runnerA.id,
            conditions: RaceConditions(
                exchange: ExchangeCost(handoffSeconds: configuration.exchangePenaltySeconds),
                metersPerCountedLap: configuration.metersPerCountedLap
            ),
            strategy: configuration.strategyKind,
            blockSizeA: configuration.blockSizeA,
            blockSizeB: configuration.blockSizeB,
            manualLapRunnerIDs: configuration.manualLapRunnerIDs,
            fuelPlan: configuration.fuelPlan
        )
        return ScenarioMetrics(
            totalLaps: plan.legs.count,
            longestGapSeconds: plan.longestGapSeconds,
            fuelFeedCount: plan.fuelPoints.count
        )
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
        conditions: RaceConditions
    ) -> [UUID] {
        var sequence: [UUID] = []
        var elapsed: Double = 0
        var current = startingRunnerID
        var other: UUID { current == runnerA.id ? runnerB.id : runnerA.id }
        var consecutiveA = 0
        var consecutiveB = 0
        // Durability decay tracks each runner's own running time, so the
        // sequence builders have to carry it the same way the simulator does.
        var runningA: Double = 0
        var runningB: Double = 0
        var previous: UUID?

        while elapsed < RaceRules.durationSeconds && sequence.count < RaceRules.maxPlannedLaps {
            let pick = previous == nil ? current : other
            let consecutive = pick == runnerA.id ? consecutiveA + 1 : consecutiveB + 1
            let runner = pick == runnerA.id ? runnerA : runnerB
            // Alternating hands off every lap, so every stint is length 1 —
            // not an approximation here, an exact statement about the
            // sequence this function generates.
            let split = runner.lapTime(
                consecutiveLap: consecutive,
                plannedStintLaps: 1,
                accumulatedRunningSeconds: pick == runnerA.id ? runningA : runningB,
                conditions: conditions
            )
            let penalty = previous != nil && previous != pick ? conditions.exchange.totalSeconds : 0
            if elapsed + split + penalty > RaceRules.durationSeconds { break }

            elapsed += split + penalty
            sequence.append(pick)

            if pick == runnerA.id {
                consecutiveA += 1
                consecutiveB = 0
                runningA += split
            } else {
                consecutiveB += 1
                consecutiveA = 0
                runningB += split
            }
            previous = pick
            current = pick
        }

        return sequence
    }

    /// Upper bound on how many laps this pair could possibly complete: even if
    /// the faster runner ran every lap with no fatigue and no handoffs, they'd
    /// run out of clock here. `blockSequence` has no clock of its own, so this
    /// is what stops it generating hundreds of laps that the simulator will
    /// only discard — which matters because `optimize()` builds one sequence
    /// per candidate pattern.
    /// Not private: `ObservedPaceEstimator` reuses this to bound candidate
    /// stint lengths when searching for a mid-race adjustment.
    static func maxPossibleLaps(runnerA: Runner, runnerB: Runner) -> Int {
        let fastestLap = max(
            RaceRules.minimumLapSeconds,
            min(runnerA.stintPaceSeconds(stintLaps: 1), runnerB.stintPaceSeconds(stintLaps: 1))
        )
        let bound = Int(RaceRules.durationSeconds / fastestLap) + 1
        return min(max(1, bound), RaceRules.maxPlannedLaps)
    }

    /// Not private: pure and clock-free, so `ObservedPaceEstimator` reuses it
    /// to build a candidate rotation starting from wherever the race actually
    /// is right now, rather than duplicating this loop.
    static func blockSequence(
        runnerA: Runner,
        runnerB: Runner,
        startingRunnerID: UUID,
        blockSizeA: Int,
        blockSizeB: Int
    ) -> [UUID] {
        // Rounded up to a whole (blockSizeA + blockSizeB) cycle rather than
        // cut off mid-block: a trailing partial block would report the wrong
        // *planned* stint length to `RaceSimulator.stintLengths` (a 6-lap
        // block truncated to 4 would look like a 4-lap stint). Harmless to
        // total laps either way — the simulator still truncates by clock —
        // but this way every generated run is exactly its intended length.
        let cycle = max(1, blockSizeA) + max(1, blockSizeB)
        let rawLimit = maxPossibleLaps(runnerA: runnerA, runnerB: runnerB)
        let limit = ((rawLimit + cycle - 1) / cycle) * cycle
        var sequence: [UUID] = []
        sequence.reserveCapacity(limit)
        var current = startingRunnerID
        var blockRemaining = current == runnerA.id ? blockSizeA : blockSizeB

        while sequence.count < limit {
            sequence.append(current)
            blockRemaining -= 1
            if blockRemaining == 0 {
                current = current == runnerA.id ? runnerB.id : runnerA.id
                blockRemaining = current == runnerA.id ? blockSizeA : blockSizeB
            }
        }
        return sequence
    }

    /// One-lap-lookahead heuristic: at every handoff point, hand the next lap
    /// to whichever runner would finish it soonest, counting their accumulated
    /// fatigue and the exchange penalty.
    ///
    /// Worth understanding before trusting it — being locally optimal every lap
    /// does not make it globally optimal. When the runners' paces are far
    /// apart, the faster runner's fatigued lap never becomes slower than the
    /// slower runner's fresh lap plus the exchange penalty, so greedy simply
    /// never hands off and degenerates into a solo run. That is why
    /// `optimize()` brute-forces block patterns instead of trusting this, and
    /// why its `StrategyKind` is surfaced as "Fastest overall (greedy)" rather
    /// than as the optimum.
    private static func greedySequence(
        runnerA: Runner,
        runnerB: Runner,
        startingRunnerID: UUID,
        conditions: RaceConditions,
        forceAlternate: Bool = false
    ) -> [UUID] {
        var sequence: [UUID] = []
        var elapsed: Double = 0
        var current = startingRunnerID
        var consecutiveA = 0
        var consecutiveB = 0
        var runningA: Double = 0
        var runningB: Double = 0
        var previous: UUID?

        while elapsed < RaceRules.durationSeconds && sequence.count < RaceRules.maxPlannedLaps {
            let other = current == runnerA.id ? runnerB.id : runnerA.id

            let pick: UUID
            if forceAlternate, previous != nil {
                pick = other
            } else {
                let consecutiveCurrent = current == runnerA.id ? consecutiveA + 1 : consecutiveB + 1
                let consecutiveOther = other == runnerA.id ? consecutiveA + 1 : consecutiveB + 1
                // Greedy never commits to a future stint length — it decides
                // one lap at a time — so neither figure here is the true
                // planned length, only a myopic stand-in: `consecutiveCurrent`
                // is a lower bound on how long "continue" would end up being,
                // and `1` is what "switch" always is at the instant of
                // switching. Pricing them this way happens to bias greedy
                // toward handing off, which works against its own documented
                // failure mode (never handing off when paces are far apart) —
                // a side effect of the approximation, not a fix aimed at it.
                // Doesn't matter for `optimize()`'s actual answer either way:
                // that path scores every candidate, greedy included, with the
                // real simulator, so a mispriced greedy candidate can only
                // lose to a better one, never falsely win.
                let timeCurrent = (current == runnerA.id ? runnerA : runnerB)
                    .lapTime(
                        consecutiveLap: consecutiveCurrent,
                        plannedStintLaps: consecutiveCurrent,
                        accumulatedRunningSeconds: current == runnerA.id ? runningA : runningB,
                        conditions: conditions
                    )
                let timeOther = (other == runnerA.id ? runnerA : runnerB)
                    .lapTime(
                        consecutiveLap: consecutiveOther,
                        plannedStintLaps: 1,
                        accumulatedRunningSeconds: other == runnerA.id ? runningA : runningB,
                        conditions: conditions
                    )
                let penaltyCurrent = previous != nil && previous != current ? conditions.exchange.totalSeconds : 0
                let penaltyOther = previous != nil && previous != other ? conditions.exchange.totalSeconds : 0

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
            // Same myopic stand-in as the lookahead above: `consecutive` so
            // far, not the stint's eventual true length.
            let split = runner.lapTime(
                consecutiveLap: consecutive,
                plannedStintLaps: consecutive,
                accumulatedRunningSeconds: pick == runnerA.id ? runningA : runningB,
                conditions: conditions
            )
            let penalty = previous != nil && previous != pick ? conditions.exchange.totalSeconds : 0
            if elapsed + split + penalty > RaceRules.durationSeconds { break }

            elapsed += split + penalty
            sequence.append(pick)

            if pick == runnerA.id {
                consecutiveA += 1
                consecutiveB = 0
                runningA += split
            } else {
                consecutiveB += 1
                consecutiveA = 0
                runningB += split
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
        conditions: RaceConditions
    ) -> [UUID] {
        greedySequence(
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: startingRunnerID,
            conditions: conditions
        )
    }
}
