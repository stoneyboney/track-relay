import XCTest
@testable import TrackRelayPlanner

/// Pace is derived display only — seconds stay the stored value. These tests
/// pin the conversion and, importantly, the edges where a naive implementation
/// produces something wrong rather than merely ugly.
final class PaceFormattingTests: XCTestCase {
    // MARK: - The paces this app is actually used at

    func testTypicalRunningLap() {
        // 130 s per 400 m lap = 325 s/km.
        XCTAssertEqual(TimeFormatting.pacePerKilometre(lapSeconds: 130), "5:25/km")
    }

    func testTypicalWalkingLap() {
        // 260 s per lap = 650 s/km.
        XCTAssertEqual(TimeFormatting.pacePerKilometre(lapSeconds: 260), "10:50/km")
    }

    func testRealWifeWalkingPace() {
        // The app's actual default: 4:19/lap.
        XCTAssertEqual(TimeFormatting.pacePerKilometre(lapSeconds: 259), "10:48/km")
    }

    // MARK: - Pace must mean the same thing on every screen

    /// **The invariant that actually broke.**
    ///
    /// Phase 1 changed what `LapLeg.splitSeconds` means: it used to be a pace
    /// per 400 m, and became the time for a *counted lap*, which covers
    /// `conditions.metersPerCountedLap` — 428 m on an outer lane. Every test
    /// in this suite kept passing, because they all exercise the formatter in
    /// isolation and the formatter was never wrong. Its *callers* changed
    /// meaning underneath it, and Team setup started disagreeing with Race
    /// plan about the same runner at the same effort (5:25/km vs 5:48/km).
    ///
    /// Asserted end to end — Setup's input against the plan the engine
    /// generates from it — because that comparison is what a person actually
    /// makes, and it is the thing a unit test of the formatter cannot see.
    func testSetupPaceAndGeneratedLapPaceAgreeForTheSameRunner() {
        for metersPerCountedLap in [400.0, 428.0, 450.0] {
            let you = Runner(
                name: "You",
                baseLapSeconds: 130,
                fatiguePerExtraLapSeconds: 0,
                durabilityCurve: nil
            )
            let wife = Runner(name: "Wife", baseLapSeconds: 259)
            let plan = StrategyBuilder.makePlan(
                runnerA: you,
                runnerB: wife,
                startingRunnerID: you.id,
                conditions: RaceConditions(
                    exchange: ExchangeCost(handoffSeconds: 0),
                    metersPerCountedLap: metersPerCountedLap
                ),
                strategy: .fixedBlocks,
                blockSizeA: 6,
                blockSizeB: 1
            )

            // What Team setup shows: a pace per 400 m, straight off the runner.
            let setupPace = TimeFormatting.pacePerKilometre(lapSeconds: you.baseLapSeconds)

            // What Race plan and Race day show for that same runner's first
            // lap. Goes through the same `plan.pace(for:)` the views call, so
            // this guards the call site rather than re-deriving the answer.
            let firstLeg = plan.legs.first { $0.runnerID == you.id }
            let planPace = plan.pace(for: firstLeg!)

            XCTAssertEqual(
                planPace, setupPace,
                "at \(Int(metersPerCountedLap)) m per counted lap, Race plan showed \(planPace) "
                + "for the runner Team setup shows as \(setupPace)"
            )
        }
    }

    /// No fade, no handoff cost: a runner's every lap is the same effort, so
    /// every lap in the plan must read as the same pace — including the last
    /// one, not just the first.
    func testEveryLapOfASteadyRunnerReadsAsTheSamePace() {
        let you = Runner(name: "You", baseLapSeconds: 130)
        let wife = Runner(name: "Wife", baseLapSeconds: 259)
        let conditions = RaceConditions(
            exchange: ExchangeCost(handoffSeconds: 0),
            metersPerCountedLap: Physiology.defaultMetersPerCountedLap
        )
        let plan = StrategyBuilder.makePlan(
            runnerA: you, runnerB: wife, startingRunnerID: you.id,
            conditions: conditions, strategy: .fixedBlocks, blockSizeA: 6, blockSizeB: 1
        )

        let paces = Set(
            plan.legs
                .filter { $0.runnerID == you.id }
                .map { plan.pace(for: $0) }
        )

        XCTAssertEqual(paces, ["5:25/km"])
    }

    /// The default keeps every existing pace-domain call site — Team setup,
    /// the Strategy lab tiles — working unchanged.
    func testDefaultMetersPerLapIsTheNominalLap() {
        XCTAssertEqual(
            TimeFormatting.pacePerKilometre(lapSeconds: 130),
            TimeFormatting.pacePerKilometre(lapSeconds: 130, metersPerLap: Double(RaceRules.lapMeters))
        )
    }

    func testLongerCountedLapReadsAsAFasterPaceForTheSameSplit() {
        // Same elapsed time, more ground covered, so the pace must be quicker.
        let nominal = TimeFormatting.pacePerKilometre(lapSeconds: 139.1, metersPerLap: 400)
        let outerLane = TimeFormatting.pacePerKilometre(lapSeconds: 139.1, metersPerLap: 428)

        XCTAssertEqual(nominal, "5:48/km")
        XCTAssertEqual(outerLane, "5:25/km")
    }

    // MARK: - Formatting

