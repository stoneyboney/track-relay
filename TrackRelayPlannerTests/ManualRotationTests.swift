import XCTest
@testable import TrackRelayPlanner

/// `StrategyKind.manual` and `manualLapRunnerIDs` have existed in the engine
/// since before any UI (Mac-only, via `ManualRotationEditorView`) called
/// them. These pin the contract that UI depends on.
final class ManualRotationTests: XCTestCase {
    private let you = Runner(name: "You", baseLapSeconds: 130, fatiguePerExtraLapSeconds: 0)
    private let wife = Runner(name: "Wife", baseLapSeconds: 260, fatiguePerExtraLapSeconds: 0)

    func testManualSequenceIsUsedVerbatim() {
        let sequence = [you.id, you.id, wife.id, you.id]
        let plan = StrategyBuilder.makePlan(
            runnerA: you, runnerB: wife, startingRunnerID: you.id,
            conditions: .test(penalty: 0), strategy: .manual,
            blockSizeA: 1, blockSizeB: 1, manualLapRunnerIDs: sequence
        )

        XCTAssertEqual(plan.legs.map(\.runnerID), sequence)
    }

    /// A real state — Manual picked, nothing added yet — must produce zero
    /// laps, not crash.
    func testEmptyManualSequenceProducesZeroLaps() {
        let plan = StrategyBuilder.makePlan(
            runnerA: you, runnerB: wife, startingRunnerID: you.id,
            conditions: .test(penalty: 0), strategy: .manual,
            blockSizeA: 1, blockSizeB: 1, manualLapRunnerIDs: []
        )

        XCTAssertEqual(plan.legs.count, 0)
    }

    /// `buildLapSequence` returns a manual sequence verbatim with no clock
    /// awareness — `RaceSimulator.simulate` (via `makePlan`) is what has to
    /// truncate it, same as any other strategy's generated sequence.
    func testManualSequenceLongerThanTheClockIsTruncated() {
        let sequence = Array(repeating: you.id, count: 200)
        let plan = StrategyBuilder.makePlan(
            runnerA: you, runnerB: wife, startingRunnerID: you.id,
            conditions: .test(penalty: 0), strategy: .manual,
            blockSizeA: 1, blockSizeB: 1, manualLapRunnerIDs: sequence
        )

        XCTAssertLessThan(plan.legs.count, 200)
        XCTAssertGreaterThan(plan.legs.count, 0)
    }
}
