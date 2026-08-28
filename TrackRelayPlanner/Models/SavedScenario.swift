import Foundation

/// Everything about a setup worth comparing: both runners, race conditions,
/// fuelling, and the chosen strategy. Deliberately its own type rather than
/// reusing `AppStoreSnapshot` directly — `AppStoreSnapshot` also carries
/// `savedScenarios`, and a scenario's own configuration must not carry a
/// copy of every other scenario.
struct ScenarioConfiguration: Codable, Equatable {
    var runnerA: Runner
    var runnerB: Runner
    var startingRunnerID: UUID?
    var exchangePenaltySeconds: Double
    var metersPerCountedLap: Double
    var fuelPlan: FuelPlan
    var maxConsecutiveLaps: Int
    var strategyKind: StrategyKind
    var blockSizeA: Int
    var blockSizeB: Int
    var manualLapRunnerIDs: [UUID]
}

/// A named, saved configuration for side-by-side comparison — a Mac desk
/// activity ("what if I ran a shorter cap, or lane 1 instead") rather than
/// something the phone's single-live-setup model needs.
struct SavedScenario: Codable, Equatable, Identifiable {
    var id: UUID
    var name: String
    var createdAt: Date
    var configuration: ScenarioConfiguration
}
