import Foundation
import Observation

@Observable
final class AppStore {
    /// Base pace is seconds per **400 m**, not per counted lap — see
    /// `Runner.baseLapSeconds`. 138 s (2:18) is a deliberately conservative
    /// long-stint reference, not a fresh-legs target: a threshold-derived
    /// number (CP/LTHR project a 3:48 marathon) overshoots by the same margin
    /// this athlete's actual marathon PB (4:12:33) undershoots it — speed
    /// isn't the limiter, holding pace past two hours is, and deriving a
    /// target from threshold values ignores exactly that. `stintRecovery`
    /// below means a short stint reads faster than this number, which is the
    /// point: 138 is what a long, unbroken stint costs, not a ceiling.
    var runnerA = Runner(
        name: "You",
        baseLapSeconds: 138,
        fatiguePerExtraLapSeconds: 0.3,
        durabilityCurve: .linearFit2025,
        stintRecovery: .provisional
    )

    /// No durability curve, deliberately. She covers ~4 km across the whole
    /// race against a recent 5 k walk in 54:00, so endurance is not her
    /// limiter and a running fade curve would invent a constraint she does not
    /// have. Her plausible limiter is the opposite one — cooling and
    /// stiffening while standing between laps — which is not modelled yet.
    var runnerB = Runner(name: "Wife", baseLapSeconds: 259, fatiguePerExtraLapSeconds: 0)

    var startingRunnerID: UUID?
    var exchangePenaltySeconds: Double = 2
    var metersPerCountedLap: Double = Physiology.defaultMetersPerCountedLap
    var fuelPlan: FuelPlan = .default

    /// A practical ceiling on consecutive laps for either runner, independent
    /// of `StintRecoveryCurve`. The curve makes a long stint cost a little
    /// more; it was never going to make one unattractive on its own, since a
    /// few seconds a lap doesn't outweigh saved handoff overhead at the scale
    /// this race runs at. This is the guardrail for everything the curve
    /// doesn't model: fuelling logistics, mental tolerance, a bathroom break,
    /// and a teammate who is a participant rather than a rounding error.
    var maxConsecutiveLaps: Int = RaceRules.defaultMaxConsecutiveLaps

    var strategyKind: StrategyKind = .optimized
    var blockSizeA: Int = 2
    var blockSizeB: Int = 2
    var plan: RelayPlan?
    var raceSession: RaceDaySession?

    /// Set by `optimizeStrategy()` when the winning block pattern sat on the
    /// boundary of the searched range, so the UI can flag it as a possibly
    /// truncated answer rather than a confident optimum.
    private(set) var optimizerHitSearchEdge = false

    /// Set by `optimizeStrategy()` when the winning block pattern is pinned by
    /// `maxConsecutiveLaps` specifically, distinct from `optimizerHitSearchEdge`
    /// — the two call for different messages ("this is a physiological
    /// boundary" versus "raise your own limit if you want more").
    private(set) var optimizerHitConsecutiveLapCap = false

    /// A saved in-progress race found at launch, waiting on a resume/discard
    /// decision. Deliberately not turned into `raceSession` automatically —
    /// an abandoned race shouldn't resurrect itself.
    private(set) var resumableSnapshot: RaceDaySessionSnapshot?

    @ObservationIgnored private let store: PersistenceStore

    init(store: PersistenceStore = FilePersistenceStore()) {
        self.store = store

        if let saved = store.load(AppStoreSnapshot.self, from: .appSettings),
           saved.schemaVersion == SnapshotSchema.current {
            // Restore the setup rather than re-deriving it: the optimizer
            // search is not free, and a previously chosen strategy is a
            // deliberate choice we shouldn't silently overwrite on launch.
            runnerA = saved.runnerA
            runnerB = saved.runnerB
            startingRunnerID = saved.startingRunnerID
            exchangePenaltySeconds = saved.exchangePenaltySeconds
            metersPerCountedLap = saved.metersPerCountedLap
            fuelPlan = saved.fuelPlan
            maxConsecutiveLaps = saved.maxConsecutiveLaps
            strategyKind = saved.strategyKind
            blockSizeA = saved.blockSizeA
            blockSizeB = saved.blockSizeB
            buildPlan()
        } else {
            // First launch: start from the brute-force result, not the naive
            // greedy default — with mismatched paces, greedy alone can end up
            // never handing off.
            optimizeStrategy()
        }

        let savedRace = store.load(RaceDaySessionSnapshot.self, from: .raceSession)
        resumableSnapshot = (savedRace?.isResumable ?? false) ? savedRace : nil
    }

