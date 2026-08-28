import XCTest
@testable import TrackRelayPlanner

/// The optimizer used to brute-force block sizes over a hardcoded 1...6. At the
/// real paces this app was built for, the optimum sits well outside that, so a
/// capped search returned a boundary value and reported it as optimal.
final class OptimizerSearchRangeTests: XCTestCase {
    // The paces this app actually gets used at.
    private let you = Runner(name: "You", baseLapSeconds: 130, fatiguePerExtraLapSeconds: 1.5)
    private let wife = Runner(name: "Wife", baseLapSeconds: 259, fatiguePerExtraLapSeconds: 1)
    private let penalty: Double = 2

    private func optimize() -> StrategyBuilder.OptimizationResult {
        StrategyBuilder.optimize(
            runnerA: you,
            runnerB: wife,
            startingRunnerID: you.id,
            conditions: .test(penalty: penalty)
        )
    }

    private func laps(blockA: Int, blockB: Int) -> Int {
        let sequence = StrategyBuilder.buildLapSequence(
            runnerA: you,
            runnerB: wife,
            startingRunnerID: you.id,
            conditions: .test(penalty: penalty),
            strategy: .fixedBlocks,
            blockSizeA: blockA,
            blockSizeB: blockB
        )
        return RaceSimulator.simulate(
            runnerA: you,
            runnerB: wife,
            startingRunnerID: you.id,
            conditions: .test(penalty: penalty),
            lapRunnerIDs: sequence
        ).totalLaps
    }

    /// The headline regression: because the wife is so much slower, long blocks
    /// for the faster runner dominate, and the optimum is far past 6.
    func testOptimizerCanSelectABlockLongerThanTheOldSixCap() {
        let optimized = optimize()

        XCTAssertEqual(optimized.strategy, .fixedBlocks)
        XCTAssertGreaterThan(
            optimized.blockSizeA, 6,
            "optimum should be past the old hardcoded cap, got \(optimized.blockSizeA)"
        )
    }

    /// The cap wasn't just cosmetic — it cost real laps.
    func testWiderSearchBeatsWhatTheOldCappedSearchCouldFind() {
        var bestUnderOldCap = 0
        for blockA in 1...6 {
            for blockB in 1...6 {
                bestUnderOldCap = max(bestUnderOldCap, laps(blockA: blockA, blockB: blockB))
            }
        }

        let optimized = optimize()
        XCTAssertGreaterThan(
            optimized.result.totalLaps, bestUnderOldCap,
            "widened search should find more laps than the old 1...6 space could"
        )
    }

    func testOptimumIsInteriorSoItIsNotFlaggedAsTruncated() {
        let optimized = optimize()

        XCTAssertFalse(
            optimized.isAtSearchEdge,
            "at these paces the optimum is interior; hitting the edge means the bound is too tight"
        )
    }

    /// A result sitting on the boundary must be reported as such rather than
    /// presented as a confident optimum.
    func testEdgeDetectionFlagsABoundaryResult() {
        let atEdge = StrategyBuilder.OptimizationResult(
            strategy: .fixedBlocks,
            blockSizeA: 6,
            blockSizeB: 1,
            result: RaceSimulationResult(
                legs: [], totalLaps: 0, totalMeters: 0, elapsedSeconds: 0,
                secondsRemaining: 0, nextLapTime: nil, nextRunnerID: nil,
                canStartAnotherLap: false
            ),
            searchedBlockA: 1...6,
            searchedBlockB: 1...6,
            maxConsecutiveLaps: StrategyBuilder.maxSearchedBlock
        )
        XCTAssertTrue(atEdge.isAtSearchEdge)

        var interior = atEdge
        interior.searchedBlockA = 1...20
        interior.searchedBlockB = 1...20
        XCTAssertFalse(interior.isAtSearchEdge)
    }

    // MARK: - Bounds

    func testBlockBoundIsDerivedFromTheRaceNotHardcoded() {
        // 10,000 s / 130 s per lap = 76 laps could fit, under the safety cap.
        XCTAssertEqual(StrategyBuilder.maxUsefulBlock(for: you), 60)
        // 10,000 s / 259 s = 38, which is its own bound.
        XCTAssertEqual(StrategyBuilder.maxUsefulBlock(for: wife), 38)
    }

    /// A pathologically fast lap time must not derive an enormous search space.
    func testAbsurdlyFastPaceIsBoundedBySafetyCap() {
        let absurd = Runner(name: "Blur", baseLapSeconds: 0.001, fatiguePerExtraLapSeconds: 0)
        XCTAssertEqual(StrategyBuilder.maxUsefulBlock(for: absurd), StrategyBuilder.maxSearchedBlock)
    }

