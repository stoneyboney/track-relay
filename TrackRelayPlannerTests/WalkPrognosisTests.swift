import XCTest
@testable import TrackRelayPlanner

final class WalkPrognosisTests: XCTestCase {
    private var walk5k: RaceAnchor { .reference5kWalk }

    /// What the shipped 10:1 rotation actually asks of her: 5 counted laps.
    private var shippedTargetMeters: Double { 5 * Physiology.defaultMetersPerCountedLap }

    private func walker(anchors: [RaceAnchor] = [.reference5kWalk]) -> Runner {
        Runner(name: "Wife", baseLapSeconds: 259, kind: .walker, anchors: anchors)
    }

    // MARK: - The demonstrated result is the model

    func testDemonstratedWalkConvertsToTheShippedBasePace() {
        XCTAssertEqual(walk5k.secondsPer400m, 259.2, accuracy: 0.1)
    }

    func testWithinDemonstratedRangeThePaceIsTheDemonstratedPace() throws {
        let prognosis = try XCTUnwrap(
            WalkPrognosisEngine.prognosis(anchor: walk5k, targetWalkingMeters: shippedTargetMeters)
        )

        XCTAssertTrue(prognosis.isWithinDemonstratedRange)
        XCTAssertEqual(prognosis.secondsPer400m, walk5k.secondsPer400m, accuracy: 0.001)
    }

    /// The explicit requirement: across the range this race actually asks of
    /// her, the estimate is *constant*. No invented fatigue curve.
    func testEstimateIsFlatAcrossTheWholeDemonstratedRange() throws {
        var paces: [Double] = []
        for laps in 1...11 {   // 11 laps x 428 m = 4.7 km, still under 5 km
            let prognosis = try XCTUnwrap(
                WalkPrognosisEngine.prognosis(
                    anchor: walk5k,
                    targetWalkingMeters: Double(laps) * Physiology.defaultMetersPerCountedLap
                )
            )
            XCTAssertTrue(prognosis.isWithinDemonstratedRange, "\(laps) laps should be in range")
            paces.append(prognosis.secondsPer400m)
        }

        XCTAssertEqual(paces.min() ?? 0, paces.max() ?? 0, accuracy: 0.001, "must be flat, not faded")
    }

    /// A short walk must not be reported as *faster* than the demonstrated
    /// pace. The 5 km walk isn't known to have been maximal, so reading a
    /// speed-up out of it would be inventing a race result.
    func testAShortWalkIsNotReportedAsFasterThanDemonstrated() throws {
        let prognosis = try XCTUnwrap(
            WalkPrognosisEngine.prognosis(anchor: walk5k, targetWalkingMeters: 800)
        )
        XCTAssertEqual(prognosis.secondsPer400m, walk5k.secondsPer400m, accuracy: 0.001)
    }

    func testBeyondDemonstratedRangeFadesAndSaysSo() throws {
        let inRange = try XCTUnwrap(
            WalkPrognosisEngine.prognosis(anchor: walk5k, targetWalkingMeters: 4_500)
        )
        let beyond = try XCTUnwrap(
            WalkPrognosisEngine.prognosis(anchor: walk5k, targetWalkingMeters: 9_000)
        )

        XCTAssertTrue(inRange.isWithinDemonstratedRange)
        XCTAssertFalse(beyond.isWithinDemonstratedRange)
        XCTAssertGreaterThan(beyond.secondsPer400m, inRange.secondsPer400m)
        XCTAssertEqual(beyond.confidence, .low)
        XCTAssertEqual(inRange.confidence, .moderate)
    }

    /// The band around a single result is measurement uncertainty, not fade —
    /// so it must not widen with distance inside the demonstrated range.
    func testTheBandDoesNotWidenWithDistanceInsideTheDemonstratedRange() throws {
        func spread(_ meters: Double) throws -> Double {
            let p = try XCTUnwrap(
                WalkPrognosisEngine.prognosis(anchor: walk5k, targetWalkingMeters: meters)
            )
            return p.slowestSecondsPer400m - p.fastestSecondsPer400m
        }
        XCTAssertEqual(try spread(1_000), try spread(4_500), accuracy: 0.001)
    }

    func testNoAnchorMeansNoEstimateRatherThanAGuess() {
        XCTAssertNil(WalkPrognosisEngine.prognosis(anchor: nil, targetWalkingMeters: 2_000))
        XCTAssertNil(PaceSuggestion.make(for: walker(anchors: []), targetRunningMeters: 2_000))
    }

    // MARK: - The structural guarantee

