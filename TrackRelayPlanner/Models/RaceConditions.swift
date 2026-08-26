import Foundation

/// What it costs to swap runners at the back straight.
///
/// Deliberately two numbers rather than one. The previous model charged a
/// single 2 s penalty that conflated two unrelated quantities:
///
/// - `handoffSeconds` — the *mechanical* exchange. Small, and a property of the
///   rule (touch on the back straight), not of the runner.
/// - `restartSeconds` — the *physiological* cost of the first lap after
///   standing still for four minutes: cooled muscle, re-acceleration from a
///   standstill, heart-rate lag. Different magnitude, different cause, and it
///   should scale with how long the runner was stopped.
///
/// `restartSeconds` defaults to 0, so today's behaviour is unchanged and only
/// the mechanical handoff is charged. Splitting them now means fitting the
/// restart cost later is a value change rather than a model change.
struct ExchangeCost: Codable, Equatable, Hashable {
    var handoffSeconds: Double
    var restartSeconds: Double

    init(handoffSeconds: Double, restartSeconds: Double = 0) {
        self.handoffSeconds = handoffSeconds
        self.restartSeconds = restartSeconds
    }

    /// Total seconds charged to the incoming lap. Negative inputs would hand
    /// time back on every exchange, so both terms are floored at zero.
    var totalSeconds: Double {
        max(0, handoffSeconds) + max(0, restartSeconds)
    }

    static let `default` = ExchangeCost(handoffSeconds: 2)
}

/// Race-level parameters that apply to both runners.
///
/// Bundled rather than threaded as loose arguments because this is where the
/// deferred work lands: a fitted restart cost, a rest-duration-dependent
/// recovery term, and a lane setting all belong here, and each would otherwise
/// widen every engine signature again.
struct RaceConditions: Codable, Equatable, Hashable {
    var exchange: ExchangeCost
    var metersPerCountedLap: Double

    /// Race-clock seconds expected to be lost to *not running* — refuelling,
    /// toilet, a shoe, standing around deciding something.
    ///
    /// Kept as its own parameter rather than folded into a pace or a fade
    /// slope. In the 2025 reference race this was ~329 s and cost roughly two
    /// laps, **more than the physiological fade did**. Burying it in the
    /// durability curve would have inflated the fade by a factor of two and
    /// hidden the single most addressable loss in the race.
    var unplannedStoppageSeconds: Double

    init(
        exchange: ExchangeCost = .default,
        metersPerCountedLap: Double = Physiology.defaultMetersPerCountedLap,
        unplannedStoppageSeconds: Double = 0
    ) {
        self.exchange = exchange
        self.metersPerCountedLap = metersPerCountedLap
        self.unplannedStoppageSeconds = unplannedStoppageSeconds
    }

    /// Clock actually available for counted laps.
    var availableSeconds: Double {
        max(0, RaceRules.durationSeconds - max(0, unplannedStoppageSeconds))
    }

    /// Multiplier turning a per-400 m pace into a per-counted-lap time.
    var lapDistanceFactor: Double {
        max(0, metersPerCountedLap) / Physiology.nominalLapMeters
    }

    /// How much of a runner's within-stint fatigue is cleared by standing off
    /// the track for `restSeconds`.
    ///
    /// **Currently a binary reset: always 1.0, fully recovered.** That is very
    /// likely wrong — recovery is asymptotic, and one walked lap (~4 min) is
    /// not the same as two (~8.7 min), which is exactly the decision this app
    /// exists to inform. Kept as a function of rest duration, rather than an
    /// implicit `= 0` at every handoff, so fitting a real curve later does not
    /// require touching the simulator.
    func recoveryFraction(restSeconds: Double) -> Double {
        _ = restSeconds
        return 1.0
    }

    static let `default` = RaceConditions()
}
