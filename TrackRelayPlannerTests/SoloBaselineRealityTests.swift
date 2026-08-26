import XCTest
@testable import TrackRelayPlanner

/// Does the model reproduce a race that actually happened?
///
/// On 2025-08-30 this event was run solo: **63 officially completed laps** in
/// 10,000 s (~2:39/lap average, fading from roughly 2:26 early to 2:42 late).
/// If the simulator can't land near that, its relay projections aren't worth
/// trusting either.
final class SoloBaselineRealityTests: XCTestCase {
    /// One runner takes every lap, so fatigue accumulates for the whole race
    /// and never resets the way it would at a handoff.
    private func soloLaps(baseLapSeconds: Double, fatiguePerExtraLapSeconds: Double) -> Int {
        let solo = Runner(
            name: "Solo",
            baseLapSeconds: baseLapSeconds,
            fatiguePerExtraLapSeconds: fatiguePerExtraLapSeconds
        )
        // A stand-in partner who never runs: every block goes to the solo runner.
        let unused = Runner(name: "Unused", baseLapSeconds: 600, fatiguePerExtraLapSeconds: 0)

        let sequence = StrategyBuilder.buildLapSequence(
            runnerA: solo,
            runnerB: unused,
            startingRunnerID: solo.id,
            exchangePenaltySeconds: 0,
            strategy: .fixedBlocks,
            blockSizeA: RaceRules.maxPlannedLaps,
            blockSizeB: 1
        )
        return RaceSimulator.simulate(
            runnerA: solo,
            runnerB: unused,
            startingRunnerID: solo.id,
            exchangePenaltySeconds: 0,
            lapRunnerIDs: sequence
        ).totalLaps
    }

    /// The headline check, using the documented pacing: 2:26 opening lap fading
    /// to 2:42 by lap 63.
    func testDocumentedFadeReproducesTheRealResult() {
        let opening = 146.0                       // 2:26
        let closing = 162.0                       // 2:42
        let fade = (closing - opening) / Double(SoloBaseline.laps - 1)

        let laps = soloLaps(baseLapSeconds: opening, fatiguePerExtraLapSeconds: fade)

        XCTAssertEqual(
            laps, SoloBaseline.laps, accuracy: 2,
            "documented pacing gave \(laps) laps against a real result of \(SoloBaseline.laps)"
        )
    }

    /// Slightly steeper fades land exactly on 63, which is the point: the real
    /// result sits comfortably inside the model's plausible range rather than
    /// needing a contrived set of inputs.
    func testNearbyFadeAssumptionsBracketTheRealResult() {
        XCTAssertEqual(soloLaps(baseLapSeconds: 146, fatiguePerExtraLapSeconds: 0.35), 63)
        XCTAssertEqual(soloLaps(baseLapSeconds: 148, fatiguePerExtraLapSeconds: 0.30), 63)
    }

    /// Even pacing at the average is a sanity floor — no fade means slightly
    /// fewer laps than the real negative-split-free run, not wildly more.
    func testEvenPacingAtTheAverageIsCloseToo() {
        let laps = soloLaps(baseLapSeconds: 159, fatiguePerExtraLapSeconds: 0)  // 2:39
        XCTAssertEqual(laps, 62)
    }

    /// The relay is supposed to beat going alone; if it didn't, the whole app
    /// premise would be wrong.
    func testRealisticRelayBeatsTheSoloBaseline() {
        let you = Runner(name: "You", baseLapSeconds: 130, fatiguePerExtraLapSeconds: 1.5)
        let wife = Runner(name: "Wife", baseLapSeconds: 259, fatiguePerExtraLapSeconds: 1)

        let optimized = StrategyBuilder.optimize(
            runnerA: you,
            runnerB: wife,
            startingRunnerID: you.id,
            exchangePenaltySeconds: 2
        )

        XCTAssertGreaterThan(optimized.result.totalLaps, SoloBaseline.laps)
        XCTAssertGreaterThan(SoloBaseline.delta(totalLaps: optimized.result.totalLaps), 0)
    }
}
