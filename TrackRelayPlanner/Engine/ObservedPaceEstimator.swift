import Foundation

/// Re-forecasts the finish from what is actually happening on the track,
/// blended against the pre-race assumptions.
///
/// Race day used to re-simulate, when it re-simulated at all, from the
/// *assumed* parameters — exactly the numbers this app is worst placed to
/// know in advance, since actual durability on the day depends on sleep,
/// heat, fuelling and how the taper went. Mid-race the useful question isn't
/// "what was the plan" but "given how this is actually going, where do we
/// finish, and is there a same-or-lighter rotation that does better."
enum ObservedPaceEstimator {

    /// Laps of a runner's own data needed before the observed fit carries as
    /// much weight as the pre-race assumption (`n / (n + this)`). Six laps
    /// should barely move the forecast; by ~25 the fit should dominate it.
    /// A smooth ramp rather than a hard cutover, so the projection never
    /// jumps discontinuously the moment a lap is logged.
    static let priorWeightHalfLife = 12.0

    /// Logged laps required before a stint-length adjustment is even
    /// considered. Below this the fit is mostly noise, and a rotation change
    /// is a bigger ask than a number on a screen — it shouldn't be proposed
    /// on the strength of two or three data points.
    static let minimumLapsForRecommendation = 6

    /// A slope has to beat the prior by more than this fraction to count as
    /// "accelerating" rather than ordinary lap-to-lap noise.
    static let fadeAccelerationMargin = 0.10

    struct LiveProjection: Equatable {
        /// What the pre-race plan projects for the whole race — unchanged by
        /// anything that happened today.
        var plannedLaps: Int

        /// What the same rotation projects if the remainder of the race
        /// continues at today's *observed* pace, blended toward the plan.
        var liveLaps: Int

        /// How much weight the observed data currently carries: 0 is pure
        /// prior, 1 is pure observation. Not surfaced as a number on race
        /// day — kept here so the logic that decides whether to say anything
        /// at all is testable on its own.
        var confidence: Double

        /// True once this runner's observed decay is measurably steeper than
        /// the curve they were planned against, with enough laps logged to
        /// trust that reading. Gates the direction the recommendation search
        /// is allowed to move in — see `project(plan:completedLegs:)`.
        var fadeIsAcceleratingBeyondPlan: Bool

        /// An alternative block size for the runner being tracked, if the
        /// search found one that projects strictly more laps without asking
        /// for more from a runner who is already fading. `nil` means: don't
        /// say anything — keep the current rotation.
        var suggestedBlockSizeA: Int?
        var projectedLapsAtSuggestedBlockSize: Int?
    }

