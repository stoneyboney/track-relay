import Foundation
import Observation

@Observable
final class AppStore {
    var runnerA = Runner(name: "You", baseLapSeconds: 130, fatiguePerExtraLapSeconds: 1.5)
    var runnerB = Runner(name: "Wife", baseLapSeconds: 259, fatiguePerExtraLapSeconds: 1)
    var startingRunnerID: UUID?
    var exchangePenaltySeconds: Double = 2
    var strategyKind: StrategyKind = .optimized
    var blockSizeA: Int = 2
    var blockSizeB: Int = 2
    var plan: RelayPlan?
    var raceSession: RaceDaySession?

    init() {
        // Start from the brute-force result, not the naive greedy default —
        // with mismatched paces, greedy alone can end up never handing off.
        optimizeStrategy()
    }

    var effectiveStartingRunnerID: UUID {
        startingRunnerID ?? runnerA.id
    }

    func buildPlan() {
        plan = StrategyBuilder.makePlan(
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: effectiveStartingRunnerID,
            exchangePenaltySeconds: exchangePenaltySeconds,
            strategy: strategyKind,
            blockSizeA: blockSizeA,
            blockSizeB: blockSizeB
        )
    }

    func optimizeStrategy() {
        let optimized = StrategyBuilder.optimize(
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: effectiveStartingRunnerID,
            exchangePenaltySeconds: exchangePenaltySeconds
        )
        strategyKind = optimized.strategy
        blockSizeA = optimized.blockSizeA
        blockSizeB = optimized.blockSizeB
        plan = RelayPlan(
            id: UUID(),
            createdAt: Date(),
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: effectiveStartingRunnerID,
            exchangePenaltySeconds: exchangePenaltySeconds,
            strategyKind: optimized.strategy,
            blockSizeA: optimized.blockSizeA,
            blockSizeB: optimized.blockSizeB,
            legs: optimized.result.legs
        )
    }

    func previewSimulation() -> RaceSimulationResult {
        let sequence = StrategyBuilder.buildLapSequence(
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: effectiveStartingRunnerID,
            exchangePenaltySeconds: exchangePenaltySeconds,
            strategy: strategyKind,
            blockSizeA: blockSizeA,
            blockSizeB: blockSizeB
        )
        return RaceSimulator.simulate(
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: effectiveStartingRunnerID,
            exchangePenaltySeconds: exchangePenaltySeconds,
            lapRunnerIDs: sequence
        )
    }

    func startRaceDay() {
        if plan == nil { buildPlan() }
        guard let plan else { return }
        raceSession = RaceDaySession(plan: plan)
    }
}
