import XCTest
@testable import TrackRelayPlanner

final class FuelSchedulingTests: XCTestCase {
    private let you = Runner(
        name: "You", baseLapSeconds: 130, fatiguePerExtraLapSeconds: 0.3, durabilityCurve: .linearFit2025
    )
    private let wife = Runner(name: "Wife", baseLapSeconds: 259)

    private func plan(blockSizeA: Int = 6, blockSizeB: Int = 1, fuelPlan: FuelPlan = .default) -> RelayPlan {
        StrategyBuilder.makePlan(
            runnerA: you, runnerB: wife, startingRunnerID: you.id,
            conditions: RaceConditions(exchange: ExchangeCost(handoffSeconds: 2), metersPerCountedLap: 400),
            strategy: .fixedBlocks, blockSizeA: blockSizeA, blockSizeB: blockSizeB,
            fuelPlan: fuelPlan
        )
    }

    /// Every candidate handoff — the fuelled runner's last lap immediately
    /// before a lap run by someone else — reconstructed independently of the
    /// scheduler, so the test doesn't just assert whatever the implementation
    /// happens to produce.
    private func referenceCandidates(_ legs: [LapLeg], fuelledID: UUID) -> [Int] {
        var out: [Int] = []
        for i in 1..<legs.count {
            if legs[i - 1].runnerID == fuelledID && legs[i].runnerID != fuelledID {
                out.append(legs[i - 1].lapNumber)
            }
        }
        return out
    }

    func testFuelPointsLandOnTheFuelledRunnersLastLapBeforeAHandoff() {
        let p = plan(fuelPlan: FuelPlan(carbsPerHourGrams: 75, fluidMlPerHour: 500, feedEveryNHandoffs: 2))
        let reference = referenceCandidates(p.legs, fuelledID: you.id)
        let expected = stride(from: 0, to: reference.count, by: 2).map { reference[$0] }

        XCTAssertEqual(p.fuelPoints.map(\.afterLapNumber), expected)
    }

    /// The shipped default: a 10-lap capped stint is already a ~23-minute gap
    /// at this pace, long enough that every exchange needs to be a fuel
    /// point, not every second one — see `FuelPlan.default`'s doc comment.
    func testDefaultSpacingPromptsAtEveryCandidateHandoff() {
        let p = plan()
        let reference = referenceCandidates(p.legs, fuelledID: you.id)

        XCTAssertEqual(FuelPlan.default.feedEveryNHandoffs, 1)
        XCTAssertEqual(p.fuelPoints.map(\.afterLapNumber), reference)
    }

    func testSpacingOfThreeSkipsMoreHandoffsThanSpacingOfTwo() {
        let two = plan(fuelPlan: FuelPlan(carbsPerHourGrams: 75, fluidMlPerHour: 500, feedEveryNHandoffs: 2))
        let three = plan(fuelPlan: FuelPlan(carbsPerHourGrams: 75, fluidMlPerHour: 500, feedEveryNHandoffs: 3))

        XCTAssertGreaterThan(two.fuelPoints.count, three.fuelPoints.count)
    }

    /// Whatever the spacing, the total dose across every scheduled point adds
    /// up to the target rate over however much of the race is raceable — the
    /// spacing changes the batching, never the total.
    func testTotalScheduledDoseMatchesTheHourlyRateRegardlessOfSpacing() {
        for spacing in RaceRules.feedEveryNHandoffsRange {
            let p = plan(fuelPlan: FuelPlan(carbsPerHourGrams: 80, fluidMlPerHour: 600, feedEveryNHandoffs: spacing))
            let hours = p.conditions.availableSeconds / 3600
            let totalCarbs = p.fuelPoints.reduce(0.0) { $0 + $1.targetCarbsGrams }
            let totalFluid = p.fuelPoints.reduce(0.0) { $0 + $1.targetFluidMl }

            XCTAssertEqual(totalCarbs, 80 * hours, accuracy: 0.01, "spacing \(spacing)")
            XCTAssertEqual(totalFluid, 600 * hours, accuracy: 0.01, "spacing \(spacing)")
        }
    }

    /// A solo runner has no handoffs to fuel around at all — the relay
    /// structure is what creates the feeding windows in the first place.
    func testNoFuelPointsWithoutAPartnerToCreateAWindow() {
        let unused = Runner(name: "Unused", baseLapSeconds: 600)
        let solo = StrategyBuilder.makePlan(
            runnerA: you, runnerB: unused, startingRunnerID: you.id,
            conditions: .test(),
            strategy: .fixedBlocks, blockSizeA: RaceRules.maxPlannedLaps, blockSizeB: 1
        )
        XCTAssertTrue(solo.fuelPoints.isEmpty)
    }

    /// Neither/both runners carrying a durability curve means there's no
    /// well-defined "whose schedule is this" — skip rather than guess.
    func testNoFuelPointsWhenBothRunnersHaveACurve() {
        let bothFade = Runner(name: "Other", baseLapSeconds: 200, durabilityCurve: .linearFit2025)
        let p = StrategyBuilder.makePlan(
            runnerA: you, runnerB: bothFade, startingRunnerID: you.id,
            conditions: .test(), strategy: .fixedBlocks, blockSizeA: 6, blockSizeB: 1
        )
        XCTAssertTrue(p.fuelPoints.isEmpty)
    }

    func testNoFuelPointsWhenNeitherRunnerHasACurve() {
        let flatA = Runner(name: "You", baseLapSeconds: 130)
        let flatB = Runner(name: "Wife", baseLapSeconds: 259)
        let p = StrategyBuilder.makePlan(
            runnerA: flatA, runnerB: flatB, startingRunnerID: flatA.id,
            conditions: .test(), strategy: .fixedBlocks, blockSizeA: 6, blockSizeB: 1
        )
        XCTAssertTrue(p.fuelPoints.isEmpty)
    }

    func testZeroTargetRatesProduceNoSchedule() {
        let p = plan(fuelPlan: FuelPlan(carbsPerHourGrams: 0, fluidMlPerHour: 0, feedEveryNHandoffs: 2))
        XCTAssertTrue(p.fuelPoints.isEmpty)
    }
}