    static func project(plan: RelayPlan, completedLegs: [LapLeg]) -> LiveProjection {
        let liveRunnerA = fittedRunner(plan.runnerA, plan: plan, completedLegs: completedLegs)
        let liveRunnerB = fittedRunner(plan.runnerB, plan: plan, completedLegs: completedLegs)

        // `plan.legs`' own tail has a fixed length — the number of laps the
        // *original* pace fit into 10,000 s — so reusing it verbatim would
        // silently cap `liveLaps` at the plan's original total, hiding every
        // lap a runner who turned out faster than planned should pick up.
        // `blockSequence` is a pure function of identity and block size, not
        // pace, so for a `.fixedBlocks` plan it can be regenerated from the
        // *live* runners to get the same rotation pattern with the right
        // amount of runway instead. Other strategy kinds don't have an
        // equivalent pure regenerator available here without reimplementing
        // their own sequencing logic, so they fall back to the plan's own
        // tail and inherit the length cap as a known, narrower limitation.
        let pendingSequence: [UUID]
        if plan.strategyKind == .fixedBlocks {
            let liveSequence = StrategyBuilder.blockSequence(
                runnerA: liveRunnerA.runner,
                runnerB: liveRunnerB.runner,
                startingRunnerID: plan.startingRunnerID,
                blockSizeA: max(1, plan.blockSizeA),
                blockSizeB: max(1, plan.blockSizeB)
            )
            pendingSequence = Array(liveSequence.dropFirst(completedLegs.count))
        } else {
            pendingSequence = Array(plan.legs.dropFirst(completedLegs.count).map(\.runnerID))
        }
        let liveLaps = RaceSimulator.simulateProgressive(
            runnerA: liveRunnerA.runner,
            runnerB: liveRunnerB.runner,
            startingRunnerID: plan.startingRunnerID,
            conditions: plan.conditions,
            completedLegs: completedLegs,
            pendingLapRunnerIDs: pendingSequence
        ).totalLaps

        // Only one runner is expected to carry a durability curve in this
        // app (the walking partner is deliberately constant-pace), so the
        // "fitted" runner for confidence and recommendation purposes is
        // whichever one has something to fit. If neither or both do, there
        // is no single runner whose stint length the recommendation is about,
        // so the search below is skipped rather than guessing which one.
        let fitted: FittedRunner?
        switch (plan.runnerA.durabilityCurve, plan.runnerB.durabilityCurve) {
        case (.some, .none): fitted = liveRunnerA
        case (.none, .some): fitted = liveRunnerB
        default: fitted = nil
        }

        guard let fitted else {
            return LiveProjection(
                plannedLaps: plan.legs.count,
                liveLaps: liveLaps,
                confidence: 0,
                fadeIsAcceleratingBeyondPlan: false,
                suggestedBlockSizeA: nil,
                projectedLapsAtSuggestedBlockSize: nil
            )
        }

        let fadeAccelerating = fitted.sampleCount >= minimumLapsForRecommendation
            && fitted.observedSlope > fitted.plannedAverageSlope * (1 + fadeAccelerationMargin)

        // Gated on drifting off plan, not merely on lap count: the brief asks
        // for the *consequence* of drifting to be surfaced, not a standing
        // rotation tip. Under this model longer stints are close to always
        // better on their own (fewer handoffs, and the durability curve
        // doesn't charge extra for stint length), so gating on lap count
        // alone would make "lengthen your stints" fire even on a race going
        // exactly to plan, which isn't the feature this is.
        let isDriftingOffPlan = liveLaps != plan.legs.count
        let suggestion = fitted.sampleCount >= minimumLapsForRecommendation && isDriftingOffPlan
            ? recommendedBlockSize(
                plan: plan,
                completedLegs: completedLegs,
                liveRunnerA: liveRunnerA.runner,
                liveRunnerB: liveRunnerB.runner,
                fittedIsRunnerA: plan.runnerA.durabilityCurve != nil,
                fadeIsAccelerating: fadeAccelerating,
                baselineLaps: liveLaps
            )
            : nil

        return LiveProjection(
            plannedLaps: plan.legs.count,
            liveLaps: liveLaps,
            confidence: fitted.weight,
            fadeIsAcceleratingBeyondPlan: fadeAccelerating,
            suggestedBlockSizeA: suggestion?.blockSize,
            projectedLapsAtSuggestedBlockSize: suggestion?.laps
        )
    }

    // MARK: - Fitting one runner's observed pace

    private struct FittedRunner {
        var runner: Runner
        var sampleCount: Int
        var weight: Double
        var observedSlope: Double
        var plannedAverageSlope: Double
    }

