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

    /// Pace to show beside a lap split.
    ///
    /// `LapLeg.splitSeconds` is the time for a **counted lap**, which covers
    /// `conditions.metersPerCountedLap` — not the nominal 400 m a pace is
    /// entered in. Dividing it by 400 m reports a pace ~7% slower than the
    /// runner actually ran, and made Team setup and Race plan disagree about
    /// the same runner at the same effort. Views call this rather than the
    /// formatter directly, so the conversion lives in one place that knows
    /// which distance a split belongs to.
    func pace(for leg: LapLeg) -> String {
        TimeFormatting.pacePerKilometre(
            lapSeconds: leg.splitSeconds,
            metersPerLap: conditions.metersPerCountedLap
        )
    }

    func paceAccessibilityLabel(for leg: LapLeg) -> String {
        TimeFormatting.pacePerKilometreAccessibilityLabel(
            lapSeconds: leg.splitSeconds,
            metersPerLap: conditions.metersPerCountedLap
        )
    }

    /// The longest either runner stands idle between their own laps — the
    /// precise version of the number the README states in prose ("~24
    /// minutes between laps"). Holds for any strategy kind, not just fixed
    /// blocks: it's derived from the actual leg timeline, not block size ×
    /// pace.
    var longestGapSeconds: Double {
        var lastEndByRunner: [UUID: Double] = [:]
        var longest: Double = 0
        for leg in legs {
            let startTime = leg.cumulativeSeconds - leg.splitSeconds
            if let lastEnd = lastEndByRunner[leg.runnerID] {
                longest = max(longest, startTime - lastEnd)
            }
            lastEndByRunner[leg.runnerID] = leg.cumulativeSeconds
        }
        return longest
    }

    /// One row per lap — number, runner, split, cumulative time, and whether
    /// it's a scheduled fuel point — for loading into a spreadsheet. A desk
    /// activity, not something the phone needs a button for.
    func csvExport() -> String {
        let fuelLapNumbers = Set(fuelPoints.map(\.afterLapNumber))
        var lines = ["lap,runner,split_seconds,cumulative_seconds,fuel_point"]
        for leg in legs {
            let name = csvField(runner(for: leg.runnerID)?.name ?? "")
            let isFuelPoint = fuelLapNumbers.contains(leg.lapNumber)
            lines.append(
                "\(leg.lapNumber),\(name),\(String(format: "%.1f", leg.splitSeconds)),\(String(format: "%.1f", leg.cumulativeSeconds)),\(isFuelPoint)"
            )
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private func csvField(_ value: String) -> String {
        guard value.contains(",") || value.contains("\"") || value.contains("\n") else { return value }
        return "\"\(value.replacingOccurrences(of: "\"", with: "\"\""))\""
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