    /// **The Phase 2 requirement, asserted rather than intended.** A walker's
    /// suggestion must be identical whether or not physiological ceilings are
    /// present, because those inputs are meaningless for her. Routing on
    /// `RunnerKind` is what makes this impossible to break by accident.
    func testAWalkerIgnoresCriticalPowerLTHRAndVO2maxEntirely() throws {
        var withCeilings = walker()
        withCeilings.profile = AthleteProfile(
            criticalPowerWatts: 304,
            bodyMassKg: 78.6,
            lactateThresholdSecondsPerKm: 293,
            lactateThresholdHR: 170,
            vo2max: 52
        )

        let plain = try XCTUnwrap(
            PaceSuggestion.make(for: walker(), targetRunningMeters: shippedTargetMeters)
        )
        let loaded = try XCTUnwrap(
            PaceSuggestion.make(for: withCeilings, targetRunningMeters: shippedTargetMeters)
        )

        XCTAssertEqual(plain, loaded, "physiological ceilings must not reach a walker's model")
    }

    func testAWalkerAlwaysRoutesToTheWalkModel() throws {
        let suggestion = try XCTUnwrap(
            PaceSuggestion.make(for: walker(), targetRunningMeters: shippedTargetMeters)
        )
        guard case .walker = suggestion else {
            return XCTFail("a walker must never produce a runner prognosis")
        }
    }

    func testARunnerAlwaysRoutesToTheRunnerModel() throws {
        let runner = Runner(
            name: "You", baseLapSeconds: 138, kind: .runner,
            profile: .reference, anchors: [.reference10K, .solo2025]
        )
        let suggestion = try XCTUnwrap(
            PaceSuggestion.make(for: runner, targetRunningMeters: 55 * Physiology.defaultMetersPerCountedLap)
        )
        guard case .runner = suggestion else {
            return XCTFail("a runner must use the physiological model")
        }
    }

    // MARK: - Shipped defaults

    @MainActor
    func testShippedDefaultsGiveEachAthleteTheRightModelAndCalibration() {
        let store = AppStore(store: InMemoryPersistenceStore())

        XCTAssertEqual(store.runnerA.kind, .runner)
        XCTAssertNotNil(store.runnerA.profile)
        XCTAssertTrue(
            store.runnerA.effectiveDurabilityExponent.isCalibrated,
            "runner A ships with two anchors, so their fade rate is fitted, not textbook"
        )
        XCTAssertEqual(store.runnerA.effectiveDurabilityExponent.value, 1.289, accuracy: 0.02)

        XCTAssertEqual(store.runnerB.kind, .walker)
        XCTAssertNil(store.runnerB.profile, "the walker must not ship with physiological ceilings")
        XCTAssertEqual(store.runnerB.anchors.map(\.label), ["5 km walk"])
    }

    /// Each shipped `baseLapSeconds` should be consistent with what that
    /// athlete's own suggestion produces — otherwise the app would open
    /// disagreeing with itself.
    @MainActor
    func testShippedBasePacesAgreeWithTheirOwnSuggestions() throws {
        let store = AppStore(store: InMemoryPersistenceStore())

        let hers = try XCTUnwrap(
            PaceSuggestion.make(for: store.runnerB, targetRunningMeters: shippedTargetMeters)
        )
        XCTAssertEqual(hers.suggestedSecondsPer400m, store.runnerB.baseLapSeconds, accuracy: 1)

        let his = try XCTUnwrap(
            PaceSuggestion.make(
                for: store.runnerA,
                targetRunningMeters: 55 * Physiology.defaultMetersPerCountedLap
            )
        )
        XCTAssertEqual(his.suggestedSecondsPer400m, store.runnerA.baseLapSeconds, accuracy: 3)
    }

    // MARK: - Persistence

    @MainActor
    func testPrognosisInputsSurviveARelaunch() {
        let store = InMemoryPersistenceStore()

        let first = AppStore(store: store)
        first.runnerA.anchors.append(
            RaceAnchor(label: "Half PB", distanceMeters: 21_097, runningSeconds: 6_600)
        )
        first.runnerB.kind = .walker
        first.save()

        let relaunched = AppStore(store: store)

        XCTAssertEqual(relaunched.runnerA.anchors.count, 3)
        XCTAssertEqual(relaunched.runnerA.anchors.last?.label, "Half PB")
        XCTAssertEqual(relaunched.runnerA.profile, AthleteProfile.reference)
        XCTAssertEqual(relaunched.runnerB.kind, .walker)
    }
}
