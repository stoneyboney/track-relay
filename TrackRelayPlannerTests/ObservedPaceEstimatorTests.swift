import XCTest
@testable import TrackRelayPlanner

/// Race day used to re-simulate, when it re-simulated at all, from the
/// pre-race assumptions — exactly the numbers this app can't know in advance.
/// These tests drive the estimator with synthetic lap sequences rather than a
/// real race, so the blending, the fade detection, and — most importantly —
/// the guardrail direction can each be checked in isolation.
final class ObservedPaceEstimatorTests: XCTestCase {

    /// A large block size so the whole synthetic window is one uninterrupted
    /// stint for the fitted runner — no handoffs to account for while
    /// constructing synthetic splits, and enough headroom for the recommendation
    /// search to have somewhere to move in either direction.
    private let you = Runner(
        name: "You",
        baseLapSeconds: 130,
        fatiguePerExtraLapSeconds: 0.3,
        durabilityCurve: .linearFit2025
    )
    private let wife = Runner(name: "Wife", baseLapSeconds: 259, fatiguePerExtraLapSeconds: 0)

    private func makePlan(blockSizeA: Int = 20) -> RelayPlan {
        StrategyBuilder.makePlan(
            runnerA: you,
            runnerB: wife,
            startingRunnerID: you.id,
            conditions: RaceConditions(exchange: ExchangeCost(handoffSeconds: 2), metersPerCountedLap: 400),
            strategy: .fixedBlocks,
            blockSizeA: blockSizeA,
            blockSizeB: 1
        )
    }

    /// Builds `count` completed legs, all run by `you`, with the given
    /// per-lap split times. No handoffs occur inside this window, so
    /// `cumulativeSeconds` is a plain running sum of the splits.
    private func legs(splits: [Double]) -> [LapLeg] {
        var elapsed = 0.0
        return splits.enumerated().map { index, split in
            elapsed += split
            return LapLeg(lapNumber: index + 1, runnerID: you.id, splitSeconds: split, cumulativeSeconds: elapsed)
        }
    }

    // MARK: - Steady: observed matches the plan exactly

    /// Zero within-stint fatigue deliberately: the fit has no within-stint
    /// term of its own (documented below, in the guardrail test), so any
    /// nonzero value here would let real within-stint growth leak into the
    /// cumulative-slope estimate and drift the projection even while matching
    /// the plan. This test isolates the thing it's meant to check — that
    /// matching the *durability curve* exactly doesn't move the forecast.
    func testSteadyPaceMatchingThePlanProjectsThePlannedTotal() {
        let steady = Runner(name: "You", baseLapSeconds: 130, durabilityCurve: .linearFit2025)
        let plan = StrategyBuilder.makePlan(
            runnerA: steady, runnerB: wife, startingRunnerID: steady.id,
            conditions: RaceConditions(exchange: ExchangeCost(handoffSeconds: 2), metersPerCountedLap: 400),
            strategy: .fixedBlocks, blockSizeA: 20, blockSizeB: 1
        )
        // The plan's own first 15 legs, verbatim — exactly what the engine
        // itself predicts for this runner, so there is nothing to drift from.
        let completed = Array(plan.legs.prefix(15))
        XCTAssertTrue(completed.allSatisfy { $0.runnerID == steady.id }, "test setup: block 1 should cover all 15 laps")

        let projection = ObservedPaceEstimator.project(plan: plan, completedLegs: completed)

        XCTAssertEqual(projection.liveLaps, projection.plannedLaps, "matching the plan exactly should not move the forecast")
        XCTAssertFalse(projection.fadeIsAcceleratingBeyondPlan)
        XCTAssertNil(projection.suggestedBlockSizeA, "on-plan pace shouldn't generate a standing rotation tip")
        XCTAssertGreaterThan(projection.confidence, 0, "15 logged laps should carry some weight")
    }

    // MARK: - Fading: observed decay is steeper than the curve this runner was planned against

    func testFadingFasterThanPlannedIsDetectedAndLowersTheProjection() {
        let plan = makePlan()
        // Each successive lap costs noticeably more than the durability curve
        // predicts — a real fade, not lap-to-lap noise.
        let splits = (0..<15).map { i in 130.0 + Double(i) * 1.2 }
        let projection = ObservedPaceEstimator.project(plan: plan, completedLegs: legs(splits: splits))

        XCTAssertTrue(projection.fadeIsAcceleratingBeyondPlan)
        XCTAssertLessThan(projection.liveLaps, projection.plannedLaps)
    }

    /// **The guardrail.** However the search resolves, it must never propose
    /// asking a fading runner to run a *longer* stretch than they're already
    /// on. `nil` — meaning the search found nothing that helps — is also an
    /// acceptable outcome and must not be treated as a failure to search.
    func testGuardrailNeverSuggestsLengtheningWhileFading() {
        let plan = makePlan()
        let splits = (0..<15).map { i in 130.0 + Double(i) * 1.2 }
        let projection = ObservedPaceEstimator.project(plan: plan, completedLegs: legs(splits: splits))

        XCTAssertTrue(projection.fadeIsAcceleratingBeyondPlan, "test setup should actually trigger the guardrail path")
        if let suggested = projection.suggestedBlockSizeA {
            XCTAssertLessThanOrEqual(suggested, plan.blockSizeA)
        }
    }

