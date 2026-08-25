import XCTest
@testable import TrackRelayPlanner

final class RaceDaySessionTests: XCTestCase {
    private let you = Runner(name: "You", baseLapSeconds: 130, fatiguePerExtraLapSeconds: 1.5)
    private let wife = Runner(name: "Wife", baseLapSeconds: 259, fatiguePerExtraLapSeconds: 1)

    private func makePlan() -> RelayPlan {
        StrategyBuilder.makePlan(
            runnerA: you,
            runnerB: wife,
            startingRunnerID: you.id,
            exchangePenaltySeconds: 2,
            strategy: .fixedBlocks,
            blockSizeA: 6,
            blockSizeB: 1
        )
    }

    // Regression: nextRunnerID/nextLapTime used to be computed by feeding the
    // *entire* remaining plan into RaceSimulator.simulateProgressive and
    // reading its "one lap beyond what was given" lookahead — which, mid-plan,
    // describes a hypothetical lap after the whole plan (e.g. "lap 67" of a
    // 66-lap plan), not the real next lap. With mismatched paces that
    // hypothetical lap almost never fits, so the race-day screen showed a
    // permanent "not enough time" warning from the start of the race.
    func testNextLapReflectsTheImmediateNextLegNotAHypotheticalOneBeyondThePlan() {
        let plan = makePlan()
        let session = RaceDaySession(plan: plan)

        XCTAssertEqual(session.nextRunnerID, plan.legs[0].runnerID)
        XCTAssertEqual(session.nextRunnerID, you.id)
        XCTAssertEqual(session.nextLapTime ?? 0, 130, accuracy: 0.01)
        XCTAssertTrue(session.canStartAnotherLap)
    }

    func testNextLapAdvancesAsLapsComplete() {
        let plan = makePlan()
        let session = RaceDaySession(plan: plan)
        session.startRace()

        session.completeLap(at: session.raceStartedAt!.addingTimeInterval(130))

        XCTAssertEqual(session.completedLegs.count, 1)
        // Still inside the 6-lap block, so the same runner continues, one
        // fatigue increment in — not a switch to the other runner.
        XCTAssertEqual(session.nextRunnerID, plan.legs[1].runnerID)
        XCTAssertEqual(session.nextRunnerID, you.id)
        XCTAssertEqual(session.nextLapTime ?? 0, 131.5, accuracy: 0.01)
    }

    func testNextLapReflectsHandoffAtBlockBoundary() {
        let plan = makePlan()
        let session = RaceDaySession(plan: plan)
        session.startRace()

        var elapsed: TimeInterval = 0
        for _ in 0..<6 {
            elapsed += session.nextLapTime ?? 0
            session.completeLap(at: session.raceStartedAt!.addingTimeInterval(elapsed))
        }

        XCTAssertEqual(session.completedLegs.count, 6)
        // The 6-lap block just finished; the 7th leg hands off to Wife.
        XCTAssertEqual(session.nextRunnerID, wife.id)
        XCTAssertEqual(session.nextLapTime ?? 0, 259 + 2, accuracy: 0.01)
    }
}
