import Foundation

struct Runner: Identifiable, Codable, Equatable, Hashable {
    var id: UUID
    var name: String
    var baseLapSeconds: Double
    var fatiguePerExtraLapSeconds: Double

    init(
        id: UUID = UUID(),
        name: String,
        baseLapSeconds: Double,
        fatiguePerExtraLapSeconds: Double = 0
    ) {
        self.id = id
        self.name = name
        self.baseLapSeconds = baseLapSeconds
        self.fatiguePerExtraLapSeconds = fatiguePerExtraLapSeconds
    }

    func lapTime(consecutiveLap: Int) -> Double {
        let extra = max(0, consecutiveLap - 1)
        return baseLapSeconds + Double(extra) * fatiguePerExtraLapSeconds
    }
}
