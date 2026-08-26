import Foundation

enum StrategyKind: String, Codable, CaseIterable, Identifiable {
    case alternateEveryLap
    case fixedBlocks
    case optimized
    case manual

    var id: String { rawValue }

    var label: String {
        switch self {
        case .alternateEveryLap: "Alternate every lap"
        case .fixedBlocks: "Fixed blocks"
        case .optimized: "Fastest overall (greedy)"
        case .manual: "Manual"
        }
    }
}

struct LapLeg: Identifiable, Codable, Equatable {
    var id: UUID
    var lapNumber: Int
    var runnerID: UUID
    var splitSeconds: Double
    var cumulativeSeconds: Double

    init(
        id: UUID = UUID(),
        lapNumber: Int,
        runnerID: UUID,
        splitSeconds: Double,
        cumulativeSeconds: Double
    ) {
        self.id = id
        self.lapNumber = lapNumber
        self.runnerID = runnerID
        self.splitSeconds = splitSeconds
        self.cumulativeSeconds = cumulativeSeconds
    }
}

struct RelayPlan: Identifiable, Codable, Equatable {
    var id: UUID
    var createdAt: Date
    var runnerA: Runner
    var runnerB: Runner
    var startingRunnerID: UUID
    /// Race-level parameters this plan was built under. Stored in full so a
    /// race resumed days later is re-simulated against the same lane and
    /// exchange costs it was planned with.
    var conditions: RaceConditions
    var strategyKind: StrategyKind
    var blockSizeA: Int
    var blockSizeB: Int
    var legs: [LapLeg]
    /// Settings this plan's fuel schedule was generated from.
    var fuelPlan: FuelPlan
    /// Generated once alongside `legs` — see `FuelScheduling`.
    var fuelPoints: [FuelPoint]

    var runners: [Runner] { [runnerA, runnerB] }

    func runner(for id: UUID) -> Runner? {
        runners.first { $0.id == id }
    }

    func otherRunner(than id: UUID) -> Runner? {
        runners.first { $0.id != id }
    }
}

struct RaceSimulationResult: Equatable {
    var legs: [LapLeg]
    var totalLaps: Int
    var totalMeters: Int
    var elapsedSeconds: Double
    var secondsRemaining: Double
    var nextLapTime: Double?
    var nextRunnerID: UUID?
    var canStartAnotherLap: Bool

    var totalKilometers: Double {
        Double(totalMeters) / 1000.0
    }
}
