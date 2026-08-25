import Foundation

/// Reference result from the solo 2025 attempt, used as the comparison point
/// for "is teaming up actually better than going alone?".
enum SoloBaseline {
    static let laps = 63
    static let date: Date = {
        var components = DateComponents()
        components.year = 2025
        components.month = 8
        components.day = 30
        return Calendar(identifier: .gregorian).date(from: components) ?? Date()
    }()

    static var distanceKilometers: Double {
        Double(laps * RaceRules.lapMeters) / 1000
    }

    /// Positive means the relay is projected to beat the solo result.
    static func delta(totalLaps: Int) -> Int {
        totalLaps - laps
    }
}
