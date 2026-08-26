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

    /// Lap time actually used by the engine, with out-of-range inputs pulled
    /// back into a workable range. A non-positive lap time would let the
    /// simulator fit unbounded laps into the race; a negative fatigue value
    /// would make a runner speed up forever.
    var effectiveBaseLapSeconds: Double {
        min(max(baseLapSeconds, RaceRules.minimumLapSeconds), RaceRules.maximumLapSeconds)
    }

    var effectiveFatiguePerExtraLapSeconds: Double {
        max(0, fatiguePerExtraLapSeconds)
    }

    /// What was adjusted, if anything, so the UI can say so instead of
    /// silently substituting numbers. Empty means the inputs were usable.
    var validationIssues: [ValidationIssue] {
        var issues: [ValidationIssue] = []
        if baseLapSeconds != effectiveBaseLapSeconds {
            issues.append(.lapTimeClamped(entered: baseLapSeconds, used: effectiveBaseLapSeconds))
        }
        if fatiguePerExtraLapSeconds != effectiveFatiguePerExtraLapSeconds {
            issues.append(.fatigueClamped(entered: fatiguePerExtraLapSeconds, used: effectiveFatiguePerExtraLapSeconds))
        }
        return issues
    }

    func lapTime(consecutiveLap: Int) -> Double {
        let extra = max(0, consecutiveLap - 1)
        return effectiveBaseLapSeconds + Double(extra) * effectiveFatiguePerExtraLapSeconds
    }
}

/// A value the engine had to pull into range. Carries both numbers so the UI
/// can report what was entered and what is actually being used.
enum ValidationIssue: Equatable {
    case lapTimeClamped(entered: Double, used: Double)
    case fatigueClamped(entered: Double, used: Double)
    case exchangePenaltyClamped(entered: Double, used: Double)

    var message: String {
        switch self {
        case let .lapTimeClamped(entered, used):
            "Lap time \(TimeFormatting.lapSplit(entered)) is outside the workable range — using \(TimeFormatting.lapSplit(used))."
        case let .fatigueClamped(entered, used):
            "Fatigue can't be negative — using \(TimeFormatting.lapSplit(used)) instead of \(TimeFormatting.lapSplit(entered))."
        case let .exchangePenaltyClamped(entered, used):
            "Exchange penalty can't be negative — using \(TimeFormatting.lapSplit(used)) instead of \(TimeFormatting.lapSplit(entered))."
        }
    }
}

extension RaceRules {
    /// Exchange penalty the engine will actually apply. A negative penalty
    /// would hand back time on every handoff.
    static func effectiveExchangePenalty(_ seconds: Double) -> Double {
        max(0, seconds)
    }

    static func exchangePenaltyIssue(_ seconds: Double) -> ValidationIssue? {
        let used = effectiveExchangePenalty(seconds)
        guard seconds != used else { return nil }
        return .exchangePenaltyClamped(entered: seconds, used: used)
    }
}
