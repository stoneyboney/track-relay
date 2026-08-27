import XCTest
@testable import TrackRelayPlanner

final class ValidationTests: XCTestCase {
    private func other() -> Runner {
        Runner(name: "Other", baseLapSeconds: 259, fatiguePerExtraLapSeconds: 1)
    }

    // MARK: - Clamping

    func testNonPositiveLapTimeIsClampedToTheFloor() {
        let broken = Runner(name: "Zero", baseLapSeconds: 0, fatiguePerExtraLapSeconds: 0)
        XCTAssertEqual(broken.effectiveBaseLapSeconds, RaceRules.minimumLapSeconds)

        let negative = Runner(name: "Negative", baseLapSeconds: -50, fatiguePerExtraLapSeconds: 0)
        XCTAssertEqual(negative.effectiveBaseLapSeconds, RaceRules.minimumLapSeconds)
    }

    func testAbsurdlySlowLapTimeIsClampedToTheCeiling() {
        let glacial = Runner(name: "Glacial", baseLapSeconds: 99_999, fatiguePerExtraLapSeconds: 0)
        XCTAssertEqual(glacial.effectiveBaseLapSeconds, RaceRules.maximumLapSeconds)
    }

    func testNegativeFatigueIsClampedToZero() {
        let speedingUp = Runner(name: "Reverse", baseLapSeconds: 130, fatiguePerExtraLapSeconds: -5)
        XCTAssertEqual(speedingUp.effectiveFatiguePerExtraLapSeconds, 0)
        // Without clamping this runner would get faster every lap, forever.
        XCTAssertEqual(
            speedingUp.lapTime(consecutiveLap: 50, plannedStintLaps: 50, accumulatedRunningSeconds: 0, conditions: .test()),
            130,
            accuracy: 0.001
        )
    }

    func testNegativeExchangePenaltyIsClampedToZero() {
        XCTAssertEqual(RaceRules.effectiveExchangePenalty(-10), 0)
        XCTAssertEqual(RaceRules.effectiveExchangePenalty(2.5), 2.5)
    }

    // MARK: - Reporting

    func testValidInputsReportNoIssues() {
        let fine = Runner(name: "Fine", baseLapSeconds: 130, fatiguePerExtraLapSeconds: 1.5)
        XCTAssertTrue(fine.validationIssues.isEmpty)
        XCTAssertNil(RaceRules.exchangePenaltyIssue(2))
    }

    /// Clamping without telling anyone is the thing we're avoiding.
    func testClampedInputsAreReportedWithBothNumbers() {
        let broken = Runner(name: "Broken", baseLapSeconds: 0, fatiguePerExtraLapSeconds: -1)
        let issues = broken.validationIssues

        XCTAssertEqual(issues.count, 2)
        XCTAssertEqual(
            issues.first,
            .lapTimeClamped(entered: 0, used: RaceRules.minimumLapSeconds)
        )
        XCTAssertFalse(issues[0].message.isEmpty)

        XCTAssertEqual(
            RaceRules.exchangePenaltyIssue(-3),
            .exchangePenaltyClamped(entered: -3, used: 0)
        )
    }

    // MARK: - The engine stays safe

    /// A zero lap time previously meant "infinite laps fit in the race". The
    /// simulator must stay bounded and finite regardless of input.
    func testSimulatorStaysBoundedWithDegenerateInput() {
        let broken = Runner(name: "Zero", baseLapSeconds: 0, fatiguePerExtraLapSeconds: 0)
        let partner = other()

        let sequence = StrategyBuilder.buildLapSequence(
            runnerA: broken,
            runnerB: partner,
            startingRunnerID: broken.id,
            conditions: .test(penalty: -5),
            strategy: .fixedBlocks,
            blockSizeA: 3,
            blockSizeB: 1
        )
        let result = RaceSimulator.simulate(
            runnerA: broken,
            runnerB: partner,
            startingRunnerID: broken.id,
            conditions: .test(penalty: -5),
            lapRunnerIDs: sequence
        )

        XCTAssertLessThanOrEqual(result.totalLaps, RaceRules.maxPlannedLaps)
        XCTAssertGreaterThan(result.totalLaps, 0)
        XCTAssertLessThanOrEqual(result.elapsedSeconds, RaceRules.durationSeconds)
    }

    func testOptimizerTerminatesWithDegenerateInput() {
        let broken = Runner(name: "Zero", baseLapSeconds: 0, fatiguePerExtraLapSeconds: -2)

        let optimized = StrategyBuilder.optimize(
            runnerA: broken,
            runnerB: other(),
            startingRunnerID: broken.id,
            conditions: .test(penalty: -1)
        )

        XCTAssertGreaterThan(optimized.result.totalLaps, 0)
        XCTAssertLessThanOrEqual(optimized.searchedBlockA.upperBound, StrategyBuilder.maxSearchedBlock)
    }
}
