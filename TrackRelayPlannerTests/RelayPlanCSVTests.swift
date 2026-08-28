import XCTest
@testable import TrackRelayPlanner

/// `RelayPlan.csvExport()` backs the Mac-only "Export Race Plan as CSV…"
/// command — a spreadsheet dump for desk analysis.
final class RelayPlanCSVTests: XCTestCase {
    func testCSVHasOneRowPerLegPlusHeader() {
        let you = Runner(name: "You", baseLapSeconds: 130, fatiguePerExtraLapSeconds: 0)
        let wife = Runner(name: "Wife", baseLapSeconds: 260, fatiguePerExtraLapSeconds: 0)
        let plan = StrategyBuilder.makePlan(
            runnerA: you, runnerB: wife, startingRunnerID: you.id,
            conditions: .test(penalty: 0), strategy: .fixedBlocks,
            blockSizeA: 6, blockSizeB: 1
        )

        let lines = plan.csvExport().split(separator: "\n", omittingEmptySubsequences: true)

        XCTAssertEqual(lines.first, "lap,runner,split_seconds,cumulative_seconds,fuel_point")
        XCTAssertEqual(lines.count, plan.legs.count + 1)
    }

    /// Matches `FuelSchedulingTests`' known fuel-point-producing fixture, so
    /// this test isn't just checking the CSV against whatever the scheduler
    /// happens to currently produce.
    func testCSVFlagsTheActualFuelPoints() {
        let you = Runner(name: "You", baseLapSeconds: 130, fatiguePerExtraLapSeconds: 0.3, durabilityCurve: .linearFit2025)
        let wife = Runner(name: "Wife", baseLapSeconds: 259)
        let plan = StrategyBuilder.makePlan(
            runnerA: you, runnerB: wife, startingRunnerID: you.id,
            conditions: RaceConditions(exchange: ExchangeCost(handoffSeconds: 2), metersPerCountedLap: 400),
            strategy: .fixedBlocks, blockSizeA: 6, blockSizeB: 1, fuelPlan: .default
        )
        guard let firstFuelLap = plan.fuelPoints.first?.afterLapNumber else {
            return XCTFail("expected at least one fuel point for this configuration")
        }

        let lines = plan.csvExport().split(separator: "\n", omittingEmptySubsequences: true)
        let fuelLine = lines.first { $0.hasPrefix("\(firstFuelLap),") }

        XCTAssertNotNil(fuelLine)
        XCTAssertTrue(fuelLine?.hasSuffix(",true") ?? false)
    }

    func testCSVQuotesARunnerNameContainingAComma() {
        let you = Runner(name: "You, Junior", baseLapSeconds: 130, fatiguePerExtraLapSeconds: 0)
        let wife = Runner(name: "Wife", baseLapSeconds: 260, fatiguePerExtraLapSeconds: 0)
        let plan = StrategyBuilder.makePlan(
            runnerA: you, runnerB: wife, startingRunnerID: you.id,
            conditions: .test(penalty: 0), strategy: .fixedBlocks,
            blockSizeA: 6, blockSizeB: 1
        )

        XCTAssertTrue(plan.csvExport().contains("\"You, Junior\""))
    }
}
