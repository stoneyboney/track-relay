import Foundation

/// A proposed calibration update, derived from a race that just finished.
///
/// Never applied on its own — `AppStore.acceptRefit(_:)` has to be called
/// explicitly. A calibration is a claim about what this athlete can hold, and
/// silently overwriting it with one race's worth of evidence is exactly the
/// kind of unexamined confidence this whole feature is built to avoid.
struct RefitProposal: Equatable, Identifiable {
    var id: UUID
    var runnerID: UUID
    var runnerName: String
    var kind: RunnerKind

    /// The result just achieved, already converted to running metres and
    /// running seconds. See `DurabilityRefit.anchor(for:)` for why that
    /// conversion is the delicate part.
    var newAnchor: RaceAnchor

    var currentExponent: DurabilityExponent
    /// `nil` for a walker — their model has no exponent to refit. The anchor
    /// still matters to them, because it can extend the range over which their
    /// estimate is measured rather than extrapolated.
    var proposedExponent: DurabilityExponent?

    var currentAnchorCount: Int

    /// True when this race pushes a walker past what she had previously
    /// demonstrated, moving part of her estimate from extrapolated to measured.
    var extendsDemonstratedRange: Bool

    var exponentDelta: Double? {
        guard let proposedExponent else { return nil }
        return proposedExponent.value - currentExponent.value
    }

    /// Whether accepting would change anything at all. A proposal that changes
    /// nothing is never offered — see `DurabilityRefit.proposals`.
    var isMeaningful: Bool {
        if let delta = exponentDelta { return abs(delta) >= DurabilityRefit.meaningfulExponentChange }
        return extendsDemonstratedRange
    }

    /// The pace this race actually demonstrated, per 400 m. **Worth looking at
    /// before accepting**: a lap where the runner stopped for a bathroom break
    /// is recorded as a slow lap, not as stoppage, so a contaminated race would
    /// show up here as an implausibly slow figure.
    var demonstratedSecondsPer400m: Double { newAnchor.secondsPer400m }
}

enum DurabilityRefit {
    /// Below this many laps a result is noise rather than a data point, and
    /// fitting a fade rate through it would be false precision.
    static let minimumLapsToAnchor = 5

    /// Exponent changes smaller than this aren't worth interrupting anyone
    /// about — they're inside the noise of a single race.
    static let meaningfulExponentChange = 0.01

    /// Converts one runner's share of a finished race into an anchor.
    ///
    /// **This is where the unit trap lives**, and getting it wrong here would
    /// silently poison every future prognosis. Two things make it safe:
    ///
    /// - Distance uses `conditions.metersPerCountedLap`, not the nominal 400 m,
    ///   so an outer-lane race isn't recorded as if it were lane 1.
    /// - Time sums `LapLeg.splitSeconds`, which `RaceDaySession.completeLap`
    ///   already defines as this runner's own running time with the handoff
    ///   cost stripped out — not elapsed race time, and not their share of the
    ///   clock. Using elapsed time would reintroduce exactly the error that
    ///   made the 2025 reference race look 10 percentage points worse than it
    ///   was.
    ///
    /// The residual caveat, which no code can fix: a lap where the runner
    /// stopped mid-lap is recorded as a slow lap rather than as stoppage. The
    /// 2025 anchor could exclude 329 s of standing because it was reconstructed
    /// from a distance stream; a tap-logged race has no such signal. That is
    /// part of why a refit is proposed for review instead of applied.
    static func anchor(
        for runner: Runner,
        plan: RelayPlan,
        completedLegs: [LapLeg],
        finishedAt: Date = Date()
    ) -> RaceAnchor? {
        let legs = completedLegs.filter { $0.runnerID == runner.id }
        guard legs.count >= minimumLapsToAnchor else { return nil }

        let meters = Double(legs.count) * plan.conditions.metersPerCountedLap
        let seconds = legs.reduce(0) { $0 + $1.splitSeconds }
        guard meters > 0, seconds > 0 else { return nil }

        let year = Calendar.current.component(.year, from: finishedAt)
        return RaceAnchor(
            label: "\(year) race",
            distanceMeters: meters,
            runningSeconds: seconds,
            date: finishedAt,
            sourceRaceID: plan.id
        )
    }

    /// The proposal for one runner, or nil when there's nothing worth
    /// proposing — too few laps, already recorded from this race, or a change
    /// too small to matter.
    static func proposal(
        for runner: Runner,
        plan: RelayPlan,
        completedLegs: [LapLeg],
        finishedAt: Date = Date()
    ) -> RefitProposal? {
        // Already accepted for this race: don't offer it twice.
        guard !runner.anchors.contains(where: { $0.sourceRaceID == plan.id }) else { return nil }
        guard let newAnchor = anchor(
            for: runner, plan: plan, completedLegs: completedLegs, finishedAt: finishedAt
        ) else { return nil }

        let current = runner.effectiveDurabilityExponent
        let combined = runner.anchors + [newAnchor]

        let proposedExponent: DurabilityExponent?
        switch runner.kind {
        case .runner:
            proposedExponent = DurabilityExponent.fitted(from: combined)
        case .walker:
            // A walker's model has no fade rate to fit; one demonstrated walk
            // is the whole of it. What a new result can do is widen the range
            // that estimate is measured over.
            proposedExponent = nil
        }

        let previousLongest = runner.anchors.map(\.distanceMeters).max() ?? 0

        let proposal = RefitProposal(
            id: UUID(),
            runnerID: runner.id,
            runnerName: runner.name,
            kind: runner.kind,
            newAnchor: newAnchor,
            currentExponent: current,
            proposedExponent: proposedExponent,
            currentAnchorCount: runner.anchors.count,
            extendsDemonstratedRange: newAnchor.distanceMeters > previousLongest
        )

        // A first calibration is always worth offering, even if the numeric
        // change happens to be small: it moves the estimate from "textbook"
        // to "fitted from your own results", which is the difference the UI
        // reports as confidence.
        let firstCalibration = !current.isCalibrated && proposedExponent?.isCalibrated == true
        guard proposal.isMeaningful || firstCalibration else { return nil }
        return proposal
    }

    /// Proposals for everyone who ran enough of the race to have produced
    /// evidence.
    ///
    /// `runners` must be the **live** runners, not `plan.runnerA`/`runnerB`.
    /// A `RelayPlan` stores the runners as they were when it was built, so its
    /// copies never see an anchor added afterwards — computing proposals from
    /// them would re-offer a refit that had already been accepted, forever.
    static func proposals(
        plan: RelayPlan,
        completedLegs: [LapLeg],
        runners: [Runner],
        finishedAt: Date = Date()
    ) -> [RefitProposal] {
        runners.compactMap {
            proposal(for: $0, plan: plan, completedLegs: completedLegs, finishedAt: finishedAt)
        }
    }

    /// Applies a proposal to a runner: records the result, then refits.
    ///
    /// The anchor is kept regardless of kind, because results accumulate — a
    /// third and fourth race are what turn a two-point fit into something
    /// worth trusting. The exponent is only touched for a `.runner`.
    static func apply(_ proposal: RefitProposal, to runner: inout Runner) {
        guard !runner.anchors.contains(where: { $0.sourceRaceID == proposal.newAnchor.sourceRaceID
            && proposal.newAnchor.sourceRaceID != nil }) else { return }

        runner.anchors.append(proposal.newAnchor)
        if runner.kind == .runner {
            // Refit from everything now known, not just the proposed pair.
            runner.durabilityExponent = DurabilityExponent.fitted(from: runner.anchors)
        }
    }
}
