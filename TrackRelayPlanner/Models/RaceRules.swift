import Foundation

enum RaceRules {
    static let durationSeconds: Double = 10_000
    static let lapMeters: Int = 400
    static let teamSize: Int = 2

    /// Partial laps do not count toward distance or lap total.
    static let partialLapCounts = false

    /// Handoffs occur only on the back straight after a full lap.
    static let exchangeAtBackStraightOnly = true

    /// Slowest and fastest lap times we'll model. The floor exists so the
    /// engine can never divide by zero or generate an unbounded lap sequence
    /// from a nonsensical pace; the ceiling keeps a mistyped value from
    /// producing a plan with no laps in it at all.
    static let minimumLapSeconds: Double = 20
    static let maximumLapSeconds: Double = 900

    /// How many laps a generated sequence may contain before the builders
    /// stop. At the `minimumLapSeconds` floor, 10,000 s admits 500 laps, so
    /// this is the true upper bound rather than a guess — and it guarantees
    /// the sequence builders terminate even for degenerate inputs.
    static let maxPlannedLaps = Int(durationSeconds / minimumLapSeconds)

    // MARK: - Editable ranges
    //
    // The controls that edit these values read their bounds from here rather
    // than carrying their own literals. A stepper limited to 45...180 s once
    // shipped alongside a 259 s default, which made that runner's lap time
    // impossible to change; deriving the range from the same constants the
    // model clamps to means the UI can always reach any value the engine
    // accepts.

    /// Lap times selectable in the UI — deliberately identical to the range
    /// the model clamps to.
    static var lapSecondsRange: ClosedRange<Double> { minimumLapSeconds...maximumLapSeconds }

    /// Whole seconds: the range spans nearly 15 minutes, so a finer step would
    /// take an impractical number of taps to cross.
    static let lapSecondsStep: Double = 1

    /// Fatigue and exchange penalty are per-lap increments rather than lap
    /// durations, so they keep their own tighter ranges — but they live here
    /// too, so every editable bound is in one place and testable against the
    /// values the app actually ships with.
    static let fatigueSecondsRange: ClosedRange<Double> = 0...15
    static let fatigueSecondsStep: Double = 0.5

    static let exchangePenaltyRange: ClosedRange<Double> = 0...5
    static let exchangePenaltyStep: Double = 0.5

    // MARK: - Fuelling
    //
    // 60-90 g carbohydrate/hour is the standard endurance-nutrition range;
    // fluid has no equivalent citation and is a reasonable warm-weather
    // default rather than a fitted number — see `FuelPlan`'s doc comment.

    static let carbsPerHourGramsRange: ClosedRange<Double> = 60...90
    static let carbsPerHourGramsStep: Double = 5

    static let fluidMlPerHourRange: ClosedRange<Double> = 300...800
    static let fluidMlPerHourStep: Double = 50

    /// "Every second or third handoff" — a small, fixed choice rather than a
    /// derived one, so the spacing stays predictable race to race.
    static let feedEveryNHandoffsRange: ClosedRange<Int> = 2...3
}
