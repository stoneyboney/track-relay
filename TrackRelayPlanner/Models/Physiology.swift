import Foundation

/// Every physiological and course parameter the model uses, in one place, each
/// with the evidence it came from.
///
/// **Athlete these defaults describe:** 46 y/o male, ~80 kg, experienced
/// marathon runner. Critical Power 304 W, LTHR 172 bpm, max HR 192, LT pace
/// 4:55/km.
///
/// **The only race these are fitted from:** 2025-08-30, this same event, run
/// solo. 63 officially counted laps in 10,000 s, avg HR 156, max 172.
/// Source: Runalyze activity 146098674 / Strava activity 15640466803.
///
/// Everything here is expected to be refitted after each running of the event.
/// Nothing in this file is settled, and several values are honest guesses that
/// say so in their own comment.
enum Physiology {

    // MARK: - Course geometry

    /// Metres actually covered per *counted* lap.
    ///
    /// The 2025 file records 26,964.6 m over 63 counted laps — 428.0 m per lap
    /// against a nominal 400 m, a 7% excess. Attributed to running an outer
    /// lane (lane 4 measures ~423 m, lane 5 ~431 m).
    ///
    /// This matters more than it looks. Every pace figure a runner quotes is
    /// naturally *per 400 m*, but the race counts *laps*, so the engine needs
    /// time per counted lap — 7% longer here. Conflating the two was the single
    /// largest error in the previous model, and it inflated projections.
    ///
    /// Honest caveat: a GPS overmeasure on the curves produces exactly the same
    /// number, and this race cannot separate the two causes. Set to 400 when
    /// running lane 1. That ambiguity is why this is an editable parameter and
    /// not a constant baked into the engine.
    static let defaultMetersPerCountedLap: Double = 428.0

    static let nominalLapMeters: Double = 400.0

    // MARK: - 2025 reference race

    /// Time not spent running, measured from the distance stream: five segments
    /// where the elapsed time was far out of line with the distance covered,
    /// totalling ~329 s. Strava's own moving-time figure (9,782 s against
    /// 10,007 s elapsed) agrees to within a few seconds.
    ///
    /// Kept as its own number rather than absorbed into the fade curve. It cost
    /// roughly two laps — more than the physiological fade itself did — and a
    /// quantity worth attacking should stay visible instead of being laundered
    /// into a slope.
    static let referenceStoppageSeconds: Double = 329

    /// Pace the fitted curves start from, in seconds per 400 m of running (not
    /// per counted lap). Each durability curve below carries the base it was
    /// fitted alongside, because base and slope trade off against each other.
    static let referenceSoloBaseLinear: Double = 132.314
    static let referenceSoloBaseKnee: Double = 138.304
}

/// Extra seconds added to a lap as a function of that runner's own accumulated
/// **running** time across the whole race.
///
/// Three things about the argument, all deliberate:
///
/// - It is *cumulative across the race*, not laps within the current stint. The
///   2025 reference race had no handoffs at all and still faded, so the
///   dominant process cannot be one that a handoff resets.
/// - It is that runner's **own running seconds**, not the race clock. Standing
///   at the exchange does not deplete you, so a relay runner arrives at any
///   given point on this curve later in race time than a solo runner does.
///   This is the mechanism that should make a relay worth running at all.
/// - It is expressed per 400 m of pace, so the lane conversion can be applied
///   once, at the end, to the whole lap.
///
/// The shape is `flat-ish to a knee, then steeper`. **The knee is not
/// identifiable from the 2025 race** — see `linearFit2025` — so the shipped
/// default deliberately sets both slopes equal, which makes the knee inert.
/// The parameterisation exists so a knee can be fitted the moment there is data
/// that actually shows one.
struct DurabilityCurve: Codable, Equatable, Hashable {
    var kneeSeconds: Double
    var preKneeSlope: Double
    var postKneeSlope: Double

    /// Seconds to add to a 400 m lap, given how long this runner has been
    /// running so far this race.
    func extraSeconds(accumulatedRunningSeconds seconds: Double) -> Double {
        let t = max(0, seconds)
        return preKneeSlope * min(t, kneeSeconds)
            + postKneeSlope * max(0, t - kneeSeconds)
    }
}

extension DurabilityCurve {
    /// **The shipped default.** A straight line, fitted to 94 clean segments of
    /// the 2025 distance stream (the five stoppage segments excluded), then
    /// constrained to reproduce the real 63-lap result.
    ///
    /// Why linear, when the felt experience is a cliff at two hours: fitting
    /// both shapes to the same data, a straight line scored SSE 10107 against
    /// the knee model's 10603. The straight line fits *better*. Per-segment
    /// residual SD is 11 s/lap against a total fade of 21 s/lap, and binned
    /// pace is not even monotone — the 6000–8000 s window was faster than
    /// 4000–6000 s. One race at this distance cannot locate a knee.
    ///
    /// `kneeSeconds` is set to a plausible two-hour value but has no effect
    /// while the two slopes are equal.
    static let linearFit2025 = DurabilityCurve(
        kneeSeconds: 7400,
        preKneeSlope: 0.001914,
        postKneeSlope: 0.001914
    )

    /// The flat-then-cliff alternative, fitted under the same 63-lap
    /// constraint. Kept as a named, tested parameter set so the knee shape can
    /// be adopted without rediscovering the fit.
    ///
    /// Note what the constrained fit actually chose: a knee at 4000 s, not the
    /// ~7200 s the felt experience suggests, and a worse SSE (11569) than the
    /// straight line. Both parameter sets reproduce 63 laps, which is the point
    /// — total laps is an integral over the curve and is very nearly
    /// shape-independent. Reproducing the total is therefore *not* evidence
    /// that the shape is right, and this constant exists partly to stop anyone
    /// later concluding that it is.
    static let kneeFit2025 = DurabilityCurve(
        kneeSeconds: 4000,
        preKneeSlope: 0,
        postKneeSlope: 0.001855
    )

    /// No decay at all. Correct for a runner whose limiter is not endurance.
    static let none = DurabilityCurve(kneeSeconds: 0, preKneeSlope: 0, postKneeSlope: 0)
}
