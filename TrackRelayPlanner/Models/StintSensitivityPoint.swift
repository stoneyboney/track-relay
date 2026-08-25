import Foundation

/// One point in the "how do total laps change as my stint length varies" sweep.
struct StintSensitivityPoint: Identifiable, Equatable {
    var stint: Int
    var totalLaps: Int

    var id: Int { stint }
}
