import XCTest
@testable import TrackRelayPlanner

/// Phase 3: after a race, offer to refit the fade rate from what actually
/// happened — and never apply it without being asked.
@MainActor
final class DurabilityRefitTests: XCTestCase {

    /// Drives a store's race to completion with every lap taking `secondsPerLap`
    /// of running time, so the resulting anchor is exactly predictable.
    private func runWholeRace(_ store: AppStore, secondsPerLap: Double) {
        store.startRaceDay()
        guard let session = store.raceSession else { return XCTFail("no session") }
        session.startRace()
        guard let startedAt = session.raceStartedAt else { return XCTFail("no start time") }

        // The clock has to be driven through `completeLap`'s `date` argument,
        // not by assigning `elapsedRaceSeconds`: `completeLap` calls
        // `updateElapsed(from:)` first, which recomputes elapsed time from the
        // stored wall-clock start and would discard anything poked in directly.
        var clock: Double = 0
        let handoff = session.plan.conditions.exchange.totalSeconds
        var previousRunner: UUID?
        while !session.isFinished && session.completedLegs.count < session.plan.legs.count {
            let before = session.completedLegs.count
            let next = session.plan.legs[before].runnerID
            if let previousRunner, previousRunner != next { clock += handoff }
            clock += secondsPerLap
            previousRunner = next
            session.completeLap(at: startedAt.addingTimeInterval(clock))

            // `completeLap` is a no-op once the clock is past the race
            // duration, so a slow enough pace would otherwise spin here
            // forever. Running out of clock is a legitimate way for a race to
            // end — that's the whole point of the 10,000 s limit.
            if session.completedLegs.count == before { break }
        }
        if !session.isFinished { session.finishRace() }
    }

    private func freshStore() -> AppStore { AppStore(store: InMemoryPersistenceStore()) }

    // MARK: - The conversion

    /// The unit trap. An anchor has to be running metres over running seconds:
    /// counted-lap distance (not nominal 400 m) and summed `splitSeconds` (not
    /// elapsed race time, which includes handoffs).
    func testAnchorIsRunningMetresOverRunningSecondsNotElapsedTime() throws {
        let store = freshStore()
        runWholeRace(store, secondsPerLap: 150)
        let session = try XCTUnwrap(store.raceSession)

        let anchor = try XCTUnwrap(
            DurabilityRefit.anchor(
                for: store.runnerA, plan: session.plan, completedLegs: session.completedLegs
            )
        )
        let hisLaps = session.completedLegs.filter { $0.runnerID == store.runnerA.id }.count

        XCTAssertEqual(
            anchor.distanceMeters,
            Double(hisLaps) * session.plan.conditions.metersPerCountedLap, accuracy: 0.001,
            "distance must use the counted-lap length, not the nominal 400 m"
        )
        XCTAssertEqual(
            anchor.runningSeconds, Double(hisLaps) * 150, accuracy: 1,
            "time must exclude handoff cost — 150 s of running per lap, nothing else"
        )
        XCTAssertLessThan(
            anchor.runningSeconds, session.elapsedRaceSeconds,
            "a runner's own running time must be less than the whole race clock"
        )
        XCTAssertEqual(anchor.secondsPer400m, 150 / (428 / 400), accuracy: 0.5)
    }

    func testTooFewLapsProducesNoAnchor() throws {
        let store = freshStore()
        store.startRaceDay()
        let session = try XCTUnwrap(store.raceSession)
        session.startRace()
        session.elapsedRaceSeconds = 150
        session.completeLap(at: Date())

        XCTAssertNil(
            DurabilityRefit.anchor(
                for: store.runnerA, plan: session.plan, completedLegs: session.completedLegs
            ),
            "one lap is noise, not a data point"
        )
    }

    // MARK: - The proposal

