import XCTest
@testable import TrackRelayPlanner

final class RaceDaySessionPersistenceTests: XCTestCase {
    private let you = Runner(name: "You", baseLapSeconds: 130, fatiguePerExtraLapSeconds: 1.5)
    private let wife = Runner(name: "Wife", baseLapSeconds: 259, fatiguePerExtraLapSeconds: 1)

    private func makePlan() -> RelayPlan {
        StrategyBuilder.makePlan(
            runnerA: you,
            runnerB: wife,
            startingRunnerID: you.id,
            conditions: .test(penalty: 2),
            strategy: .fixedBlocks,
            blockSizeA: 6,
            blockSizeB: 1
        )
    }

    /// Runs `lapCount` laps against a session started at a known time.
    private func startedSession(lapCount: Int, startedAt: Date) -> RaceDaySession {
        let session = RaceDaySession(plan: makePlan())
        session.startRace()
        var elapsed: TimeInterval = 0
        for _ in 0..<lapCount {
            elapsed += session.nextLapTime ?? 0
            session.completeLap(at: startedAt.addingTimeInterval(elapsed))
        }
        return session
    }

    func testRoundTripPreservesLapsAndRunner() throws {
        let store = InMemoryPersistenceStore()
        let session = startedSession(lapCount: 3, startedAt: Date())

        try store.save(session.snapshot, as: .raceSession)
        let loaded = try XCTUnwrap(store.load(RaceDaySessionSnapshot.self, from: .raceSession))
        let restored = try XCTUnwrap(RaceDaySession(snapshot: loaded))

        XCTAssertEqual(restored.completedLegs.count, 3)
        XCTAssertEqual(restored.completedLegs.map(\.runnerID), session.completedLegs.map(\.runnerID))
        XCTAssertEqual(restored.plan.legs.count, session.plan.legs.count)
        XCTAssertEqual(restored.nextRunnerID, session.nextRunnerID)
        XCTAssertTrue(restored.isRunning)
        XCTAssertFalse(restored.isFinished)
    }

    /// The point of persisting a Date rather than a counter: time that passes
    /// while the app is suspended or terminated still counts against the race.
    func testElapsedTimeIsRebuiltFromWallClockAcrossSuspension() throws {
        let startedAt = Date()
        let session = startedSession(lapCount: 2, startedAt: startedAt)

        // App dies here, and 1,500 s of real time passes before relaunch.
        let relaunch = startedAt.addingTimeInterval(1_500)
        let restored = try XCTUnwrap(RaceDaySession(snapshot: session.snapshot, now: relaunch))

        XCTAssertEqual(restored.elapsedRaceSeconds, 1_500, accuracy: 0.01)
        XCTAssertTrue(restored.isRunning)
    }

    func testRaceThatExpiredWhileTerminatedRestoresAsFinished() throws {
        let startedAt = Date()
        let session = startedSession(lapCount: 4, startedAt: startedAt)

        // Relaunch after the full 10,000 s has already elapsed.
        let relaunch = startedAt.addingTimeInterval(RaceRules.durationSeconds + 600)
        let restored = try XCTUnwrap(RaceDaySession(snapshot: session.snapshot, now: relaunch))

        XCTAssertTrue(restored.isFinished)
        XCTAssertFalse(restored.isRunning)
        XCTAssertEqual(restored.elapsedRaceSeconds, RaceRules.durationSeconds, accuracy: 0.01)
        // The laps actually logged survive; the race just closes out.
        XCTAssertEqual(restored.completedLegs.count, 4)
    }

    func testFinishedRaceRestoresItsFrozenClock() throws {
        let startedAt = Date()
        let session = startedSession(lapCount: 2, startedAt: startedAt)
        session.finishRace()
        let frozen = session.elapsedRaceSeconds

        let muchLater = startedAt.addingTimeInterval(50_000)
        let restored = try XCTUnwrap(RaceDaySession(snapshot: session.snapshot, now: muchLater))

        XCTAssertTrue(restored.isFinished)
        XCTAssertEqual(restored.elapsedRaceSeconds, frozen, accuracy: 0.01)
    }

    func testUnknownSchemaVersionRefusesToRestore() {
        var snapshot = startedSession(lapCount: 1, startedAt: Date()).snapshot
        snapshot.schemaVersion = 999

        XCTAssertNil(RaceDaySession(snapshot: snapshot))
    }

    func testIsResumableOnlyForAnInProgressRace() {
        let startedAt = Date()

        let notStarted = RaceDaySession(plan: makePlan())
        XCTAssertFalse(notStarted.snapshot.isResumable)

        let running = startedSession(lapCount: 2, startedAt: startedAt)
        XCTAssertTrue(running.snapshot.isResumable)

        running.finishRace()
        XCTAssertFalse(running.snapshot.isResumable)
    }

    func testFileStoreRoundTripsAndClears() throws {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = FilePersistenceStore(directory: dir)
        let session = startedSession(lapCount: 2, startedAt: Date())

        try store.save(session.snapshot, as: .raceSession)
        XCTAssertNotNil(store.load(RaceDaySessionSnapshot.self, from: .raceSession))

        store.clear(.raceSession)
        XCTAssertNil(store.load(RaceDaySessionSnapshot.self, from: .raceSession))
    }

    func testMissingFileLoadsAsNil() {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let store = FilePersistenceStore(directory: dir)

        XCTAssertNil(store.load(RaceDaySessionSnapshot.self, from: .raceSession))
    }
}
