import Foundation
import Observation

@Observable
final class AppStore {
    var runnerA = Runner(name: "Runner A", baseLapSeconds: 62, fatiguePerExtraLapSeconds: 2)
    var runnerB = Runner(name: "Runner B", baseLapSeconds: 68, fatiguePerExtraLapSeconds: 2)
    var startingRunnerID: UUID?
    var exchangePenaltySeconds: Double = 1
    var strategyKind: StrategyKind = .optimized
    var blockSizeA: Int = 2
    var blockSizeB: Int = 2
    var plan: RelayPlan?
    var raceSession: RaceDaySession?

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