    func testSecondsAreZeroPadded() {
        // 122 s per lap = 305 s/km -> 5:05, not 5:5.
        XCTAssertEqual(TimeFormatting.pacePerKilometre(lapSeconds: 122), "5:05/km")
    }

    func testMinutesAreNotPadded() {
        let pace = TimeFormatting.pacePerKilometre(lapSeconds: 130)
        XCTAssertFalse(pace.hasPrefix("0"))
        XCTAssertTrue(pace.hasPrefix("5:"))
    }

    func testExactMinuteHasNoStraySeconds() {
        // 120 s per lap = exactly 300 s/km.
        XCTAssertEqual(TimeFormatting.pacePerKilometre(lapSeconds: 120), "5:00/km")
    }

    /// Rounding the total before splitting is what stops 0:60 appearing.
    func testRoundingCarriesIntoTheMinute() {
        // 23.84 s per lap = 59.6 s/km, which rounds to 60 -> must read 1:00.
        XCTAssertEqual(TimeFormatting.pacePerKilometre(lapSeconds: 23.84), "1:00/km")
    }

    func testRoundsToNearestSecond() {
        // 130.2 s per lap = 325.5 s/km -> rounds to 326 -> 5:26.
        XCTAssertEqual(TimeFormatting.pacePerKilometre(lapSeconds: 130.2), "5:26/km")
        // 130.1 s per lap = 325.25 s/km -> rounds to 325 -> 5:25.
        XCTAssertEqual(TimeFormatting.pacePerKilometre(lapSeconds: 130.1), "5:25/km")
    }

    // MARK: - The range this actually gets used across

    func testCoversTheFullUsableRange() {
        // Roughly 2:00 to 4:40 per lap, per the paces in play.
        XCTAssertEqual(TimeFormatting.pacePerKilometre(lapSeconds: 120), "5:00/km")
        XCTAssertEqual(TimeFormatting.pacePerKilometre(lapSeconds: 280), "11:40/km")
    }

    // MARK: - Invalid input

    /// The formatter doesn't assume the model clamped first.
    func testNonPositiveLapTimesShowAPlaceholder() {
        XCTAssertEqual(TimeFormatting.pacePerKilometre(lapSeconds: 0), TimeFormatting.pacePlaceholder)
        XCTAssertEqual(TimeFormatting.pacePerKilometre(lapSeconds: -1), TimeFormatting.pacePlaceholder)
        XCTAssertEqual(TimeFormatting.pacePerKilometre(lapSeconds: -999), TimeFormatting.pacePlaceholder)
    }

    func testNonFiniteLapTimesShowAPlaceholder() {
        XCTAssertEqual(TimeFormatting.pacePerKilometre(lapSeconds: .nan), TimeFormatting.pacePlaceholder)
        XCTAssertEqual(TimeFormatting.pacePerKilometre(lapSeconds: .infinity), TimeFormatting.pacePlaceholder)
    }

    // MARK: - Derived multiplier

    /// 400 m laps means 2.5 laps per km, but the value must follow from the
    /// track distance rather than being written down as a literal.
    func testMultiplierIsDerivedFromLapDistance() {
        XCTAssertEqual(TimeFormatting.lapsPerKilometre, 2.5, accuracy: 0.0001)
        XCTAssertEqual(
            TimeFormatting.lapsPerKilometre,
            1000 / Double(RaceRules.lapMeters),
            accuracy: 0.0001,
            "multiplier should be derived from RaceRules.lapMeters, not hardcoded"
        )
    }

    /// A lap of exactly one kilometre should read as its own lap time, which
    /// only holds if the multiplier really is distance-derived.
    func testAKilometreLapWouldPaceAsItsOwnLapTime() {
        let lapsPerKm = TimeFormatting.lapsPerKilometre
        let oneKilometreLapSeconds = 300.0 / lapsPerKm
        XCTAssertEqual(TimeFormatting.pacePerKilometre(lapSeconds: oneKilometreLapSeconds), "5:00/km")
    }

    // MARK: - Accessibility

    /// VoiceOver should say the words, not read "5:25" as a clock time.
    func testAccessibilityLabelIsSpokenNotGlyphs() {
        let label = TimeFormatting.pacePerKilometreAccessibilityLabel(lapSeconds: 130)
        XCTAssertEqual(label, "5 minutes 25 seconds per kilometre")
        XCTAssertFalse(label.contains(":"))
        XCTAssertFalse(label.contains("/"))
    }

    func testAccessibilityLabelOmitsZeroSeconds() {
        XCTAssertEqual(
            TimeFormatting.pacePerKilometreAccessibilityLabel(lapSeconds: 120),
            "5 minutes per kilometre"
        )
    }

    func testAccessibilityLabelUsesSingularWhereAppropriate() {
        // 24.4 s per lap = 61 s/km -> 1 minute 1 second.
        XCTAssertEqual(
            TimeFormatting.pacePerKilometreAccessibilityLabel(lapSeconds: 24.4),
            "1 minute 1 second per kilometre"
        )
    }

    func testAccessibilityLabelForInvalidInput() {
        XCTAssertEqual(
            TimeFormatting.pacePerKilometreAccessibilityLabel(lapSeconds: 0),
            "Pace unavailable"
        )
    }
}
