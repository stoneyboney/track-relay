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
}
