import XCTest
@testable import TrackRelayPlanner

/// Regression guard for a shipped default falling outside the control that
/// edits it.
///
/// The lap-time stepper was hardcoded to `45...180 s` while the app shipped a
/// 259 s default, so that runner's lap time could not be changed at all. The
/// model was happy — it clamps to `20...900 s` — but the UI offered a narrower
/// window, and nothing compared the two.
@MainActor
final class SetupRangeTests: XCTestCase {
    private func freshStore() -> AppStore {
        AppStore(store: InMemoryPersistenceStore())
    }

    // MARK: - Every shipped default must be reachable by its own control

    func testDefaultLapTimesAreInsideTheEditableRange() {
        let store = freshStore()

        XCTAssertTrue(
            RaceRules.lapSecondsRange.contains(store.runnerA.baseLapSeconds),
            "\(store.runnerA.name)'s default \(store.runnerA.baseLapSeconds)s is outside \(RaceRules.lapSecondsRange)"
        )
        // The exact value that regressed.
        XCTAssertTrue(
            RaceRules.lapSecondsRange.contains(store.runnerB.baseLapSeconds),
            "\(store.runnerB.name)'s default \(store.runnerB.baseLapSeconds)s is outside \(RaceRules.lapSecondsRange)"
        )
    }

    func testDefaultFatigueValuesAreInsideTheEditableRange() {
        let store = freshStore()

        XCTAssertTrue(RaceRules.fatigueSecondsRange.contains(store.runnerA.fatiguePerExtraLapSeconds))
        XCTAssertTrue(RaceRules.fatigueSecondsRange.contains(store.runnerB.fatiguePerExtraLapSeconds))
    }

    func testDefaultExchangePenaltyIsInsideTheEditableRange() {
        let store = freshStore()

        XCTAssertTrue(RaceRules.exchangePenaltyRange.contains(store.exchangePenaltySeconds))
    }

    /// **This suite missed the lane parameter entirely.**
    ///
    /// `metersPerCountedLap` shipped stored, persisted, threaded through the
    /// engine and used by the pace display — with no control anywhere in the
    /// UI. The most consequential setting in the app, worth about four laps,
    /// and unreachable. Every test here checks that a default falls inside the
    /// control that edits it, which cannot fail for a parameter that has no
    /// control at all; the guard only ever looked at controls that existed.
    ///
    /// So this asserts reachability directly: the shipped default has to be
    /// one of the options actually offered, not merely inside a range.
    func testDefaultLapDistanceIsReachableFromTheOptionsOffered() {
        let store = freshStore()

        XCTAssertTrue(RaceRules.metersPerCountedLapRange.contains(store.metersPerCountedLap))

        let offered = RaceRules.lapDistanceOptions(including: store.metersPerCountedLap)
        XCTAssertTrue(
            offered.contains { abs($0 - store.metersPerCountedLap) < 0.05 },
            "default \(store.metersPerCountedLap) m isn't among the options the picker offers"
        )
    }

    /// Lane 1 has to be selectable — it's the difference between the projection
    /// being right and being four laps optimistic.
    func testLaneOneIsSelectable() {
        let offered = RaceRules.lapDistanceOptions(including: Physiology.defaultMetersPerCountedLap)
        XCTAssertTrue(offered.contains { abs($0 - Physiology.nominalLapMeters) < 0.05 })
        XCTAssertEqual(RaceRules.laneLabel(forMeters: 400), "Lane 1")
    }

    /// The 2025 value is an inference that can't distinguish an outer lane from
    /// a GPS overmeasure, so it must not be presented as a specific lane.
    func testTheMeasuredDefaultIsNotLabelledAsALane() {
        XCTAssertEqual(
            RaceRules.laneLabel(forMeters: Physiology.defaultMetersPerCountedLap),
            "2025 measured"
        )
    }

    /// A value restored from settings that matches no lane must still appear,
    /// or editing it would silently snap the setting to something else.
    func testACustomStoredValueStillAppearsInTheOptions() {
        let custom = 419.0
        let offered = RaceRules.lapDistanceOptions(including: custom)
        XCTAssertTrue(offered.contains { abs($0 - custom) < 0.05 })
        XCTAssertEqual(offered, offered.sorted())
    }

