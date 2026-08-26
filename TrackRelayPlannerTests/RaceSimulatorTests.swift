import XCTest
@testable import TrackRelayPlanner

final class RaceSimulatorTests: XCTestCase {
    let runnerA = Runner(name: "A", baseLapSeconds: 60, fatiguePerExtraLapSeconds: 0)
    let runnerB = Runner(name: "B", baseLapSeconds: 70, fatiguePerExtraLapSeconds: 0)

    func testDoesNotStartLapThatWouldExceedClock() {
        var sequence: [UUID] = []
        for _ in 0..<200 { sequence.append(runnerA.id) }

        let result = RaceSimulator.simulate(
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: runnerA.id,
            conditions: .test(penalty: 0),
            lapRunnerIDs: sequence
        )

        XCTAssertEqual(result.totalLaps, 166)
        XCTAssertEqual(result.elapsedSeconds, 9_960, accuracy: 0.001)
        XCTAssertFalse(result.canStartAnotherLap)
    }

    func testRejectsPartialLapAtEnd() {
        let sequence = Array(repeating: runnerA.id, count: 167)
        let result = RaceSimulator.simulate(
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: runnerA.id,
            conditions: .test(penalty: 0),
            lapRunnerIDs: sequence
        )
        XCTAssertEqual(result.totalLaps, 166)
    }

    func testExchangePenaltyReducesLegalLaps() {
        let sequence = Array(repeating: runnerA.id, count: 200)
        let noPenalty = RaceSimulator.simulate(
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: runnerA.id,
            conditions: .test(penalty: 0),
            lapRunnerIDs: sequence
        )
        let withPenalty = RaceSimulator.simulate(
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: runnerA.id,
            conditions: .test(penalty: 2),
            lapRunnerIDs: alternatingIDs(count: 200)
        )
        XCTAssertLessThanOrEqual(withPenalty.totalLaps, noPenalty.totalLaps)
    }

    func testAlternateStrategySwitchesEachLap() {
        let sequence = StrategyBuilder.buildLapSequence(
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: runnerA.id,
            conditions: .test(penalty: 0),
            strategy: .alternateEveryLap,
            blockSizeA: 1,
            blockSizeB: 1
        )
        let simulated = RaceSimulator.simulate(
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: runnerA.id,
            conditions: .test(penalty: 0),
            lapRunnerIDs: sequence
        )

        XCTAssertGreaterThan(simulated.totalLaps, 0)
        for index in 1..<min(simulated.legs.count, 8) {
            XCTAssertNotEqual(simulated.legs[index].runnerID, simulated.legs[index - 1].runnerID)
        }
    }

    private func alternatingIDs(count: Int) -> [UUID] {
        (0..<count).map { $0.isMultiple(of: 2) ? runnerA.id : runnerB.id }
    }
}