    func testAFinishedRaceProposesARefitForTheRunner() throws {
        let store = freshStore()
        runWholeRace(store, secondsPerLap: 160)

        let proposals = store.pendingRefitProposals
        let his = try XCTUnwrap(proposals.first { $0.runnerID == store.runnerA.id })

        XCTAssertEqual(his.kind, .runner)
        XCTAssertNotNil(his.proposedExponent)
        XCTAssertEqual(his.currentAnchorCount, 2)
        XCTAssertTrue(his.currentExponent.isCalibrated)
    }

    /// A slower-than-predicted race should push the fitted fade rate *up* —
    /// that's the loop closing.
    func testASlowRaceSteepensTheFittedFadeRate() throws {
        let store = freshStore()
        runWholeRace(store, secondsPerLap: 175)
        let his = try XCTUnwrap(
            store.pendingRefitProposals.first { $0.runnerID == store.runnerA.id }
        )

        let delta = try XCTUnwrap(his.exponentDelta)
        XCTAssertGreaterThan(delta, 0, "a slower race means more fade, not less")
    }

    func testAFastRaceFlattensTheFittedFadeRate() throws {
        let store = freshStore()
        runWholeRace(store, secondsPerLap: 128)
        let his = try XCTUnwrap(
            store.pendingRefitProposals.first { $0.runnerID == store.runnerA.id }
        )

        let delta = try XCTUnwrap(his.exponentDelta)
        XCTAssertLessThan(delta, 0, "a faster race means less fade")
    }

    func testNoProposalsBeforeTheRaceIsFinished() throws {
        let store = freshStore()
        store.startRaceDay()
        let session = try XCTUnwrap(store.raceSession)
        session.startRace()
        for i in 1...8 {
            session.elapsedRaceSeconds = Double(i) * 150
            session.completeLap(at: Date())
        }

        XCTAssertFalse(session.isFinished)
        XCTAssertTrue(store.pendingRefitProposals.isEmpty)
    }

    // MARK: - Never silently overwrite

    func testNothingChangesUntilTheRefitIsAccepted() throws {
        let store = freshStore()
        let before = store.runnerA.effectiveDurabilityExponent
        runWholeRace(store, secondsPerLap: 175)

        XCTAssertFalse(store.pendingRefitProposals.isEmpty, "there should be something to accept")
        XCTAssertEqual(
            store.runnerA.effectiveDurabilityExponent, before,
            "a proposal must not touch the calibration on its own"
        )
        XCTAssertEqual(store.runnerA.anchors.count, 2, "nor record the result")
    }

    func testAcceptingRecordsTheResultAndRefits() throws {
        let store = freshStore()
        let before = store.runnerA.effectiveDurabilityExponent
        runWholeRace(store, secondsPerLap: 175)
        let proposal = try XCTUnwrap(
            store.pendingRefitProposals.first { $0.runnerID == store.runnerA.id }
        )

        store.acceptRefit(proposal)

        XCTAssertEqual(store.runnerA.anchors.count, 3, "the result is kept for future fits")
        XCTAssertNotEqual(store.runnerA.effectiveDurabilityExponent, before)
        XCTAssertEqual(
            store.runnerA.effectiveDurabilityExponent.value,
            try XCTUnwrap(proposal.proposedExponent).value, accuracy: 0.0001
        )
        XCTAssertEqual(store.runnerA.effectiveDurabilityExponent.fittedFromAnchorCount, 3)
    }

    func testAnAcceptedRefitIsNotOfferedAgain() throws {
        let store = freshStore()
        runWholeRace(store, secondsPerLap: 175)
        let proposal = try XCTUnwrap(
            store.pendingRefitProposals.first { $0.runnerID == store.runnerA.id }
        )

        store.acceptRefit(proposal)

        XCTAssertFalse(
            store.pendingRefitProposals.contains { $0.runnerID == store.runnerA.id },
            "an accepted result must not be proposed a second time"
        )
    }

