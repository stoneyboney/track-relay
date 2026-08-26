import XCTest
@testable import TrackRelayPlanner

final class RaceDaySessionFuelTests: XCTestCase {
    private let you = Runner(
        name: "You", baseLapSeconds: 130, fatiguePerExtraLapSeconds: 0.3, durabilityCurve: .linearFit2025
    )
    private let wife = Runner(name: "Wife", baseLapSeconds: 259)

    private func makePlan() -> RelayPlan {
        StrategyBuilder.makePlan(
            runnerA: you, runnerB: wife, startingRunnerID: you.id,
            conditions: RaceConditions(exchange: ExchangeCost(handoffSeconds: 2), metersPerCountedLap: 400),
            strategy: .fixedBlocks, blockSizeA: 6, blockSizeB: 1,
            fuelPlan: FuelPlan(carbsPerHourGrams: 75, fluidMlPerHour: 500, feedEveryNHandoffs: 2)
        )
    }

    /// Runs the session up through the lap that triggers the plan's first
    /// fuel point, and returns the session positioned right there.
    private func sessionAtFirstFuelPoint() throws -> (session: RaceDaySession, point: FuelPoint) {
        let plan = makePlan()
        let firstPoint = try XCTUnwrap(plan.fuelPoints.first)
        let session = RaceDaySession(plan: plan)
        session.startRace()
        var elapsed: TimeInterval = 0
        for _ in 0..<firstPoint.afterLapNumber {
            elapsed += session.nextLapTime ?? 0
            session.completeLap(at: session.raceStartedAt!.addingTimeInterval(elapsed))
        }
        return (session, firstPoint)
    }

    func testFuelPointAppearsOnlyOnceItsTriggeringLapIsLogged() throws {
        let plan = makePlan()
        let firstPoint = try XCTUnwrap(plan.fuelPoints.first)
        let session = RaceDaySession(plan: plan)
        session.startRace()

        var elapsed: TimeInterval = 0
        for _ in 0..<(firstPoint.afterLapNumber - 1) {
            elapsed += session.nextLapTime ?? 0
            session.completeLap(at: session.raceStartedAt!.addingTimeInterval(elapsed))
        }
        XCTAssertNil(session.nextFuelPoint, "shouldn't fire before its own lap is logged")

        elapsed += session.nextLapTime ?? 0
        session.completeLap(at: session.raceStartedAt!.addingTimeInterval(elapsed))
        XCTAssertEqual(session.nextFuelPoint?.id, firstPoint.id)
    }

    func testLoggingFuelRecordsThePointsTargetAndClearsNextFuelPoint() throws {
        let (session, point) = try sessionAtFirstFuelPoint()

        session.logFuel(point)

        XCTAssertNil(session.nextFuelPoint)
        XCTAssertEqual(session.cumulativeCarbsGrams, point.targetCarbsGrams, accuracy: 0.001)
        XCTAssertEqual(session.cumulativeFluidMl, point.targetFluidMl, accuracy: 0.001)
    }

    func testLoggingFuelTwiceDoesNotDoubleCount() throws {
        let (session, point) = try sessionAtFirstFuelPoint()

        session.logFuel(point)
        session.logFuel(point)

        XCTAssertEqual(session.cumulativeCarbsGrams, point.targetCarbsGrams, accuracy: 0.001)
    }

    /// Dismissing must clear the prompt without recording any intake — and
    /// must never touch `completeLap`'s own gating.
    func testDismissingClearsThePromptWithoutLoggingIntake() throws {
        let (session, point) = try sessionAtFirstFuelPoint()

        session.dismissFuelPoint(point)

        XCTAssertNil(session.nextFuelPoint)
        XCTAssertEqual(session.cumulativeCarbsGrams, 0)
        XCTAssertTrue(session.canCompleteLap, "dismissing a fuel prompt must never block logging the next lap")
    }

    func testTargetToNowScalesWithElapsedRaceTime() throws {
        let plan = makePlan()
        let session = RaceDaySession(plan: plan)
        session.startRace()
        session.updateElapsed(from: session.raceStartedAt!.addingTimeInterval(3600))

        XCTAssertEqual(session.targetCarbsGramsToNow, 75, accuracy: 0.01)
        XCTAssertEqual(session.targetFluidMlToNow, 500, accuracy: 0.01)
    }

    func testResetClearsFuelLogAndDismissals() throws {
        let (session, point) = try sessionAtFirstFuelPoint()
        session.logFuel(point)

        session.reset()

        XCTAssertEqual(session.cumulativeCarbsGrams, 0)
        XCTAssertNil(session.nextFuelPoint)
    }

    func testSnapshotRoundTripPreservesFuelLogAndDismissals() throws {
        let plan = makePlan()
        XCTAssertGreaterThanOrEqual(plan.fuelPoints.count, 2, "test setup: need at least two fuel points")
        let (session, firstPoint) = try sessionAtFirstFuelPoint()
        session.logFuel(firstPoint)

        let store = InMemoryPersistenceStore()
        try store.save(session.snapshot, as: .raceSession)
        let loaded = try XCTUnwrap(store.load(RaceDaySessionSnapshot.self, from: .raceSession))
        let restored = try XCTUnwrap(RaceDaySession(snapshot: loaded))

        XCTAssertEqual(restored.cumulativeCarbsGrams, firstPoint.targetCarbsGrams, accuracy: 0.001)
        XCTAssertNil(restored.nextFuelPoint)
    }
}
