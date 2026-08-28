import Foundation

// MARK: - Anchors

/// A result that actually happened, used either to fit the duration model or as
/// the starting point it projects from.
///
/// Distance is metres *actually covered* and seconds are *running* seconds —
/// not counted laps, and not elapsed time including standing around. The 2025
/// reference race is the cautionary example: 10,000 s over 63 counted laps
/// reads as 158.7 s/lap, but 329 s of that was spent stopped and a counted lap
/// there was 428 m, so the real running pace was 143.5 s per 400 m. Conflating
/// those two numbers overstates this athlete's durability deficit by about
/// 10 percentage points. See `Physiology.referenceStoppageSeconds`.
struct RaceAnchor: Codable, Equatable, Hashable, Identifiable {
    var id: UUID
    var label: String
    var distanceMeters: Double
    var runningSeconds: Double
    var date: Date?

    /// The race this anchor was recorded from, when it came from one. Used to
    /// avoid proposing the same refit twice — an accepted result is
    /// recognisable by the race it came from, not by its label.
    var sourceRaceID: UUID?

    init(
        id: UUID = UUID(),
        label: String,
        distanceMeters: Double,
        runningSeconds: Double,
        date: Date? = nil,
        sourceRaceID: UUID? = nil
    ) {
        self.id = id
        self.label = label
        self.distanceMeters = distanceMeters
        self.runningSeconds = runningSeconds
        self.date = date
        self.sourceRaceID = sourceRaceID
    }

    var secondsPer400m: Double {
        guard distanceMeters > 0 else { return 0 }
        return runningSeconds / (distanceMeters / Physiology.nominalLapMeters)
    }

    var metersPerSecond: Double {
        guard runningSeconds > 0 else { return 0 }
        return distanceMeters / runningSeconds
    }
}

extension RaceAnchor {
    /// The reference athlete's 10 K PB. Included as a shipped anchor because
    /// it is the *short* end of the fit — the point where his physiological
    /// prediction and his actual performance still agree, which is precisely
    /// what makes the divergence at long durations measurable rather than
    /// merely asserted.
    static let reference10K = RaceAnchor(
        label: "10 K PB",
        distanceMeters: 10_000,
        runningSeconds: 44 * 60 + 54
    )

    /// **The calibration anchor this whole feature exists to honour.**
    ///
    /// 63 counted laps of 428 m in 10,000 s elapsed on 2025-08-30, minus the
    /// 329 s of measured stoppage: 26,964 m in 9,671 s of actual running.
    /// Same event, same track, same athlete, solo.
    static let solo2025 = RaceAnchor(
        label: "2025 solo (this event)",
        distanceMeters: 63 * Physiology.defaultMetersPerCountedLap,
        runningSeconds: 10_000 - Physiology.referenceStoppageSeconds,
        date: DateComponents(calendar: .current, year: 2025, month: 8, day: 30).date
    )
}

// MARK: - The durability correction

/// A personal Riegel-style duration exponent: `t₂ = t₁ · (d₂/d₁)^k`.
///
/// **Why an exponent and not a scalar multiplier.** The obvious correction is
/// "I run x% slower than my physiology predicts", fitted from one long result.
/// That is the wrong *shape* for this athlete, and his own data says so:
///
/// | Fitted from | k |
/// |---|---|
/// | Textbook | 1.06 |
/// | His 10 K → his marathon | 1.20 |
/// | His 10 K → the 2025 relay | 1.29 |
///
/// If the deficit were a level effect, his 10 K would be off his physiological
/// prediction by the same factor as his marathon — and Riegel-from-10K would
/// then land on his actual marathon time. It over-predicts by 37 minutes
/// instead. So the 10 K is essentially *on* model and the deficit **grows with
/// duration**. A scalar cannot express that: it would return one pace for every
/// rotation, contradicting the "longer stints should read slower" requirement
/// this model is also meant to satisfy.
///
/// The exponent gets that dependence structurally, and is fitted from two
/// independent anchors rather than one.
///
/// **Read `value` as a fade rate, not a score.** 1.06 is textbook; higher means
/// this athlete loses more to duration than the textbook athlete does. It is
/// deliberately surfaced in the UI rather than buried — a 1.29 is real
/// information about how to pace, not an embarrassment to hide.
struct DurabilityExponent: Codable, Equatable, Hashable {
    var value: Double