    func testDecliningRecordsNothingAndStopsAsking() throws {
        let store = freshStore()
        let before = store.runnerA.effectiveDurabilityExponent
        runWholeRace(store, secondsPerLap: 175)
        let proposal = try XCTUnwrap(store.pendingRefitProposals.first)

        store.declineRefit(proposal)

        XCTAssertTrue(store.pendingRefitProposals.isEmpty)
        XCTAssertEqual(store.runnerA.anchors.count, 2, "a declined race is not recorded")
        XCTAssertEqual(store.runnerA.effectiveDurabilityExponent, before)
    }

    func testADeclinedRefitStaysDeclinedAcrossRelaunch() throws {
        let store = InMemoryPersistenceStore()
        let first = AppStore(store: store)
        runWholeRace(first, secondsPerLap: 175)
        let proposal = try XCTUnwrap(first.pendingRefitProposals.first)
        first.declineRefit(proposal)

        let relaunched = AppStore(store: store)

        XCTAssertTrue(relaunched.declinedRefitPlanIDs.contains(proposal.runnerID == relaunched.runnerA.id
            ? first.raceSession!.plan.id : first.raceSession!.plan.id))
    }

    func testAcceptedCalibrationSurvivesRelaunch() throws {
        let store = InMemoryPersistenceStore()
        let first = AppStore(store: store)
        runWholeRace(first, secondsPerLap: 175)
        let proposal = try XCTUnwrap(
            first.pendingRefitProposals.first { $0.runnerID == first.runnerA.id }
        )
        first.acceptRefit(proposal)
        let fitted = first.runnerA.effectiveDurabilityExponent

        let relaunched = AppStore(store: store)

        XCTAssertEqual(relaunched.runnerA.anchors.count, 3)
        XCTAssertEqual(relaunched.runnerA.effectiveDurabilityExponent.value, fitted.value, accuracy: 0.0001)
    }

    // MARK: - The walker

    /// A walker has no fade rate to refit. What a race can do for her is extend
    /// the range her estimate is *measured* over rather than extrapolated.
    func testAWalkerGetsNoExponentAndIsOnlyOfferedARangeExtension() throws {
        let store = freshStore()
        // Alternate every lap asks far more walking of her than her 5 km anchor.
        store.strategyKind = .alternateEveryLap
        store.buildPlan()
        runWholeRace(store, secondsPerLap: 200)

        guard let hers = store.pendingRefitProposals.first(where: { $0.runnerID == store.runnerB.id })
        else { return XCTFail("a race well past her 5 km should be worth recording") }

        XCTAssertEqual(hers.kind, .walker)
        XCTAssertNil(hers.proposedExponent, "a walker's model has no exponent to fit")
        XCTAssertTrue(hers.extendsDemonstratedRange)

        store.acceptRefit(hers)
        XCTAssertEqual(store.runnerB.anchors.count, 2)
        XCTAssertNil(store.runnerB.durabilityExponent, "accepting must not give a walker an exponent")
    }

    /// At the shipped rotation she walks ~2 km against a demonstrated 5 km —
    /// that changes nothing about her model, so she must not be nagged.
    func testAWalkerIsNotOfferedARefitThatWouldChangeNothing() throws {
        let store = freshStore()
        runWholeRace(store, secondsPerLap: 150)

        XCTAssertFalse(
            store.pendingRefitProposals.contains { $0.runnerID == store.runnerB.id },
            "a result inside her demonstrated range teaches the model nothing"
        )
    }

    // MARK: - Reviewability

    /// The figure a person needs in order to spot a contaminated race before
    /// accepting it — a mid-lap bathroom break records as a slow lap, and no
    /// code can tell the difference.
    func testTheProposalReportsTheDemonstratedPaceForReview() throws {
        let store = freshStore()
        runWholeRace(store, secondsPerLap: 160)
        let his = try XCTUnwrap(
            store.pendingRefitProposals.first { $0.runnerID == store.runnerA.id }
        )

        XCTAssertEqual(his.demonstratedSecondsPer400m, 160 / (428 / 400), accuracy: 0.5)
    }
}