    func testVerySlowRunnerStillGetsAUsableBound() {
        let plodder = Runner(name: "Plodder", baseLapSeconds: 20_000, fatiguePerExtraLapSeconds: 0)
        XCTAssertGreaterThanOrEqual(StrategyBuilder.maxUsefulBlock(for: plodder), 1)
    }

    /// "Find best strategy" is an interactive button; the widened search has to
    /// stay fast enough that tapping it feels instant.
    func testWidenedSearchStaysInteractive() {
        let start = Date()
        _ = optimize()
        let elapsed = Date().timeIntervalSince(start)

        XCTAssertLessThan(elapsed, 0.5, "optimizer took \(elapsed)s, too slow for a button tap")
    }

    // MARK: - Consecutive-lap cap

    /// A guardrail for what no physiological curve captures — fuelling
    /// logistics, mental tolerance, a bathroom break — separate from, and
    /// tighter than, how many laps could physically fit in the race.
    func testCapBelowThePhysiologicalBoundPinsTheBlockSize() {
        let capped = StrategyBuilder.optimize(
            runnerA: you, runnerB: wife, startingRunnerID: you.id,
            conditions: .test(penalty: penalty), maxConsecutiveLaps: 5
        )
        XCTAssertLessThanOrEqual(capped.blockSizeA, 5)
        XCTAssertTrue(capped.isAtConsecutiveLapCap)
    }

    /// The two boundaries call for different messages — "raise your own
    /// limit" versus "this is a hard physiological edge" — so a result pinned
    /// by the cap must not also read as pinned by the search edge for the
    /// wrong reason, or a UI checking one before the other would show the
    /// less actionable message.
    func testCapAndSearchEdgeAreBothTrueWhenTheCapIsTighter() {
        let capped = StrategyBuilder.optimize(
            runnerA: you, runnerB: wife, startingRunnerID: you.id,
            conditions: .test(penalty: penalty), maxConsecutiveLaps: 5
        )
        XCTAssertTrue(capped.isAtConsecutiveLapCap)
        XCTAssertTrue(capped.isAtSearchEdge, "the cap is whichever bound the search actually used")
    }

    /// A cap set above the physiological bound must not be reported as
    /// binding — it never actually constrained anything.
    func testCapAboveThePhysiologicalBoundIsNotReportedAsBinding() {
        let generous = StrategyBuilder.optimize(
            runnerA: you, runnerB: wife, startingRunnerID: you.id,
            conditions: .test(penalty: penalty), maxConsecutiveLaps: StrategyBuilder.maxSearchedBlock
        )
        XCTAssertFalse(generous.isAtConsecutiveLapCap)
    }

    // MARK: - Search grid

    /// `optimize()` delegates its fixed-blocks search to `searchGrid()` so a
    /// Mac view can show every combination, not just the winner — this pins
    /// that refactor: the grid's best cell must be the exact winner
    /// `optimize()` reports.
    func testSearchGridContainsTheSameWinnerOptimizeReports() {
        let optimized = optimize()
        guard optimized.strategy == .fixedBlocks else {
            return XCTFail("expected a fixed-blocks winner at these paces, got \(optimized.strategy)")
        }

        let grid = StrategyBuilder.searchGrid(
            runnerA: you, runnerB: wife, startingRunnerID: you.id,
            conditions: .test(penalty: penalty)
        )

        XCTAssertEqual(grid.bestBlockA, optimized.blockSizeA)
        XCTAssertEqual(grid.bestBlockB, optimized.blockSizeB)
        XCTAssertTrue(
            grid.points.contains {
                $0.blockA == optimized.blockSizeA && $0.blockB == optimized.blockSizeB
                    && $0.totalLaps == optimized.result.totalLaps
            }
        )
    }

    func testSearchGridCoversExactlyItsRange() {
        let grid = StrategyBuilder.searchGrid(
            runnerA: you, runnerB: wife, startingRunnerID: you.id,
            conditions: .test(penalty: penalty), maxConsecutiveLaps: 5
        )

        XCTAssertLessThanOrEqual(grid.rangeA.upperBound, 5)
        XCTAssertLessThanOrEqual(grid.rangeB.upperBound, 5)
        XCTAssertEqual(grid.points.count, grid.rangeA.count * grid.rangeB.count)
    }

    func testCapNeverProducesMoreLapsThanTheUncappedOptimum() {
        let uncapped = optimize()
        let capped = StrategyBuilder.optimize(
            runnerA: you, runnerB: wife, startingRunnerID: you.id,
            conditions: .test(penalty: penalty), maxConsecutiveLaps: RaceRules.defaultMaxConsecutiveLaps
        )
        XCTAssertLessThanOrEqual(capped.result.totalLaps, uncapped.result.totalLaps)
    }
}
