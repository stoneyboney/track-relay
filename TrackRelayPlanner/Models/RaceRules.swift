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

    // MARK: - Lap distance
    //
    // The distance a *counted* lap actually covers. Nominal 400 m is lane 1;
    // anything further out covers more ground for the same credited lap.
    // Standard lane lengths, measured 30 cm from the inside line in lane 1 and
    // 20 cm in the others.

    static let laneDistances: [(lane: Int, meters: Double)] = [
        (1, 400.0), (2, 407.7), (3, 415.3), (4, 423.0),
        (5, 430.7), (6, 438.4), (7, 446.1), (8, 453.7),
    ]

    static let metersPerCountedLapRange: ClosedRange<Double> = 400...460

    /// Options offered in Team setup: the eight lanes, plus whatever value is
    /// currently set if it isn't one of them.
    ///
    /// The shipped default (428 m, inferred from the 2025 race) is deliberately
    /// *not* labelled as a lane. That race can't distinguish outer-lane running
    /// from a GPS overmeasure on the curves — see
    /// `Physiology.defaultMetersPerCountedLap` — so calling it "lane 5" would
    /// assert an interpretation the data doesn't support.
    static func lapDistanceOptions(including current: Double) -> [Double] {
        var values = laneDistances.map(\.meters)
        if !values.contains(where: { abs($0 - current) < 0.05 }) {
            values.append(current)
            values.sort()
        }
        return values
    }

    static func laneLabel(forMeters meters: Double) -> String {
        if let match = laneDistances.first(where: { abs($0.meters - meters) < 0.05 }) {
            return "Lane \(match.lane)"
        }
        if abs(meters - Physiology.defaultMetersPerCountedLap) < 0.05 {
            return "2025 measured"
        }
        return "Custom"
    }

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
    static let feedEveryNHandoffsRange: ClosedRange<Int> = 1...3

    // MARK: - Consecutive-lap cap
    //
    // A guardrail for constraints no physiological curve captures: fuelling
    // logistics, mental tolerance for laps of a 400 m oval, needing a
    // bathroom, and the fact that a teammate is a participant, not a
    // rounding error the optimizer is free to minimise toward zero laps.
    // `StintRecoveryCurve` makes long stints cost a little more; it was never
    // going to make them unattractive on its own, and this is the mechanism
    // that actually keeps a recommended rotation runnable.

    static let maxConsecutiveLapsRange: ClosedRange<Int> = 1...40
    static let defaultMaxConsecutiveLaps = 10

    // MARK: - Pace prognosis inputs
    //
    // Ranges for the optional physiological inputs. Wide enough to cover any
    // plausible athlete rather than tuned to one — these gate a suggestion,
    // not the engine, so a generous range costs nothing and a narrow one
    // would silently exclude someone (the bug `SetupRangeTests` exists for).

    static let criticalPowerRange: ClosedRange<Double> = 100...600
    static let criticalPowerStep: Double = 1

    static let bodyMassRange: ClosedRange<Double> = 35...150
    static let bodyMassStep: Double = 0.1

    /// Lactate-threshold pace in seconds per km: 3:00/km to 15:00/km.
    static let lactateThresholdPaceRange: ClosedRange<Double> = 180...900
    static let lactateThresholdPaceStep: Double = 1

    static let lactateThresholdHRRange: ClosedRange<Int> = 100...220

    static let vo2maxRange: ClosedRange<Double> = 20...90
    static let vo2maxStep: Double = 0.5

    /// Personal duration-fade exponent. 1.0 is the floor — a power law with no
    /// fade at all — and the textbook value is 1.06. Values well above that
    /// are normal for an athlete whose limiter is holding pace rather than
    /// producing it; see `DurabilityExponent`.
    static let durabilityExponentRange: ClosedRange<Double> = 1.0...1.6
    static let durabilityExponentStep: Double = 0.005
}