    /// How many demonstrated results this was fitted from. Zero means nobody
    /// has calibrated it and `value` is still the textbook figure — the UI has
    /// to say so, because an uncalibrated prognosis is exactly the "paces I
    /// have never sustained" failure this feature exists to prevent.
    var fittedFromAnchorCount: Int

    var isCalibrated: Bool { fittedFromAnchorCount > 0 }

    /// Textbook Riegel. Fits middle-distance racing well and is famously
    /// optimistic past two hours, which is the entire problem.
    static let standardValue: Double = 1.06

    static let standard = DurabilityExponent(value: standardValue, fittedFromAnchorCount: 0)

    /// Projects a known result onto another distance.
    func projectedSeconds(from anchor: RaceAnchor, toDistanceMeters distance: Double) -> Double {
        guard anchor.distanceMeters > 0, distance > 0, anchor.runningSeconds > 0 else { return 0 }
        return anchor.runningSeconds * pow(distance / anchor.distanceMeters, value)
    }

    /// Solves `k` from two demonstrated results. Returns nil when the two
    /// anchors are at effectively the same distance — the exponent is the slope
    /// of a line through two points in log-log space, and two points at the same
    /// x have no slope.
    static func fit(shorter: RaceAnchor, longer: RaceAnchor) -> Double? {
        guard shorter.distanceMeters > 0, longer.distanceMeters > 0,
              shorter.runningSeconds > 0, longer.runningSeconds > 0 else { return nil }
        let distanceRatio = longer.distanceMeters / shorter.distanceMeters
        guard distanceRatio > 1.05 else { return nil }
        return log(longer.runningSeconds / shorter.runningSeconds) / log(distanceRatio)
    }

    /// Fits `k` across every available result by least squares in log-log
    /// space, where a power law is a straight line and `k` is its slope.
    ///
    /// **Not** an average of pairwise slopes, which is what this originally
    /// did and which is actively wrong once there are three or more results.
    /// Two anchors close together in distance but far apart in effort produce
    /// a wild slope — a real case here, since a race result and the previous
    /// year's race sit at similar distances — and averaging lets that one
    /// noisy pair dominate. It inverted the answer in practice: a *slower*
    /// race came out as a *flatter* fade rate. Least squares weights by
    /// leverage in log-distance instead, so widely separated anchors carry the
    /// fit, and it reduces to exactly the pairwise answer when there are only
    /// two points.
    static func fitted(from anchors: [RaceAnchor]) -> DurabilityExponent? {
        let usable = anchors.filter { $0.distanceMeters > 0 && $0.runningSeconds > 0 }
        guard usable.count >= 2 else { return nil }

        let xs = usable.map { log($0.distanceMeters) }
        let ys = usable.map { log($0.runningSeconds) }
        let meanX = xs.reduce(0, +) / Double(xs.count)
        let meanY = ys.reduce(0, +) / Double(ys.count)

        var covariance: Double = 0
        var variance: Double = 0
        for (x, y) in zip(xs, ys) {
            covariance += (x - meanX) * (y - meanY)
            variance += (x - meanX) * (x - meanX)
        }
        // All anchors at effectively one distance: no slope to fit.
        guard variance > 1e-9 else { return nil }

        return DurabilityExponent(
            value: covariance / variance,
            fittedFromAnchorCount: usable.count
        )
    }
}

// MARK: - Power ↔ pace

/// Converts running power to speed and back.
///
/// **This is a model, not a fact**, and it is the weakest link in the CP path.
/// The single coefficient is calibrated to one athlete's own Stryd figures:
/// 249 W at 78.6 kg ⇒ 5:28/km. It reproduces his 2025 race independently
/// (206 W average ⇒ 158.5 s per 400 m, against a measured 158.7 s per counted
/// lap of elapsed time), which is why it is trusted this far and no further.
///
/// A supplied `RaceAnchor` always outranks this conversion — see
/// `PacePrognosisEngine`, which prefers demonstrated results over derived ones.
enum RunningPowerModel {
    /// Watts per kg per (m/s).
    static let wattsPerKgPerMeterPerSecond: Double = 1.039

