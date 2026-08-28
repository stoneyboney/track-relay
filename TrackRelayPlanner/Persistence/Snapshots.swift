import Foundation

/// Persistence contracts for the `@Observable` classes.
///
/// These are deliberately plain `Codable` structs rather than `Codable`
/// conformances on `RaceDaySession` / `AppStore`: the `@Observable` macro
/// rewrites stored properties into registrar-backed accessors, so synthesized
/// `Codable` doesn't work and hand-written `CodingKeys` would have to be kept
/// in lockstep with every property change. A snapshot is an explicit,
/// versionable contract, and it lets us deliberately *exclude* derived state
/// (notably `elapsedRaceSeconds`) instead of persisting it as if it were truth.

/// Bumped when a snapshot's shape changes incompatibly. Unknown versions are
/// treated as "nothing saved" so an old file can never half-restore.
enum SnapshotSchema {
    static let current = 7
}

struct RaceDaySessionSnapshot: Codable, Equatable {
    var schemaVersion: Int = SnapshotSchema.current

    /// The exact plan the race is being run against. Stored in full rather
    /// than rebuilt on restore, because `completedLegs` indexes into it —
    /// a regenerated plan could differ and desync the lap numbering.
    var plan: RelayPlan
    var completedLegs: [LapLeg]
    var fuelLog: [FuelEntry]
    var dismissedFuelPointIDs: Set<UUID>
    var isRunning: Bool
    var isFinished: Bool

    /// Wall-clock race start. This is the source of truth for elapsed time:
    /// on restore the clock is recomputed as `now - raceStartedAt`, so time
    /// that passed while the app was suspended or terminated still counts.
    var raceStartedAt: Date?

    /// Only meaningful once the race is finished, where the clock has stopped
    /// and can no longer be derived from wall-clock time.
    var finalElapsedSeconds: Double?

    var isResumable: Bool {
        isRunning && !isFinished && raceStartedAt != nil
    }
}

struct AppStoreSnapshot: Codable, Equatable {
    var schemaVersion: Int = SnapshotSchema.current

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
    var savedScenarios: [SavedScenario]
    var declinedRefitPlanIDs: Set<UUID>
}
