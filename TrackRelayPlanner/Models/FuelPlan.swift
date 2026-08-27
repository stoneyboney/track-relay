import Foundation

/// Carbohydrate and fluid targets, and how often to prompt for them.
///
/// **Provenance:** 60–90 g carbohydrate/hour is the standard endurance
/// range; at 2 h 46 min that's roughly 165–250 g for the whole race. Fluid
/// has no equivalent citation here — 500 ml/hour is a reasonable warm-weather
/// default for someone this size, not a fitted number, and is flagged as such
/// wherever it's surfaced. Grams and millilitres against a schedule; no
/// nutrition database, no branded products, no meal planning — deliberately.
struct FuelPlan: Codable, Equatable, Hashable {
    var carbsPerHourGrams: Double
    var fluidMlPerHour: Double

    /// Feed windows are the *other* runner's stints — the ~4:20 stretches
    /// this runner is stationary and not breathing hard. At a short stint,
    /// skipping N−1 of every N before prompting keeps this from being
    /// excessive, batching the dose accordingly so the total across the whole
    /// schedule still lands on the target rate regardless of the spacing
    /// chosen. Defaults to 1 (every exchange) rather than 2, because a stint
    /// at `RaceRules.defaultMaxConsecutiveLaps` is already a ~23-minute gap at
    /// this pace — long enough on its own that skipping every other one would
    /// undershoot the hourly target.
    var feedEveryNHandoffs: Int

    static let `default` = FuelPlan(carbsPerHourGrams: 75, fluidMlPerHour: 500, feedEveryNHandoffs: 1)
}

/// A scheduled prompt, generated once when the plan is built.
///
/// Attached to the lap *before* the feed window rather than to a clock time:
/// the exchange itself is the trigger ("you're about to be free for four
/// minutes"), and lap numbers survive a mid-race pace drift in a way a
/// pre-computed clock time would not.
struct FuelPoint: Identifiable, Codable, Equatable, Hashable {
    var id: UUID
    var afterLapNumber: Int
    var targetCarbsGrams: Double
    var targetFluidMl: Double
}

/// What was actually logged at a fuel point. Records the point's own target
/// as the amount taken — a one-tap confirmation of "I took what was
/// scheduled," not a quantity the user types in; see `FuelPlan`'s doc comment
/// on why there's nothing more granular than that here.
struct FuelEntry: Identifiable, Codable, Equatable, Hashable {
    var id: UUID
    var fuelPointID: UUID
    var carbsGrams: Double
    var fluidMl: Double
    var raceElapsedSeconds: Double
}
