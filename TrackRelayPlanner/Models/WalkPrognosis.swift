import Foundation

/// Which pace model applies to a team member. An explicit setting rather than
/// something inferred from which fields happen to be filled in, because it
/// decides *which inputs are even asked for* — and asking a walker for her
/// Critical Power is asking for a number she doesn't have and couldn't
/// interpret.
enum RunnerKind: String, Codable, CaseIterable, Identifiable, Hashable {
    case runner
    case walker

    var id: String { rawValue }

    var label: String {
        switch self {
        case .runner: "Runner"
        case .walker: "Walker"
        }
    }

    var inputDescription: String {
        switch self {
        case .runner: "Critical Power, LT pace, VO₂max"
        case .walker: "A known walk result"
        }
    }
}

/// A walker's suggested pace, derived from one demonstrated walk and nothing
/// else.
///
/// **Why this is a separate model rather than the runner one with different
/// numbers.** Critical Power, LTHR and VO₂max are not merely unavailable for
/// the walking partner — they are the wrong *kind* of quantity. They describe
/// where a metabolic ceiling sits, and she is nowhere near hers: she covers
/// roughly 2–5 km across a 2 h 46 race against a demonstrated 5 km walk. The
/// binding constraint on her is almost certainly cooling and stiffening while
/// standing between laps, which is a different mechanism entirely and is not
/// modelled anywhere yet.
///
/// So this model deliberately does very little: it reports her demonstrated
/// pace, declines to invent a fatigue curve across a range where she has
/// already shown she is comfortable, and says plainly that it is doing so.
struct WalkPrognosis: Equatable {
    var secondsPer400m: Double
    var fastestSecondsPer400m: Double
    var slowestSecondsPer400m: Double

    var anchor: RaceAnchor
    var targetWalkingMeters: Double

    /// True when the race asks for no more walking than she has already
    /// demonstrated. In that case no duration correction is applied at all —
    /// see `explanation`.
    var isWithinDemonstratedRange: Bool

    /// Day-to-day variation around a single demonstrated result. **Not** a
    /// fatigue term: it does not grow with distance inside the demonstrated
    /// range, because one walk on one day is an imprecise measurement, not
    /// evidence of a fade.
    static let singleResultVariation: Double = 0.03

    /// Applied only *beyond* the demonstrated distance, and deliberately the
    /// textbook value rather than a personal one — there is no second walk
    /// result to fit a personal fade rate from, and inventing one would be
    /// exactly the overreach this model exists to avoid.
    static let beyondRangeExponent: Double = 1.06

    var explanation: String {
        if isWithinDemonstratedRange {
            return "She walks \(TimeFormatting.distance(kilometers: targetWalkingMeters / 1000)) here, "
                + "inside her demonstrated \(TimeFormatting.distance(kilometers: anchor.distanceMeters / 1000)). "
                + "No fade applied — there's no evidence of one in this range, so the estimate is flat."
        }
        return "She walks \(TimeFormatting.distance(kilometers: targetWalkingMeters / 1000)) here, "
            + "beyond her demonstrated \(TimeFormatting.distance(kilometers: anchor.distanceMeters / 1000)). "
            + "A standard fade is applied past that point — extrapolated, not measured."
    }

    var confidence: PacePrognosis.Confidence {
        isWithinDemonstratedRange ? .moderate : .low
    }
}

extension RaceAnchor {
    /// The walking partner's demonstrated result: 5 km in 54:00, about
    /// 10:48/km — which is 259.2 s per 400 m, the shipped `runnerB`
    /// base pace.
    static let reference5kWalk = RaceAnchor(
        label: "5 km walk",
        distanceMeters: 5_000,
        runningSeconds: 54 * 60
    )
}

