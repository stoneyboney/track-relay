import Foundation

struct Runner: Identifiable, Codable, Equatable, Hashable {
    var id: UUID
    var name: String

    /// This runner's fresh pace in **seconds per 400 m**, not seconds per
    /// counted lap.
    ///
    /// The distinction is not pedantic. A runner naturally quotes pace per
    /// 400 m ("about 2:10 a lap"), but the race counts laps, and a counted lap
    /// on an outer lane covers more than 400 m. The engine multiplies by
    /// `RaceConditions.lapDistanceFactor` at the point of use, so the number
    /// stored here always means the same thing regardless of which lane gets
    /// run. See `Physiology.defaultMetersPerCountedLap`.
    var baseLapSeconds: Double

    /// Extra seconds per lap accumulated *within a single stint*, cleared when
    /// the runner comes off the track.
    ///
    /// This used to carry the whole fatigue model at 1.5 s/lap. It no longer
    /// does — `durabilityCurve` is the dominant term now — and the default has
    /// dropped accordingly. Be clear about what this number is: **a placeholder**.
    /// There is no relay-stint data to fit it from, only a solo race with no
    /// handoffs in it. It is small because we know it should be small, not
    /// because 0.3 was measured.
    var fatiguePerExtraLapSeconds: Double

    /// Cumulative whole-race decay, or `nil` for a runner who doesn't fade.
    ///
    /// `nil` is a real modelling statement, not a missing value: it says this
    /// runner's limiter is not endurance. It is correct for the walking
    /// partner, who covers ~4 km across the whole race against a recent 5 k
    /// walk in 54:00. Applying a running-fatigue curve to her would invent a
    /// constraint she does not have.
    var durabilityCurve: DurabilityCurve?

    /// How much faster this runner goes on a short stint than a long one, or
    /// `nil` for a runner whose achievable pace doesn't depend on stint
    /// length. `nil` for the walking partner, for the same reason
    /// `durabilityCurve` is: rest frequency isn't her lever.
    var stintRecovery: StintRecoveryCurve?

    // MARK: - Optional pace prognosis
    //
    // Everything below only feeds the *suggestion* feature. `baseLapSeconds`
    // above stays the single source of truth for what the engine simulates —
    // a prognosis proposes a number to put there, it never becomes one.

    /// Which pace model applies. Decides which inputs are asked for, and makes
    /// "never apply Critical Power to a walker" structural — see
    /// `PaceSuggestion.make(for:targetRunningMeters:)`.
    var kind: RunnerKind

    /// Physiological ceilings. Meaningful only for `.runner`; a `.walker`
    /// never reaches the code that reads this.
    var profile: AthleteProfile?

    /// Demonstrated results, used to fit `durabilityExponent` and as the
    /// strongest prognosis input. For a walker, the single anchor *is* the
    /// whole model.
    var anchors: [RaceAnchor]

    /// Personal duration-fade exponent. `nil` means "fit it from `anchors`",
    /// which is the normal case; setting it explicitly is the manual override.
    var durabilityExponent: DurabilityExponent?

    init(
        id: UUID = UUID(),
        name: String,
        baseLapSeconds: Double,
        fatiguePerExtraLapSeconds: Double = 0,
        durabilityCurve: DurabilityCurve? = nil,
        stintRecovery: StintRecoveryCurve? = nil,
        kind: RunnerKind = .runner,
        profile: AthleteProfile? = nil,
        anchors: [RaceAnchor] = [],
        durabilityExponent: DurabilityExponent? = nil
    ) {
        self.id = id
        self.name = name
        self.baseLapSeconds = baseLapSeconds
        self.fatiguePerExtraLapSeconds = fatiguePerExtraLapSeconds
        self.durabilityCurve = durabilityCurve
        self.stintRecovery = stintRecovery
        self.kind = kind
        self.profile = profile
        self.anchors = anchors
        self.durabilityExponent = durabilityExponent
    }

    /// The exponent actually used, fitted from this runner's own results when
    /// it hasn't been set by hand. Uncalibrated (textbook) when there aren't
    /// two results to fit from — and `DurabilityExponent.isCalibrated` is what
    /// the UI must surface in that case.
    var effectiveDurabilityExponent: DurabilityExponent {
        durabilityExponent ?? DurabilityExponent.fitted(from: anchors) ?? .standard
    }

    /// Pace actually used by the engine, with out-of-range inputs pulled back
    /// into a workable range. A non-positive lap time would let the simulator
    /// fit unbounded laps into the race; a negative fatigue value would make a
    /// runner speed up forever.
    var effectiveBaseLapSeconds: Double {
        min(max(baseLapSeconds, RaceRules.minimumLapSeconds), RaceRules.maximumLapSeconds)
    }

    var effectiveFatiguePerExtraLapSeconds: Double {
        max(0, fatiguePerExtraLapSeconds)
    }

    /// Base pace for a stint of `stintLaps` planned laps, before durability
    /// decay or within-stint fatigue are added.
    ///
    /// At `stintLaps` large enough that `stintRecovery`'s credit has decayed
    /// to nothing, this equals `effectiveBaseLapSeconds` exactly — a runner
    /// planning one enormous stint is priced identically to today's model.
    /// Floored at `minimumLapSeconds` for the same reason
    /// `effectiveBaseLapSeconds` is: a credit larger than the base would let a
    /// short stint fit unbounded laps into the race.
    func stintPaceSeconds(stintLaps: Int) -> Double {
        let credit = stintRecovery?.credit(stintLaps: stintLaps) ?? 0
        return max(RaceRules.minimumLapSeconds, effectiveBaseLapSeconds - credit)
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

    /// Time for one **counted lap**.
    ///
    /// The base is `stintPaceSeconds(stintLaps:)`, not a flat
    /// `effectiveBaseLapSeconds` — achievable pace depends on how long a
    /// stint this lap belongs to. Two additive fatigue terms on top of that,
    /// then a single conversion from pace to counted-lap distance:
    ///
    /// - `durabilityCurve` — cumulative over this runner's own running time
    ///   across the whole race. Does not reset at a handoff, and does not
    ///   care about stint length — a different axis from `stintRecovery`.
    /// - `fatiguePerExtraLapSeconds` — accumulation inside the current stint,
    ///   cleared at a handoff. Small.
    ///
    /// - Parameters:
    ///   - consecutiveLap: 1-based position within the current stint.
    ///   - plannedStintLaps: the total length of the stint this lap belongs
    ///     to. **Required, no default** — a default of 1 would silently price
    ///     every forgotten call site at maximum short-stint credit, the wrong
    ///     direction to be wrong in. Callers that only know a lower bound
    ///     (see `StrategyBuilder.greedySequence`) must say so at the call site
    ///     rather than have it hidden here.
    ///   - accumulatedRunningSeconds: this runner's own running time so far
    ///     this race, excluding time spent standing at the exchange.
    func lapTime(
        consecutiveLap: Int,
        plannedStintLaps: Int,
        accumulatedRunningSeconds: Double,
        conditions: RaceConditions
    ) -> Double {
        let extraLaps = Double(max(0, consecutiveLap - 1))
        let withinStint = extraLaps * effectiveFatiguePerExtraLapSeconds
        let cumulative = durabilityCurve?
            .extraSeconds(accumulatedRunningSeconds: accumulatedRunningSeconds) ?? 0

        let paceSeconds = stintPaceSeconds(stintLaps: plannedStintLaps) + cumulative + withinStint
        return paceSeconds * conditions.lapDistanceFactor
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
