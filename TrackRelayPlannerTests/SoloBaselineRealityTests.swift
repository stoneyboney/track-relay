import XCTest
@testable import TrackRelayPlanner

/// Is teaming up actually better than going alone?
///
/// The fade calibration that used to live here has moved to
/// `DurabilityCalibrationTests`, which fits the curve to the real distance
/// stream rather than to three quoted split paces. What remains is the question
/// the app exists to answer.
final class SoloBaselineRealityTests: XCTestCase {

    /// The shipped defaults, as `AppStore` configures them.
    private var you: Runner {
        Runner(name: "You", baseLapSeconds: 130, fatiguePerExtraLapSeconds: 0.3, durabilityCurve: .linearFit2025)
    }

    private var wife: Runner {
        Runner(name: "Wife", baseLapSeconds: 259, fatiguePerExtraLapSeconds: 0)
    }

    private func bestRelay(metersPerCountedLap: Double) -> StrategyBuilder.OptimizationResult {
        StrategyBuilder.optimize(
            runnerA: you,
            runnerB: wife,
            startingRunnerID: you.id,
            conditions: RaceConditions(
                exchange: ExchangeCost(handoffSeconds: 2),
                metersPerCountedLap: metersPerCountedLap
            )
        )
    }

    /// **This used to assert that the relay beats going solo. It no longer can,
    /// and that is the finding, not a regression.**
    ///
    /// Under honest parameters the two-person relay is roughly break-even with
    /// the 63-lap solo result. The arithmetic is not subtle: her counted lap
    /// costs ~277 s against his ~145, so every lap she takes buys back less
    /// recovery than it spends in clock. The old test passed only because the
    /// model reset his fatigue at every handoff and priced laps as if they were
    /// 400 m.
    ///
    /// Deliberately asserted as a band rather than a direction. If a future
    /// change swings this hard either way, that is worth a human look.
    func testRelayIsRoughlyBreakEvenWithGoingSolo() {
        let laps = bestRelay(metersPerCountedLap: Physiology.defaultMetersPerCountedLap).result.totalLaps

        XCTAssertEqual(
            laps, SoloBaseline.laps, accuracy: 4,
            "relay projected \(laps) laps against a solo baseline of \(SoloBaseline.laps)"
        )
    }

    /// Lane choice is worth more than any rotation decision in this app. Running
    /// the inside lane means a counted lap is 400 m rather than 428 m, and the
    /// same pair, same rotation, same fitness gains several laps for free.
    func testRunningTheInsideLaneIsWorthMoreThanTheRotation() {
        let outer = bestRelay(metersPerCountedLap: Physiology.defaultMetersPerCountedLap).result.totalLaps
        let inside = bestRelay(metersPerCountedLap: Physiology.nominalLapMeters).result.totalLaps

        XCTAssertGreaterThan(inside, outer + 2)
    }

    /// The optimizer should still prefer *some* rotation over one runner doing
    /// everything — otherwise the app has no advice to give.
    func testOptimizerUsesBothRunners() {
        let best = bestRelay(metersPerCountedLap: Physiology.defaultMetersPerCountedLap)
        let runnerIDs = Set(best.result.legs.map(\.runnerID))
        XCTAssertEqual(runnerIDs.count, 2, "optimizer degenerated into a solo run")
    }
}
