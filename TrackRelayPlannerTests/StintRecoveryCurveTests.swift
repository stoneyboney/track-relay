import XCTest
@testable import TrackRelayPlanner

/// `StintRecoveryCurve` is a separate mechanism from `DurabilityCurve` —
/// pace as a function of *stint length*, not of *total running time* — and
/// the two are only safe to compose because this one is a provable no-op at
/// the exact scenario `DurabilityCalibrationTests` constrains: one enormous
/// stint. These tests pin that property directly, rather than relying on the
/// calibration suite happening to stay green.
final class StintRecoveryCurveTests: XCTestCase {
    private let curve = StintRecoveryCurve.provisional

    // MARK: - The no-double-counting invariant

    func testCreditVanishesAtAnEnormousStint() {
        XCTAssertEqual(curve.credit(stintLaps: RaceRules.maxPlannedLaps), 0, accuracy: 1e-6)
    }

    func testStintPaceAtAnEnormousStintEqualsTheFlatBaseExactly() {
        let runner = Runner(name: "You", baseLapSeconds: 138, stintRecovery: curve)
        XCTAssertEqual(
            runner.stintPaceSeconds(stintLaps: RaceRules.maxPlannedLaps),
            runner.effectiveBaseLapSeconds,
            accuracy: 1e-6
        )
    }

    /// The exact scenario the calibration gate runs: one continuous stint
    /// covering the whole race. A `stintRecovery` curve must not move this —
    /// pinned directly rather than trusted to stay true because the gate
    /// happens to still pass.
    func testSoloScaleStintIsUnaffectedByStintRecoveryEitherWay() {
        let withoutCurve = Runner(
            name: "Solo", baseLapSeconds: 132.314, durabilityCurve: .linearFit2025, stintRecovery: nil
        )
        let withCurve = Runner(
            name: "Solo", baseLapSeconds: 132.314, durabilityCurve: .linearFit2025, stintRecovery: .provisional
        )
        let conditions = RaceConditions(exchange: ExchangeCost(handoffSeconds: 0))

        for accumulated in stride(from: 0.0, through: 9000.0, by: 1500.0) {
            let a = withoutCurve.lapTime(
                consecutiveLap: 1, plannedStintLaps: RaceRules.maxPlannedLaps,
                accumulatedRunningSeconds: accumulated, conditions: conditions
            )
            let b = withCurve.lapTime(
                consecutiveLap: 1, plannedStintLaps: RaceRules.maxPlannedLaps,
                accumulatedRunningSeconds: accumulated, conditions: conditions
            )
            XCTAssertEqual(a, b, accuracy: 1e-6, "diverged at \(accumulated)s accumulated running")
        }
    }

    // MARK: - Shape

    func testCreditIsMonotonicallyNonIncreasingAsStintLengthGrows() {
        let laps = [1, 2, 3, 4, 6, 8, 10, 12, 20, 32, 60]
        let credits = laps.map { curve.credit(stintLaps: $0) }
        for (earlier, later) in zip(credits, credits.dropFirst()) {
            XCTAssertLessThanOrEqual(later, earlier)
        }
    }

    func testStintPaceIsMonotonicallyNonDecreasingAsStintLengthGrows() {
        let runner = Runner(name: "You", baseLapSeconds: 138, stintRecovery: curve)
        let laps = [1, 2, 3, 4, 6, 8, 10, 12, 20, 32, 60]
        let paces = laps.map { runner.stintPaceSeconds(stintLaps: $0) }
        for (earlier, later) in zip(paces, paces.dropFirst()) {
            XCTAssertLessThanOrEqual(earlier, later)
        }
    }

    func testCreditIsFlooredAtZeroForDegenerateInput() {
        let backwards = StintRecoveryCurve(restCreditSeconds: 5, decayPerExtraLap: -1)
        XCTAssertGreaterThanOrEqual(backwards.credit(stintLaps: 1), 0)
    }

    /// A credit larger than the base would let a one-lap stint fit unbounded
    /// laps into the race — same reasoning as `effectiveBaseLapSeconds`'s own
    /// floor.
    func testStintPaceIsFlooredEvenForAnExtremeCredit() {
        let extreme = StintRecoveryCurve(restCreditSeconds: 10_000, decayPerExtraLap: 0.001)
        let runner = Runner(name: "You", baseLapSeconds: 138, stintRecovery: extreme)
        XCTAssertEqual(runner.stintPaceSeconds(stintLaps: 1), RaceRules.minimumLapSeconds)
    }

    func testNoStintRecoveryMeansPaceIsFlatRegardlessOfStintLength() {
        let runner = Runner(name: "Wife", baseLapSeconds: 259, stintRecovery: nil)
        XCTAssertEqual(runner.stintPaceSeconds(stintLaps: 1), runner.stintPaceSeconds(stintLaps: 60))
    }
}
