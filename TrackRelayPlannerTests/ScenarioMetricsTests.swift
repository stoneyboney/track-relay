import XCTest
@testable import TrackRelayPlanner

/// `StrategyBuilder.metrics(for:)` backs the Mac-only scenario comparison
/// table — computed fresh from a `ScenarioConfiguration` each time, never
/// stored, so it can't drift from what the configuration would produce.
final class ScenarioMetricsTests: XCTestCase {
    private let you = Runner(name: "You", baseLapSeconds: 130, fatiguePerExtraLapSeconds: 0)
    private let wife = Runner(name: "Wife", baseLapSeconds: 260, fatiguePerExtraLapSeconds: 0)

    func testMetricsMatchAHandCheckedConfiguration() {
        let configuration = ScenarioConfiguration(
            runnerA: you, runnerB: wife, startingRunnerID: you.id,
            exchangePenaltySeconds: 0, metersPerCountedLap: Physiology.nominalLapMeters,
            fuelPlan: .default, maxConsecutiveLaps: RaceRules.defaultMaxConsecutiveLaps,
            strategyKind: .fixedBlocks, blockSizeA: 6, blockSizeB: 1, manualLapRunnerIDs: []
        )

        let metrics = StrategyBuilder.metrics(for: configuration)

        // Matches StrategyBuilderTests' hand-checked 6:1 sanity case.
        XCTAssertEqual(metrics.totalLaps, 67)
        // The wife waits out all 6 of the other runner's laps between her
        // own turns: 6 x 130s, no exchange penalty in this configuration.
        XCTAssertEqual(metrics.longestGapSeconds, 780, accuracy: 0.5)
    }

    /// A single-runner stretch never hands off, so there's no gap to report.
    func testLongestGapIsZeroWhenOnlyOneRunnerEverRuns() {
        let configuration = ScenarioConfiguration(
            runnerA: you, runnerB: wife, startingRunnerID: you.id,
            exchangePenaltySeconds: 0, metersPerCountedLap: Physiology.nominalLapMeters,
            fuelPlan: .default, maxConsecutiveLaps: RaceRules.defaultMaxConsecutiveLaps,
            strategyKind: .manual, blockSizeA: 1, blockSizeB: 1,
            manualLapRunnerIDs: [you.id, you.id, you.id]
        )

        let metrics = StrategyBuilder.metrics(for: configuration)

        XCTAssertEqual(metrics.longestGapSeconds, 0)
        XCTAssertEqual(metrics.totalLaps, 3)
    }
}