enum WalkPrognosisEngine {
    /// Suggested walking pace for the distance this strategy actually asks of
    /// her.
    ///
    /// Conservative in both directions, deliberately:
    ///
    /// - **Shorter than demonstrated → no speed-up.** A 5 km walk in 54:00 is
    ///   not known to have been a maximal effort, so claiming she'd go faster
    ///   over 2 km would be reading a race result into a training walk.
    /// - **Longer than demonstrated → a textbook fade only.** Enough to stop
    ///   the estimate being obviously optimistic, not enough to pretend we
    ///   know her personal fade rate from one data point.
    static func prognosis(anchor: RaceAnchor?, targetWalkingMeters: Double) -> WalkPrognosis? {
        guard let anchor, anchor.distanceMeters > 0, anchor.runningSeconds > 0 else { return nil }
        guard targetWalkingMeters > 0 else { return nil }

        let demonstratedPace = anchor.secondsPer400m
        let withinRange = targetWalkingMeters <= anchor.distanceMeters

        let pace: Double
        if withinRange {
            pace = demonstratedPace
        } else {
            let seconds = anchor.runningSeconds
                * pow(targetWalkingMeters / anchor.distanceMeters, beyondRangeExponentValue)
            pace = seconds / (targetWalkingMeters / Physiology.nominalLapMeters)
        }

        // The band widens beyond the demonstrated range because the estimate is
        // then leaning on an assumed fade rather than on a measurement.
        let spread = withinRange
            ? WalkPrognosis.singleResultVariation
            : WalkPrognosis.singleResultVariation * 2

        return WalkPrognosis(
            secondsPer400m: pace,
            fastestSecondsPer400m: pace * (1 - spread),
            slowestSecondsPer400m: pace * (1 + spread),
            anchor: anchor,
            targetWalkingMeters: targetWalkingMeters,
            isWithinDemonstratedRange: withinRange
        )
    }

    private static var beyondRangeExponentValue: Double { WalkPrognosis.beyondRangeExponent }
}

// MARK: - One entry point, routed by kind

/// The suggestion for a team member, whichever model applies to them.
///
/// Routing on `RunnerKind` rather than on "did they fill in a CP field" is what
/// makes "never apply Critical Power to the walker" a structural guarantee
/// instead of a convention someone could quietly break later.
enum PaceSuggestion: Equatable {
    case runner(PacePrognosis)
    case walker(WalkPrognosis)

    var suggestedSecondsPer400m: Double {
        switch self {
        case .runner(let p): p.midpointSecondsPer400m
        case .walker(let p): p.secondsPer400m
        }
    }

    var fastestSecondsPer400m: Double {
        switch self {
        case .runner(let p): p.fastestSecondsPer400m
        case .walker(let p): p.fastestSecondsPer400m
        }
    }

    var slowestSecondsPer400m: Double {
        switch self {
        case .runner(let p): p.slowestSecondsPer400m
        case .walker(let p): p.slowestSecondsPer400m
        }
    }

    var confidence: PacePrognosis.Confidence {
        switch self {
        case .runner(let p): p.confidence
        case .walker(let p): p.confidence
        }
    }
}

extension PaceSuggestion {
    /// Builds whichever suggestion applies to this runner, for the amount of
    /// work the current strategy gives them.
    ///
    /// A `.walker` never reaches `PacePrognosisEngine`, so their Critical
    /// Power / LTHR / VO₂max fields — if some are somehow set — cannot
    /// influence the answer. That is asserted by test, not just intended.
    static func make(for runner: Runner, targetRunningMeters: Double) -> PaceSuggestion? {
        switch runner.kind {
        case .walker:
            return WalkPrognosisEngine.prognosis(
                anchor: runner.anchors.max(by: { $0.distanceMeters < $1.distanceMeters }),
                targetWalkingMeters: targetRunningMeters
            ).map { .walker($0) }

        case .runner:
            let exponent = runner.durabilityExponent
                ?? DurabilityExponent.fitted(from: runner.anchors)
                ?? .standard
            return PacePrognosisEngine.prognosis(
                profile: runner.profile ?? .empty,
                exponent: exponent,
                anchors: runner.anchors,
                targetRunningMeters: targetRunningMeters
            ).map { .runner($0) }
        }
    }
}
