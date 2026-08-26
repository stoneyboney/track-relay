import XCTest
@testable import TrackRelayPlanner

final class StrategyBuilderTests: XCTestCase {
    // Matches the hand-checked sanity case: 2:10/lap you, 4:20/lap her, 6:1
    // blocks, no fatigue, no exchange penalty, over 10,000 s should land in
    // the high 60s (67 laps exactly).
    func testSixToOneBlockSanityCheck() {
        let you = Runner(name: "You", baseLapSeconds: 130, fatiguePerExtraLapSeconds: 0)
        let wife = Runner(name: "Wife", baseLapSeconds: 260, fatiguePerExtraLapSeconds: 0)

        let sequence = StrategyBuilder.buildLapSequence(
            runnerA: you,
            runnerB: wife,
            startingRunnerID: you.id,
            conditions: .test(penalty: 0),
            strategy: .fixedBlocks,
            blockSizeA: 6,
            blockSizeB: 1
        )
        let result = RaceSimulator.simulate(
            runnerA: you,
            runnerB: wife,
            startingRunnerID: you.id,
            conditions: .test(penalty: 0),
            lapRunnerIDs: sequence
        )

        XCTAssertEqual(result.totalLaps, 67)
    }

    func testStintSensitivitySweepsRequestedRange() {
        let you = Runner(name: "You", baseLapSeconds: 130, fatiguePerExtraLapSeconds: 0)
        let wife = Runner(name: "Wife", baseLapSeconds: 260, fatiguePerExtraLapSeconds: 0)

        let points = StrategyBuilder.stintSensitivity(
            runnerA: you,
            runnerB: wife,
            startingRunnerID: you.id,
            conditions: .test(penalty: 0),
            blockSizeB: 1
        )

        XCTAssertEqual(points.map(\.stint), Array(1...10))
        // Stint 6 should match the hand-checked 67-lap case above.
        XCTAssertEqual(points.first { $0.stint == 6 }?.totalLaps, 67)
    }

    func testStintSensitivityHonorsCustomRange() {
        let you = Runner(name: "You", baseLapSeconds: 130, fatiguePerExtraLapSeconds: 0)
        let wife = Runner(name: "Wife", baseLapSeconds: 260, fatiguePerExtraLapSeconds: 0)

        let points = StrategyBuilder.stintSensitivity(
            runnerA: you,
            runnerB: wife,
            startingRunnerID: you.id,
            conditions: .test(penalty: 0),
            blockSizeB: 1,
            stintRange: 2...4
        )

        XCTAssertEqual(points.map(\.stint), [2, 3, 4])
    }

    func testStintSensitivityAllLapsPositive() {
        let you = Runner(name: "You", baseLapSeconds: 130, fatiguePerExtraLapSeconds: 1.5)
        let wife = Runner(name: "Wife", baseLapSeconds: 259, fatiguePerExtraLapSeconds: 1)

        let points = StrategyBuilder.stintSensitivity(
            runnerA: you,
            runnerB: wife,
            startingRunnerID: you.id,
            conditions: .test(penalty: 2),
            blockSizeB: 1
        )

        XCTAssertTrue(points.allSatisfy { $0.totalLaps > 0 })
    }
}