    func testDefaultFuelPlanIsInsideTheEditableRanges() {
        let store = freshStore()

        XCTAssertTrue(RaceRules.carbsPerHourGramsRange.contains(store.fuelPlan.carbsPerHourGrams))
        XCTAssertTrue(RaceRules.fluidMlPerHourRange.contains(store.fuelPlan.fluidMlPerHour))
        XCTAssertTrue(RaceRules.feedEveryNHandoffsRange.contains(store.fuelPlan.feedEveryNHandoffs))
    }

    func testDefaultMaxConsecutiveLapsIsInsideTheEditableRange() {
        let store = freshStore()
        XCTAssertTrue(RaceRules.maxConsecutiveLapsRange.contains(store.maxConsecutiveLaps))
    }

    // MARK: - UI and model bounds must not drift apart again

    /// The root cause was two different numbers for the same limit. Keeping
    /// them equal is the fix, so assert it rather than trusting a comment.
    func testEditableLapRangeMatchesTheModelClamp() {
        XCTAssertEqual(RaceRules.lapSecondsRange.lowerBound, RaceRules.minimumLapSeconds)
        XCTAssertEqual(RaceRules.lapSecondsRange.upperBound, RaceRules.maximumLapSeconds)
    }

    /// A control must never offer a value the model would silently clamp —
    /// that would show a validation notice for input the UI itself invited.
    func testValuesAtBothEndsOfTheRangeSurviveTheModelUnchanged() {
        for seconds in [RaceRules.lapSecondsRange.lowerBound, RaceRules.lapSecondsRange.upperBound] {
            let runner = Runner(name: "Edge", baseLapSeconds: seconds, fatiguePerExtraLapSeconds: 0)
            XCTAssertEqual(runner.effectiveBaseLapSeconds, seconds, accuracy: 0.0001)
            XCTAssertTrue(
                runner.validationIssues.isEmpty,
                "\(seconds)s is selectable but the model flags it"
            )
        }
    }

    func testFatigueAndPenaltyRangeEndsAlsoSurviveTheModel() {
        for seconds in [RaceRules.fatigueSecondsRange.lowerBound, RaceRules.fatigueSecondsRange.upperBound] {
            let runner = Runner(name: "Edge", baseLapSeconds: 130, fatiguePerExtraLapSeconds: seconds)
            XCTAssertEqual(runner.effectiveFatiguePerExtraLapSeconds, seconds, accuracy: 0.0001)
            XCTAssertTrue(runner.validationIssues.isEmpty)
        }

        for seconds in [RaceRules.exchangePenaltyRange.lowerBound, RaceRules.exchangePenaltyRange.upperBound] {
            XCTAssertEqual(RaceRules.effectiveExchangePenalty(seconds), seconds, accuracy: 0.0001)
            XCTAssertNil(RaceRules.exchangePenaltyIssue(seconds))
        }
    }

    // MARK: - The range has to be usable, not just correct

    /// Whole-second steps across the range; a finer step would take an
    /// impractical number of taps to cross nearly 15 minutes.
    func testLapStepIsWholeSeconds() {
        XCTAssertEqual(RaceRules.lapSecondsStep, 1)
    }

    /// Stepping from a shipped default must land on values the range still
    /// accepts, all the way to the ceiling.
    func testSteppingFromTheDefaultReachesTheTopOfTheRange() {
        let store = freshStore()
        var value = store.runnerB.baseLapSeconds

        while value + RaceRules.lapSecondsStep <= RaceRules.lapSecondsRange.upperBound {
            value += RaceRules.lapSecondsStep
        }

        XCTAssertEqual(value, RaceRules.lapSecondsRange.upperBound, accuracy: RaceRules.lapSecondsStep)
        XCTAssertTrue(RaceRules.lapSecondsRange.contains(value))
    }

    // MARK: - Knock-on effects of the higher ceiling

    /// A lap time at the new ceiling must still produce a sane search space
    /// and a renderable pace rather than a degenerate value.
    func testSlowestSelectableLapStillBehavesEverywhereElse() {
        let slowest = Runner(
            name: "Slowest",
            baseLapSeconds: RaceRules.lapSecondsRange.upperBound,
            fatiguePerExtraLapSeconds: 0
        )

        let block = StrategyBuilder.maxUsefulBlock(for: slowest)
        XCTAssertGreaterThan(block, 0)
        XCTAssertLessThanOrEqual(block, StrategyBuilder.maxSearchedBlock)

        // 900 s per 400 m lap = 2250 s/km.
        XCTAssertEqual(
            TimeFormatting.pacePerKilometre(lapSeconds: slowest.baseLapSeconds),
            "37:30/km"
        )
    }
}
