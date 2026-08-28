import XCTest
@testable import TrackRelayPlanner

@MainActor
final class AppStorePersistenceTests: XCTestCase {
    func testSettingsSurviveRelaunch() {
        let store = InMemoryPersistenceStore()

        let first = AppStore(store: store)
        first.runnerA.baseLapSeconds = 141
        first.runnerB.baseLapSeconds = 268
        first.exchangePenaltySeconds = 3.5
        first.strategyKind = .fixedBlocks
        first.blockSizeA = 7
        first.blockSizeB = 2
        first.save()

        let relaunched = AppStore(store: store)

        XCTAssertEqual(relaunched.runnerA.baseLapSeconds, 141)
        XCTAssertEqual(relaunched.runnerB.baseLapSeconds, 268)
        XCTAssertEqual(relaunched.exchangePenaltySeconds, 3.5)
        XCTAssertEqual(relaunched.strategyKind, .fixedBlocks)
        XCTAssertEqual(relaunched.blockSizeA, 7)
        XCTAssertEqual(relaunched.blockSizeB, 2)
    }

    /// A restored setup is a deliberate choice; relaunching must not silently
    /// re-run the optimizer and overwrite it.
    func testRelaunchDoesNotOverwriteSavedStrategy() {
        let store = InMemoryPersistenceStore()

        let first = AppStore(store: store)
        first.strategyKind = .alternateEveryLap
        first.blockSizeA = 1
        first.blockSizeB = 1
        first.save()

        let relaunched = AppStore(store: store)

        XCTAssertEqual(relaunched.strategyKind, .alternateEveryLap)
        XCTAssertNotNil(relaunched.plan)
    }

    func testFreshStoreWithNoSavedDataStillBuildsAPlan() {
        let relaunched = AppStore(store: InMemoryPersistenceStore())

        let plan = relaunched.plan
        XCTAssertNotNil(plan)
        XCTAssertGreaterThan(plan?.legs.count ?? 0, 0)
    }

    func testInProgressRaceIsOfferedForResumeNotAutoAdopted() {
        let store = InMemoryPersistenceStore()

        let first = AppStore(store: store)
        first.startRaceDay()
        first.raceSession?.startRace()
        first.raceSession?.completeLap()

        let relaunched = AppStore(store: store)

        XCTAssertNotNil(relaunched.resumableSnapshot, "a running race should be offered")
        XCTAssertNil(relaunched.raceSession, "but must not be adopted without asking")
    }

    func testResumingAdoptsTheSavedRace() {
        let store = InMemoryPersistenceStore()

        let first = AppStore(store: store)
        first.startRaceDay()
        first.raceSession?.startRace()
        first.raceSession?.completeLap()
        let lapsBefore = first.raceSession?.completedLegs.count ?? 0

        let relaunched = AppStore(store: store)
        relaunched.resumeSavedRace()

        XCTAssertEqual(relaunched.raceSession?.completedLegs.count, lapsBefore)
        XCTAssertNil(relaunched.resumableSnapshot)
    }

    func testDiscardingClearsTheSavedRaceForGood() {
        let store = InMemoryPersistenceStore()

        let first = AppStore(store: store)
        first.startRaceDay()
        first.raceSession?.startRace()
        first.raceSession?.completeLap()

        let relaunched = AppStore(store: store)
        relaunched.discardSavedRace()
        XCTAssertNil(relaunched.resumableSnapshot)

        // Still gone on the next launch, not just this one.
        let again = AppStore(store: store)
        XCTAssertNil(again.resumableSnapshot)
    }

    /// The whole point of the exercise: a lap logged just before the app dies
    /// must be on disk without any explicit save from the UI.
    func testEachLoggedLapIsPersistedImmediately() {
        let store = InMemoryPersistenceStore()

        let first = AppStore(store: store)
        first.startRaceDay()
        first.raceSession?.startRace()
        first.raceSession?.completeLap()
        first.raceSession?.completeLap()

        let saved = store.load(RaceDaySessionSnapshot.self, from: .raceSession)
        XCTAssertEqual(saved?.completedLegs.count, 2)
    }

    /// The manual rotation and saved scenarios are Mac-only features, but
    /// they're still `AppStore` state and go through the same snapshot —
    /// both need to survive a relaunch like everything else here.
    func testManualSequenceAndSavedScenariosSurviveRelaunch() {
        let store = InMemoryPersistenceStore()

        let first = AppStore(store: store)
        first.manualLapRunnerIDs = [first.runnerA.id, first.runnerA.id, first.runnerB.id]
        first.saveCurrentAsScenario(name: "Conservative")

        let relaunched = AppStore(store: store)

        XCTAssertEqual(relaunched.manualLapRunnerIDs, [relaunched.runnerA.id, relaunched.runnerA.id, relaunched.runnerB.id])
        XCTAssertEqual(relaunched.savedScenarios.map(\.name), ["Conservative"])
    }

    func testFinishedRaceIsNotOfferedForResume() {
        let store = InMemoryPersistenceStore()

        let first = AppStore(store: store)
        first.startRaceDay()
        first.raceSession?.startRace()
        first.raceSession?.completeLap()
        first.raceSession?.finishRace()

        let relaunched = AppStore(store: store)

        XCTAssertNil(relaunched.resumableSnapshot)
    }
}