    /// Fallback mass when the profile doesn't carry one. Only used so a
    /// partially-filled profile degrades instead of failing; a real mass should
    /// always be preferred.
    static let fallbackBodyMassKg: Double = 78.6

    static func metersPerSecond(watts: Double, bodyMassKg: Double) -> Double {
        let mass = bodyMassKg > 0 ? bodyMassKg : fallbackBodyMassKg
        return watts / (mass * wattsPerKgPerMeterPerSecond)
    }

    static func watts(metersPerSecond speed: Double, bodyMassKg: Double) -> Double {
        let mass = bodyMassKg > 0 ? bodyMassKg : fallbackBodyMassKg
        return speed * mass * wattsPerKgPerMeterPerSecond
    }
}

// MARK: - Profile

/// Physiological inputs for a runner. Every one is optional and the engine
/// degrades rather than inventing a missing value.
struct AthleteProfile: Codable, Equatable, Hashable {
    /// Strongest input. Stryd-style critical power in watts.
    var criticalPowerWatts: Double?
    var bodyMassKg: Double?

    /// Lactate-threshold pace, seconds per km. Needs no conversion — it is
    /// already the same kind of quantity as the answer — so it is preferred
    /// over CP when the power model would otherwise have to be trusted.
    var lactateThresholdSecondsPerKm: Double?

    /// Lactate-threshold heart rate, the anchor for the suggested HR band.
    var lactateThresholdHR: Int?

    /// Weakest input, included for completeness. VO₂max governs performance at
    /// roughly 5–8 minutes; for a 2 h 46 event it is close to irrelevant, and
    /// consumer-device figures are themselves derived estimates. Used only as a
    /// fallback or a cross-check, never as the primary driver.
    var vo2max: Double?

    var isEmpty: Bool {
        criticalPowerWatts == nil
            && lactateThresholdSecondsPerKm == nil
            && vo2max == nil
    }

    /// The athlete these defaults describe — the same one
    /// `Physiology`'s comments do.
    static let reference = AthleteProfile(
        criticalPowerWatts: 304,
        bodyMassKg: 78.6,
        lactateThresholdSecondsPerKm: 4 * 60 + 53,
        lactateThresholdHR: 170,
        vo2max: nil
    )

    static let empty = AthleteProfile()
}

// MARK: - Output

/// Where one estimate came from, and how far it had to be extrapolated.
struct PrognosisSource: Identifiable, Equatable {
    enum Kind: String, Equatable {
        case raceResult, criticalPower, lactateThreshold, vo2max

        /// Lower sorts first. Demonstrated results outrank derived ceilings;
        /// LT outranks CP because it needs no power conversion; VO₂max last.
        var rank: Int {
            switch self {
            case .raceResult: 0
            case .lactateThreshold: 1
            case .criticalPower: 2
            case .vo2max: 3
            }
        }

        var label: String {
            switch self {
            case .raceResult: "Race result"
            case .lactateThreshold: "LT pace"
            case .criticalPower: "Critical Power"
            case .vo2max: "VO₂max"
            }
        }
    }

    var id: String { kind.rawValue }
    var kind: Kind
    /// The estimate this source alone implies, in seconds per 400 m.
    var secondsPer400m: Double
    /// How far the duration model had to stretch to get here: target running
    /// seconds ÷ this source's own reference duration. A source anchored near
    /// the target duration is trustworthy almost regardless of `k`; one
    /// anchored at six minutes is leaning on `k` entirely.
    var extrapolationFactor: Double
}

struct PacePrognosis: Equatable {
    /// Seconds per 400 m. A range, because a point estimate invites exactly the
    /// over-trust this feature is supposed to prevent.
    var fastestSecondsPer400m: Double
    var slowestSecondsPer400m: Double

    var sources: [PrognosisSource]
    var exponent: DurabilityExponent

    /// Total running distance this prognosis was computed for — it is a
    /// function of the strategy, not a standalone number.
    var targetRunningMeters: Double

    var impliedWatts: Double?
    var percentOfCriticalPower: Double?
    var heartRateBand: ClosedRange<Int>?