    /// Forces a real improvement inside the guardrail's allowed direction: a
    /// large within-stint fatigue term makes a long, fading block genuinely
    /// worse than a shorter one, so the search has something legitimate to
    /// find without ever looking above the current block size.
    /// Also documents a real limitation: the fit doesn't separate within-stint
    /// growth from cumulative decay, so a runner with a large within-stint
    /// term reads as "fading beyond plan" even when matching the plan
    /// exactly — the within-stint growth gets misattributed to the cumulative
    /// slope. That bias only ever pushes the search toward the *more*
    /// cautious, shrink-only branch, never the other way, so it is a
    /// conservative distortion rather than a dangerous one — worth knowing
    /// about, not worth fixing under this phase's scope. (A much larger
    /// within-stint term was tried first and made the conflation swamp the
    /// comparison entirely — the inflated cumulative slope compounds forward
    /// across the *whole* remaining race and dwarfs the one stint's worth of
    /// difference between candidates. 3.0 s/lap is validated numerically to
    /// leave the two effects distinguishable.)
    func testGuardrailCanStillFindAShorterStintWorthRecommending() {
        // A within-stint penalty makes a long block genuinely costly: by lap
        // 24 of an unbroken stint the penalty alone adds 3 × 23 = 69 s.
        // The recommendation search finishes the *current* stint as already
        // committed (9 laps still remain in this 24-block) and only proposes
        // a shorter pattern from the *next* handoff onward.
        let highWithinStint = Runner(
            name: "You", baseLapSeconds: 130, fatiguePerExtraLapSeconds: 3.0, durabilityCurve: .linearFit2025
        )
        let plan = StrategyBuilder.makePlan(
            runnerA: highWithinStint, runnerB: wife, startingRunnerID: highWithinStint.id,
            conditions: RaceConditions(exchange: ExchangeCost(handoffSeconds: 2), metersPerCountedLap: 400),
            strategy: .fixedBlocks, blockSizeA: 24, blockSizeB: 1
        )
        let completed = Array(plan.legs.prefix(15))
        XCTAssertTrue(completed.allSatisfy { $0.runnerID == highWithinStint.id }, "test setup: 15 laps still inside the first 24-block")

        let projection = ObservedPaceEstimator.project(plan: plan, completedLegs: completed)

        XCTAssertTrue(projection.fadeIsAcceleratingBeyondPlan, "8 s/lap of within-stint growth reads as fade under the current fit — see doc comment above")
        XCTAssertNotNil(projection.suggestedBlockSizeA, "a steep within-stint penalty on a 24-lap block should make a shorter next stint pay off")
        if let suggested = projection.suggestedBlockSizeA {
            XCTAssertLessThan(suggested, plan.blockSizeA)
        }
    }

    // MARK: - Negative split: observed pace is improving on the plan

    func testNegativeSplitIsNotFlaggedAsFadingAndRaisesTheProjection() {
        let plan = makePlan()
        // Getting meaningfully faster, not slower, than the curve predicts.
        let splits = (0..<15).map { i in max(90.0, 128.0 - Double(i) * 3.0) }
        let projection = ObservedPaceEstimator.project(plan: plan, completedLegs: legs(splits: splits))

        XCTAssertFalse(projection.fadeIsAcceleratingBeyondPlan)
        XCTAssertGreaterThan(projection.liveLaps, projection.plannedLaps)
    }

    /// With no reason to hold back, the search may recommend lengthening —
    /// matching the brief's own example ("lengthening stints to 7 projects
    /// 66"). This is the one case the guardrail must *not* suppress.
    func testUnrestrictedSearchMayRecommendLengthening() {
        let plan = makePlan()
        let splits = (0..<15).map { i in max(90.0, 128.0 - Double(i) * 3.0) }
        let projection = ObservedPaceEstimator.project(plan: plan, completedLegs: legs(splits: splits))

        XCTAssertNotNil(projection.suggestedBlockSizeA)
        if let suggested = projection.suggestedBlockSizeA {
            XCTAssertGreaterThan(suggested, plan.blockSizeA)
        }
    }

    /// A negative-split window regressing to a negative slope must not be
    /// extrapolated into a runner who keeps speeding up forever — the
    /// projection should stay bounded, not blow up toward absurd totals.
    func testNegativeSplitDoesNotExtrapolateIntoAnUnboundedFinish() {
        let plan = makePlan()
        let splits = (0..<15).map { i in max(90.0, 128.0 - Double(i) * 3.0) }
        let projection = ObservedPaceEstimator.project(plan: plan, completedLegs: legs(splits: splits))

        XCTAssertLessThan(projection.liveLaps, 120, "a few fast laps should not imply this many more laps than the plan")
    }

    // MARK: - Blending weight

    /// Six laps should barely move the forecast; the fit should not be
    /// allowed to swing the projection off two or three fast laps.
    func testAFewLapsCarryLittleWeight() {
        let plan = makePlan()
        let splits = (0..<3).map { _ in 100.0 } // dramatically, implausibly fast
        let projection = ObservedPaceEstimator.project(plan: plan, completedLegs: legs(splits: splits))

        XCTAssertLessThan(projection.confidence, 0.3, "three laps should still be dominated by the prior")
    }

    func testManyLapsCarryMostOfTheWeight() {
        let plan = makePlan()
        let splits = (0..<40).map { _ in 100.0 }
        let projection = ObservedPaceEstimator.project(plan: plan, completedLegs: legs(splits: splits))

        XCTAssertGreaterThan(projection.confidence, 0.7, "forty laps of consistent data should dominate the prior")
    }

    // MARK: - A runner with no curve is never treated as fitted

    func testAPartnerWithNoCurveNeverDrivesTheRecommendation() {
        let plan = makePlan()
        // Only she has run; she has no durability curve, so there's nothing
        // to fit and no runner the recommendation search is "about".
        let wifeLegs = [LapLeg(lapNumber: 1, runnerID: wife.id, splitSeconds: 400, cumulativeSeconds: 400)]
        let projection = ObservedPaceEstimator.project(plan: plan, completedLegs: wifeLegs)

        XCTAssertEqual(projection.confidence, 0)
        XCTAssertNil(projection.suggestedBlockSizeA)
    }
}