    /// Fits an observed `base + slope × accumulatedRunningSeconds` pace model
    /// from this runner's own logged laps and blends it toward the pre-race
    /// curve. Returns the original runner, unchanged, when there is no curve
    /// to fit — that's the correct behaviour for a runner who isn't expected
    /// to fade, not a missing case.
    ///
    /// **A second confound, distinct from the within-stint one documented on
    /// `linearFit` below.** For a `.fixedBlocks` plan every lap in a runner's
    /// block shares the same planned stint length, so `stintPaceSeconds`'s
    /// short-stint credit is a *constant* across all of `points` — it lands
    /// entirely in the regression's intercept, with no bias on the fitted
    /// slope. That's a materially easier situation than the within-stint
    /// conflation, whose `consecutiveLap` position varies within a block and
    /// therefore does corrupt the slope. The fix here is accordingly just
    /// making sure the *prior* (`plannedBase`) is credited the same way the
    /// *observation* is, not a fit — see where `plannedBase` and the live
    /// runner's `baseLapSeconds` are computed below.
    private static func fittedRunner(
        _ original: Runner,
        plan: RelayPlan,
        completedLegs: [LapLeg]
    ) -> FittedRunner {
        guard let curve = original.durabilityCurve else {
            return FittedRunner(runner: original, sampleCount: 0, weight: 0, observedSlope: 0, plannedAverageSlope: 0)
        }

        let lapDistanceFactor = plan.conditions.lapDistanceFactor
        var points: [(x: Double, y: Double)] = []
        var runningSoFar = 0.0
        for leg in completedLegs {
            guard leg.runnerID == original.id else { continue }
            points.append((x: runningSoFar, y: leg.splitSeconds / lapDistanceFactor))
            runningSoFar += leg.splitSeconds
        }

        // The runner's planned stint length, not their flat base pace, is
        // the correct prior now that pace depends on stint length. For a
        // `.fixedBlocks` plan every one of this runner's legs shares the same
        // planned stint length, so the first is representative; for other
        // strategy kinds this is an approximation in the same spirit as the
        // existing flat-base one it replaces.
        let stintLengths = RaceSimulator.stintLengths(for: plan.legs.map(\.runnerID))
        let plannedStintLaps = plan.legs.firstIndex { $0.runnerID == original.id }
            .map { stintLengths[$0] } ?? 1
        let plannedBase = original.stintPaceSeconds(stintLaps: plannedStintLaps)
        // The average slope this runner's own full plan implies, used both as
        // the fallback when there's too little data to regress a slope and as
        // the "prior" the observed slope is compared against to detect a
        // worse-than-planned fade. Derived from the plan's own total running
        // time for this runner rather than a fixed constant, so it's exact
        // for whatever curve shape is actually configured — including the
        // knee variant, where a single slope is only ever an approximation.
        let plannedTotalRunning = plan.legs
            .filter { $0.runnerID == original.id }
            .reduce(0.0) { $0 + $1.splitSeconds } / lapDistanceFactor
        let plannedAverageSlope = plannedTotalRunning > 0
            ? curve.extraSeconds(accumulatedRunningSeconds: plannedTotalRunning) / plannedTotalRunning
            : 0

        let (observedBase, observedSlope) = linearFit(points, fallbackSlope: plannedAverageSlope)
        let n = Double(points.count)
        let weight = n / (n + priorWeightHalfLife)

        let blendedBase = (1 - weight) * plannedBase + weight * observedBase
        // A negative-split window can regress to a negative slope, which
        // extrapolated over the rest of the race implies a runner who keeps
        // speeding up indefinitely and eventually runs laps in zero seconds.
        // Same reasoning as `Runner.effectiveFatiguePerExtraLapSeconds`: floor
        // it at zero rather than let a few fast laps imply an unbounded
        // finish. A real negative split still raises the projection, through
        // the blended *base* pace — it just can't compound forever.
        let blendedSlope = max(0, (1 - weight) * plannedAverageSlope + weight * observedSlope)

        // A huge knee pushes `min(t, knee)` to always take `t`, so this curve
        // is exactly linear — deliberately simpler than the pre-race curve's
        // possible knee, because a handful of race-day laps cannot support
        // fitting two slopes and a breakpoint at once.
        let liveCurve = DurabilityCurve(
            kneeSeconds: .greatestFiniteMagnitude,
            preKneeSlope: blendedSlope,
            postKneeSlope: blendedSlope
        )
        // `blendedBase` is a *credited* pace — a blend of the prior and the
        // observation, both already priced at `plannedStintLaps`. But
        // `Runner.baseLapSeconds` is meant to be the uncredited, n→∞ anchor
        // that `stintPaceSeconds` subtracts a credit from. Reconstructing the
        // live runner from `blendedBase` directly would double-apply the
        // credit the next time anything calls `stintPaceSeconds` on it — so
        // de-credit back to that anchor, and carry `stintRecovery` forward
        // unchanged rather than dropping it. Leaving it `nil` (the default)
        // would price every candidate block size in the recommendation search
        // identically, silently disabling the very effect this curve adds,
        // while the fade guardrail would still restrict the search — the
        // worst of both: blind *and* cautious.
        let creditAtPlannedStint = original.stintRecovery?.credit(stintLaps: plannedStintLaps) ?? 0
        let liveRunner = Runner(
            id: original.id,
            name: original.name,
            baseLapSeconds: blendedBase + creditAtPlannedStint,
            fatiguePerExtraLapSeconds: original.fatiguePerExtraLapSeconds,
            durabilityCurve: liveCurve,
            stintRecovery: original.stintRecovery
        )

        return FittedRunner(
            runner: liveRunner,
            sampleCount: points.count,
            weight: weight,
            observedSlope: observedSlope,
            plannedAverageSlope: plannedAverageSlope
        )
    }

    /// Ordinary least squares `y = a + b·x`. With fewer than two points there
    /// is nothing to regress a slope from, so the single point (or the
    /// pre-race base, with none at all) is taken as the intercept and the
    /// slope defaults to the plan's own average — an observation shouldn't be
    /// allowed to imply a slope on its own until there are at least two.
    /// **Known limitation, deliberately not fixed in this phase:** this fit
    /// has no within-stint term, so within-stint growth and cumulative decay
    /// are conflated into one slope. A runner with a large
    /// `fatiguePerExtraLapSeconds` will read as fading faster than the
    /// pre-race curve even when matching it exactly, because the growth from
    /// one lap to the next inside a long block gets attributed to cumulative
    /// decay instead. The bias only pushes `fadeIsAcceleratingBeyondPlan`
    /// toward true, which only ever *restricts* the recommendation search —
    /// so this is conservative, not dangerous, and is left as an honest
    /// approximation rather than a two-parameter fit six laps can't support.
    private static func linearFit(_ points: [(x: Double, y: Double)], fallbackSlope: Double) -> (intercept: Double, slope: Double) {
        guard points.count >= 2 else {
            guard let only = points.first else { return (0, fallbackSlope) }
            return (only.y - fallbackSlope * only.x, fallbackSlope)
        }
        let n = Double(points.count)
        let meanX = points.reduce(0.0) { $0 + $1.x } / n
        let meanY = points.reduce(0.0) { $0 + $1.y } / n
        let denominator = points.reduce(0.0) { $0 + ($1.x - meanX) * ($1.x - meanX) }
        guard denominator > 0 else { return (meanY, fallbackSlope) }
        let numerator = points.reduce(0.0) { $0 + ($1.x - meanX) * ($1.y - meanY) }
        let slope = numerator / denominator
        return (meanY - slope * meanX, slope)
    }