    /// What a naive "% of CP" calculator would say, kept as an explicit foil.
    /// For the reference athlete this is ~2:10 — a pace he has never sustained
    /// over this event — and showing it next to the corrected figure is the
    /// clearest possible statement of what the correction is for.
    var naivePercentOfCPSecondsPer400m: Double?

    var midpointSecondsPer400m: Double {
        (fastestSecondsPer400m + slowestSecondsPer400m) / 2
    }

    var isCalibrated: Bool { exponent.isCalibrated }

    enum Confidence: String, Equatable {
        case uncalibrated, low, moderate

        var label: String {
            switch self {
            case .uncalibrated: "uncalibrated"
            case .low: "low confidence"
            case .moderate: "moderate confidence"
            }
        }
    }

    /// Deliberately tops out at `.moderate`. Everything here rests on a
    /// correction fitted from a small number of races; there is no evidence
    /// that would justify calling any of it high confidence.
    var confidence: Confidence {
        guard exponent.isCalibrated else { return .uncalibrated }
        let spread = slowestSecondsPer400m - fastestSecondsPer400m
        let anchoredNearTarget = sources.contains {
            $0.kind == .raceResult && $0.extrapolationFactor < 2
        }
        if spread > 12 || !anchoredNearTarget { return .low }
        return exponent.fittedFromAnchorCount >= 2 ? .moderate : .low
    }

    /// True when the two strong inputs materially disagree. Surfaced rather
    /// than averaged away — a real conflict between CP and LT pace is
    /// diagnostic, and hiding it inside a mean throws away the signal.
    var hasMaterialSourceDisagreement: Bool {
        guard let cp = sources.first(where: { $0.kind == .criticalPower }),
              let lt = sources.first(where: { $0.kind == .lactateThreshold }) else { return false }
        return abs(cp.secondsPer400m - lt.secondsPer400m) > 8
    }
}

// MARK: - Engine

enum PacePrognosisEngine {
    /// Fraction of CP a naive calculator would assume is sustainable. Only used
    /// to produce the foil figure, never to drive the real estimate.
    static let naiveSustainableCPFraction: Double = 0.83

    /// How long each derived input is actually sustainable, used to turn a
    /// ceiling into a (distance, time) anchor the duration model can project
    /// from.
    ///
    /// The CP figure is not arbitrary for the reference athlete: 304 W converts
    /// to 3.72 m/s, and his 10 K PB was run at 3.71 m/s — his critical power
    /// corresponds almost exactly to his 45-minute race pace.
    static let criticalPowerSustainableSeconds: Double = 45 * 60
    static let lactateThresholdSustainableSeconds: Double = 60 * 60
    static let vo2maxSustainableSeconds: Double = 6 * 60

    /// HR band as a fraction of LTHR. From the reference athlete's own 2025
    /// race: average 156 bpm against an LTHR of 170 is 0.918, and the band is
    /// widened either side of that.
    static let heartRateBandOfLTHR: ClosedRange<Double> = 0.88...0.94

