import Foundation

enum RaceRules {
    static let durationSeconds: Double = 10_000
    static let lapMeters: Int = 400
    static let teamSize: Int = 2

    /// Partial laps do not count toward distance or lap total.
    static let partialLapCounts = false

    /// Handoffs occur only on the back straight after a full lap.
    static let exchangeAtBackStraightOnly = true
}