    var effectiveStartingRunnerID: UUID {
        startingRunnerID ?? runnerA.id
    }

    /// Race-level parameters assembled from the individually-edited settings.
    /// `restartSeconds` stays 0 until there is data to fit it from.
    var conditions: RaceConditions {
        RaceConditions(
            exchange: ExchangeCost(handoffSeconds: exchangePenaltySeconds),
            metersPerCountedLap: metersPerCountedLap
        )
    }

    // MARK: - Persistence

    var snapshot: AppStoreSnapshot {
        AppStoreSnapshot(
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: startingRunnerID,
            exchangePenaltySeconds: exchangePenaltySeconds,
            metersPerCountedLap: metersPerCountedLap,
            fuelPlan: fuelPlan,
            maxConsecutiveLaps: maxConsecutiveLaps,
            strategyKind: strategyKind,
            blockSizeA: blockSizeA,
            blockSizeB: blockSizeB
        )
    }

    /// Persists setup and, if a race is underway, the race itself. Cheap
    /// enough to call on every meaningful change and on backgrounding.
    func save() {
        try? store.save(snapshot, as: .appSettings)
        if let raceSession {
            try? store.save(raceSession.snapshot, as: .raceSession)
        }
    }

    /// Adopts the saved in-progress race, rebuilding its clock from the stored
    /// wall-clock start.
    func resumeSavedRace() {
        guard let resumableSnapshot,
              let restored = RaceDaySession(snapshot: resumableSnapshot) else { return }
        adopt(restored)
        plan = restored.plan
        self.resumableSnapshot = nil
        save()
    }

    /// Wires a session's change hook to persistence, so every logged lap is
    /// written out immediately rather than at some later checkpoint.
    private func adopt(_ session: RaceDaySession) {
        session.onStateChange = { [weak self] in self?.save() }
        raceSession = session
    }

    func discardSavedRace() {
        resumableSnapshot = nil
        store.clear(.raceSession)
    }

    // MARK: - Planning

    func buildPlan() {
        plan = StrategyBuilder.makePlan(
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: effectiveStartingRunnerID,
            conditions: conditions,
            strategy: strategyKind,
            blockSizeA: blockSizeA,
            blockSizeB: blockSizeB,
            fuelPlan: fuelPlan
        )
    }

    func optimizeStrategy() {
        let optimized = StrategyBuilder.optimize(
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: effectiveStartingRunnerID,
            conditions: conditions,
            maxConsecutiveLaps: maxConsecutiveLaps
        )
        strategyKind = optimized.strategy
        blockSizeA = optimized.blockSizeA
        blockSizeB = optimized.blockSizeB
        optimizerHitSearchEdge = optimized.isAtSearchEdge
        optimizerHitConsecutiveLapCap = optimized.isAtConsecutiveLapCap
        plan = RelayPlan(
            id: UUID(),
            createdAt: Date(),
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: effectiveStartingRunnerID,
            conditions: conditions,
            strategyKind: optimized.strategy,
            blockSizeA: optimized.blockSizeA,
            blockSizeB: optimized.blockSizeB,
            legs: optimized.result.legs,
            fuelPlan: fuelPlan,
            fuelPoints: FuelScheduling.schedule(
                legs: optimized.result.legs,
                runnerA: runnerA,
                runnerB: runnerB,
                conditions: conditions,
                fuelPlan: fuelPlan
            )
        )
    }

    func previewSimulation() -> RaceSimulationResult {
        let sequence = StrategyBuilder.buildLapSequence(
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: effectiveStartingRunnerID,
            conditions: conditions,
            strategy: strategyKind,
            blockSizeA: blockSizeA,
            blockSizeB: blockSizeB
        )
        return RaceSimulator.simulate(
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: effectiveStartingRunnerID,
            conditions: conditions,
            lapRunnerIDs: sequence
        )
    }

    func startRaceDay() {
        if plan == nil { buildPlan() }
        guard let plan else { return }
        adopt(RaceDaySession(plan: plan))
        save()
    }
}