    /// The suggested long-stint base pace for a runner, given the physiology
    /// they've entered and how much running the current strategy asks of them.
    ///
    /// **Returns a base pace, not a stint pace.** Intermittency — the fact that
    /// 10-lap blocks with a rest between them are easier than the same distance
    /// run continuously — is already modelled by `StintRecoveryCurve`, which
    /// prices a short stint faster than the base. Adding a work:rest term here
    /// too would double-count exactly the way this codebase has been burned
    /// before (see `StintRecoveryCurve`'s calibration note, and
    /// `StintRecoveryCurveTests`). So this answers the question that curve's
    /// base is defined as: what can this runner hold over one long stint.
    ///
    /// - Parameters:
    ///   - targetRunningMeters: how far this runner covers across the whole
    ///     race under the strategy being planned. Changing stint length changes
    ///     this, which is what makes the suggestion strategy-dependent.
    static func prognosis(
        profile: AthleteProfile,
        exponent: DurabilityExponent,
        anchors: [RaceAnchor] = [],
        targetRunningMeters: Double
    ) -> PacePrognosis? {
        guard targetRunningMeters > 0 else { return nil }
        guard !profile.isEmpty || !anchors.isEmpty else { return nil }

        let mass = profile.bodyMassKg ?? RunningPowerModel.fallbackBodyMassKg
        var sources: [PrognosisSource] = []

        func addSource(_ kind: PrognosisSource.Kind, anchor: RaceAnchor) {
            let seconds = exponent.projectedSeconds(from: anchor, toDistanceMeters: targetRunningMeters)
            guard seconds > 0 else { return }
            let per400 = seconds / (targetRunningMeters / Physiology.nominalLapMeters)
            sources.append(
                PrognosisSource(
                    kind: kind,
                    secondsPer400m: per400,
                    extrapolationFactor: seconds / max(1, anchor.runningSeconds)
                )
            )
        }

        // 1. Demonstrated results — strongest, and the only inputs that need no
        //    physiological modelling at all. The longest one is the most
        //    relevant to a 2 h+ target, so it wins if several exist.
        if let best = anchors.max(by: { $0.distanceMeters < $1.distanceMeters }) {
            addSource(.raceResult, anchor: best)
        }

        // 2. LT pace — strong, and needs no power conversion.
        if let ltPacePerKm = profile.lactateThresholdSecondsPerKm, ltPacePerKm > 0 {
            let speed = 1000 / ltPacePerKm
            addSource(.lactateThreshold, anchor: RaceAnchor(
                label: "LT pace",
                distanceMeters: speed * lactateThresholdSustainableSeconds,
                runningSeconds: lactateThresholdSustainableSeconds
            ))
        }

        // 3. Critical Power — strong physiologically, but routed through the
        //    power model, so ranked below LT pace.
        if let cp = profile.criticalPowerWatts, cp > 0 {
            let speed = RunningPowerModel.metersPerSecond(watts: cp, bodyMassKg: mass)
            addSource(.criticalPower, anchor: RaceAnchor(
                label: "Critical Power",
                distanceMeters: speed * criticalPowerSustainableSeconds,
                runningSeconds: criticalPowerSustainableSeconds
            ))
        }

        // 4. VO₂max — weakest. A six-minute anchor extrapolated to two-plus
        //    hours leans on the exponent almost entirely, which the reported
        //    `extrapolationFactor` makes visible rather than hiding.
        if let vo2max = profile.vo2max, vo2max > 0 {
            // vVO₂max ≈ VO₂max / 3.5 in km/h, the standard Daniels relation.
            let speed = (vo2max / 3.5) * 1000 / 3600
            addSource(.vo2max, anchor: RaceAnchor(
                label: "VO₂max",
                distanceMeters: speed * vo2maxSustainableSeconds,
                runningSeconds: vo2maxSustainableSeconds
            ))
        }

        guard !sources.isEmpty else { return nil }
        sources.sort { $0.kind.rank < $1.kind.rank }

        let paces = sources.map(\.secondsPer400m)
        // The range is the actual spread between methods, not an invented
        // margin. When the methods agree the range is tight and says so.
        let fastest = paces.min() ?? 0
        let slowest = paces.max() ?? 0

        let midSpeed = Physiology.nominalLapMeters / ((fastest + slowest) / 2)
        let watts = RunningPowerModel.watts(metersPerSecond: midSpeed, bodyMassKg: mass)

        var percentOfCP: Double?
        var naive: Double?
        if let cp = profile.criticalPowerWatts, cp > 0 {
            percentOfCP = watts / cp * 100
            let naiveSpeed = RunningPowerModel.metersPerSecond(
                watts: cp * naiveSustainableCPFraction, bodyMassKg: mass
            )
            if naiveSpeed > 0 { naive = Physiology.nominalLapMeters / naiveSpeed }
        }

        var hrBand: ClosedRange<Int>?
        if let lthr = profile.lactateThresholdHR, lthr > 0 {
            let low = Int((Double(lthr) * heartRateBandOfLTHR.lowerBound).rounded())
            let high = Int((Double(lthr) * heartRateBandOfLTHR.upperBound).rounded())
            if low <= high { hrBand = low...high }
        }

        return PacePrognosis(
            fastestSecondsPer400m: fastest,
            slowestSecondsPer400m: slowest,
            sources: sources,
            exponent: exponent,
            targetRunningMeters: targetRunningMeters,
            impliedWatts: watts,
            percentOfCriticalPower: percentOfCP,
            heartRateBand: hrBand,
            naivePercentOfCPSecondsPer400m: naive
        )
    }
}
