import XCTest
@testable import TrackRelayPlanner

/// Does the model reproduce the race that actually happened?
///
/// 2025-08-30, this event, run solo: **63 officially counted laps in 10,000 s**,
/// avg HR 156, max 172. Source file: Runalyze activity 146098674 / Strava
/// 15640466803. If the simulator can't land on that, its relay projections
/// aren't worth trusting either.
///
/// Two things the previous version of this test got wrong, both worth stating
/// because they were invisible until the raw file was pulled:
///
/// 1. The quoted lap paces (2:26 / 2:36 / 2:42) are **per 400 m**, but the race
///    counts *laps*, and the file records 428 m per counted lap. Simulating the
///    quoted paces as if they were counted-lap times produced 66-67 laps and
///    the discrepancy was absorbed as "accuracy: 2".
/// 2. ~329 s of that race was spent not running. Folding it into the fade curve
///    would have doubled the apparent fade.
final class DurabilityCalibrationTests: XCTestCase {

    /// The 2025 race as configured for the engine: outer lane, measured
    /// stoppage, no partner and therefore no exchanges.
    private var referenceConditions: RaceConditions {
        RaceConditions(
            exchange: ExchangeCost(handoffSeconds: 0),
            metersPerCountedLap: Physiology.defaultMetersPerCountedLap,
            unplannedStoppageSeconds: Physiology.referenceStoppageSeconds
        )
    }

    /// One runner takes every lap, so durability decay accumulates across the
    /// whole race exactly as it did on the day.
    private func soloResult(base: Double, curve: DurabilityCurve) -> RaceSimulationResult {
        let solo = Runner(
            name: "Solo",
            baseLapSeconds: base,
            fatiguePerExtraLapSeconds: 0,
            durabilityCurve: curve
        )
        // A stand-in partner who never runs: every block goes to the solo runner.
        let unused = Runner(name: "Unused", baseLapSeconds: 600)
        let conditions = referenceConditions

        let sequence = StrategyBuilder.buildLapSequence(
            runnerA: solo,
            runnerB: unused,
            startingRunnerID: solo.id,
            conditions: conditions,
            strategy: .fixedBlocks,
            blockSizeA: RaceRules.maxPlannedLaps,
            blockSizeB: 1
        )
        return RaceSimulator.simulate(
            runnerA: solo,
            runnerB: unused,
            startingRunnerID: solo.id,
            conditions: conditions,
            lapRunnerIDs: sequence
        )
    }

    // MARK: - The gate

    func testDefaultCurveReproducesTheRealResult() {
        let laps = soloResult(
            base: Physiology.referenceSoloBaseLinear,
            curve: .linearFit2025
        ).totalLaps

        XCTAssertEqual(
            laps, SoloBaseline.laps, accuracy: 1,
            "default durability curve gave \(laps) laps against a real result of \(SoloBaseline.laps)"
        )
    }

    /// Getting the total right with the wrong shape is not a pass, so check the
    /// shape too: fatigue must never hand time back.
    func testLapTimesDegradeMonotonically() {
        let legs = soloResult(
            base: Physiology.referenceSoloBaseLinear,
            curve: .linearFit2025
        ).legs

        XCTAssertGreaterThan(legs.count, 50)
        for (earlier, later) in zip(legs, legs.dropFirst()) {
            XCTAssertGreaterThanOrEqual(
                later.splitSeconds, earlier.splitSeconds,
                "lap \(later.lapNumber) came in faster than lap \(earlier.lapNumber)"
            )
        }
        XCTAssertGreaterThan(
            legs.last!.splitSeconds, legs.first!.splitSeconds,
            "a race with no fade at all would mean the durability curve is doing nothing"
        )
    }

    /// **This test exists to prevent a false conclusion.**
    ///
    /// The flat-then-cliff shape reproduces 63 laps just as well as the straight
    /// line does — because total laps is an integral over the curve, and an
    /// integral is very nearly shape-independent. Reproducing the real result is
    /// therefore *not* evidence that the shape is right.
    ///
    /// Fitted to the 2025 stream, a straight line scored SSE 10107 against the
    /// knee model's 10603, and the knee model constrained to 63 laps put its
    /// knee at 4000 s rather than the ~7200 s the felt experience suggests. One
    /// race at this distance cannot locate a knee. Do not "fix" the default to
    /// the knee shape on the strength of this passing.
    func testTheKneeShapeReproducesTheResultEquallyWell() {
        let linear = soloResult(base: Physiology.referenceSoloBaseLinear, curve: .linearFit2025).totalLaps
        let knee = soloResult(base: Physiology.referenceSoloBaseKnee, curve: .kneeFit2025).totalLaps

        XCTAssertEqual(knee, SoloBaseline.laps, accuracy: 1)
        XCTAssertEqual(linear, knee, "two very different shapes, same lap total — the total does not identify the shape")
    }

    // MARK: - The walking partner

    /// She covers ~4 km across the whole race against a recent 5 k walk in
    /// 54:00, so endurance is not her limiter. A runner with no curve must hold
    /// pace exactly, however long the race runs.
    func testAPartnerWithNoCurveHoldsPaceForTheWholeRace() {
        let walker = Runner(name: "Wife", baseLapSeconds: 259, durabilityCurve: nil)
        let conditions = RaceConditions(exchange: ExchangeCost(handoffSeconds: 0))

        // plannedStintLaps: 1 — a curve-less runner must hold pace exactly even at the maximum short-stint credit a `stintRecovery` curve could ever give, which is a real assertion here only because she has none.
        let first = walker.lapTime(consecutiveLap: 1, plannedStintLaps: 1, accumulatedRunningSeconds: 0, conditions: conditions)
        let last = walker.lapTime(consecutiveLap: 1, plannedStintLaps: 1, accumulatedRunningSeconds: 10_000, conditions: conditions)

        XCTAssertEqual(first, last, accuracy: 0.0001)
        XCTAssertEqual(first, 259 * conditions.lapDistanceFactor, accuracy: 0.0001)
    }

    // MARK: - Lane conversion

    /// The distinction the previous model collapsed: a pace is per 400 m, a
    /// counted lap on an outer lane is longer, and the engine needs the latter.
    func testCountedLapIsLongerThanThePaceItWasEnteredAs() {
        let runner = Runner(name: "You", baseLapSeconds: 130)
        let lane1 = RaceConditions(metersPerCountedLap: 400)
        let outer = RaceConditions(metersPerCountedLap: 428)

        XCTAssertEqual(runner.lapTime(consecutiveLap: 1, plannedStintLaps: 1, accumulatedRunningSeconds: 0, conditions: lane1), 130, accuracy: 0.0001)
        XCTAssertEqual(runner.lapTime(consecutiveLap: 1, plannedStintLaps: 1, accumulatedRunningSeconds: 0, conditions: outer), 139.1, accuracy: 0.05)
    }

    /// Decay is driven by the runner's own running time, not the race clock.
    /// This is what should make a relay worth running: resting keeps you
    /// earlier on the curve than a solo runner at the same point in the race.
    func testDecayFollowsRunningTimeNotRaceClock() {
        let curve = DurabilityCurve.linearFit2025
        XCTAssertEqual(curve.extraSeconds(accumulatedRunningSeconds: 0), 0, accuracy: 0.0001)
        XCTAssertLessThan(
            curve.extraSeconds(accumulatedRunningSeconds: 5_000),
            curve.extraSeconds(accumulatedRunningSeconds: 10_000)
        )
        // Negative or nonsense input must not speed anyone up.
        XCTAssertEqual(curve.extraSeconds(accumulatedRunningSeconds: -500), 0, accuracy: 0.0001)
    }
}