    // MARK: - Stint-length recommendation

    private struct Suggestion {
        var blockSize: Int
        var laps: Int
    }

    /// Searches nearby block sizes for the fitted runner and returns the best
    /// one that beats simply continuing the plan's current rotation.
    ///
    /// Only meaningful for a `.fixedBlocks` plan — "lengthen the stints" isn't
    /// a well-formed suggestion against a greedy or alternating rotation, so
    /// those are left alone rather than translated into something else.
    ///
    /// **The guardrail, and the judgment call in how it's applied:** the
    /// durability curve depends only on this runner's own accumulated running
    /// time, not on stint boundaries, so a longer block mostly trades handoff
    /// overhead for continuous exposure rather than changing total load
    /// outright. Read literally, "never suggest an increase in intensity
    /// while fading" means never asking for a longer stretch on the track
    /// while things are visibly getting worse — so while
    /// `fadeIsAccelerating` is true, the search only considers block sizes at
    /// or below the current one. It is entirely possible that search finds
    /// nothing better, because a shorter stint also means more handoffs and
    /// therefore more total exchange cost; a `nil` result in that case is the
    /// honest answer, not a gap in the search.
    private static func recommendedBlockSize(
        plan: RelayPlan,
        completedLegs: [LapLeg],
        liveRunnerA: Runner,
        liveRunnerB: Runner,
        fittedIsRunnerA: Bool,
        fadeIsAccelerating: Bool,
        baselineLaps: Int
    ) -> Suggestion? {
        guard plan.strategyKind == .fixedBlocks,
              completedLegs.count < plan.legs.count else { return nil }

        let nextRunnerID = plan.legs[completedLegs.count].runnerID
        let nextRunnerIsA = nextRunnerID == plan.runnerA.id
        let currentBlockSize = fittedIsRunnerA ? plan.blockSizeA : plan.blockSizeB
        let otherBlockSize = fittedIsRunnerA ? plan.blockSizeB : plan.blockSizeA
        let upperBound = StrategyBuilder.maxUsefulBlock(for: fittedIsRunnerA ? liveRunnerA : liveRunnerB)

        // Whoever is up right now finishes out their *current* stint at its
        // original length — they're already committed to it — and only the
        // pattern from the next handoff onward is up for changing. Without
        // this, "shrink to 18" would mean "run 18 MORE from this exact
        // instant," which is longer than what remains of the current stint
        // whenever more than a few laps of it are already done — the opposite
        // of shrinking.
        let nextRunnerCurrentBlockSize = nextRunnerIsA ? plan.blockSizeA : plan.blockSizeB
        let alreadyDoneInBlock = RaceSimulator.countTrailingLaps(for: nextRunnerID, in: completedLegs)
        let lapsToFinishCurrentBlock = max(0, nextRunnerCurrentBlockSize - alreadyDoneInBlock)
        let afterCurrentBlockRunnerID = nextRunnerIsA ? plan.runnerB.id : plan.runnerA.id

        let searchRange: [Int] = fadeIsAccelerating
            ? Array(max(1, currentBlockSize - 6)..<currentBlockSize)
            : Array(max(1, currentBlockSize - 4)...min(upperBound, currentBlockSize + 8))
                .filter { $0 != currentBlockSize }

        var best: Suggestion?
        for candidate in searchRange {
            let candidateBlockA = fittedIsRunnerA ? candidate : otherBlockSize
            let candidateBlockB = fittedIsRunnerA ? otherBlockSize : candidate

            let sequence = Array(repeating: nextRunnerID, count: lapsToFinishCurrentBlock)
                + StrategyBuilder.blockSequence(
                    runnerA: liveRunnerA,
                    runnerB: liveRunnerB,
                    startingRunnerID: afterCurrentBlockRunnerID,
                    blockSizeA: candidateBlockA,
                    blockSizeB: candidateBlockB
                )
            let laps = RaceSimulator.simulateProgressive(
                runnerA: liveRunnerA,
                runnerB: liveRunnerB,
                startingRunnerID: plan.startingRunnerID,
                conditions: plan.conditions,
                completedLegs: completedLegs,
                pendingLapRunnerIDs: sequence
            ).totalLaps

            if laps > (best?.laps ?? baselineLaps) {
                best = Suggestion(blockSize: candidate, laps: laps)
            }
        }
        return best
    }
}
