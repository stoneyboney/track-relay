import Foundation
import Observation

@Observable
final class AppStore {
    var runnerA = Runner(name: "You", baseLapSeconds: 130, fatiguePerExtraLapSeconds: 1.5)
    var runnerB = Runner(name: "Wife", baseLapSeconds: 259, fatiguePerExtraLapSeconds: 1)
    var startingRunnerID: UUID?
    var exchangePenaltySeconds: Double = 2
    var strategyKind: StrategyKind = .optimized
    var blockSizeA: Int = 2
    var blockSizeB: Int = 2
    var plan: RelayPlan?
    var raceSession: RaceDaySession?

    /// Set by `optimizeStrategy()` when the winning block pattern sat on the
    /// boundary of the searched range, so the UI can flag it as a possibly
    /// truncated answer rather than a confident optimum.
    private(set) var optimizerHitSearchEdge = false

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

    // MARK: - Persistence

    var snapshot: AppStoreSnapshot {
        AppStoreSnapshot(
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: startingRunnerID,
            exchangePenaltySeconds: exchangePenaltySeconds,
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
            exchangePenaltySeconds: exchangePenaltySeconds,
            strategy: strategyKind,
            blockSizeA: blockSizeA,
            blockSizeB: blockSizeB
        )
    }

    func optimizeStrategy() {
        let optimized = StrategyBuilder.optimize(
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: effectiveStartingRunnerID,
            exchangePenaltySeconds: exchangePenaltySeconds
        )
        strategyKind = optimized.strategy
        blockSizeA = optimized.blockSizeA
        blockSizeB = optimized.blockSizeB
        optimizerHitSearchEdge = optimized.isAtSearchEdge
        plan = RelayPlan(
            id: UUID(),
            createdAt: Date(),
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: effectiveStartingRunnerID,
            exchangePenaltySeconds: exchangePenaltySeconds,
            strategyKind: optimized.strategy,
            blockSizeA: optimized.blockSizeA,
            blockSizeB: optimized.blockSizeB,
            legs: optimized.result.legs
        )
    }

    func previewSimulation() -> RaceSimulationResult {
        let sequence = StrategyBuilder.buildLapSequence(
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: effectiveStartingRunnerID,
            exchangePenaltySeconds: exchangePenaltySeconds,
            strategy: strategyKind,
            blockSizeA: blockSizeA,
            blockSizeB: blockSizeB
        )
        return RaceSimulator.simulate(
            runnerA: runnerA,
            runnerB: runnerB,
            startingRunnerID: effectiveStartingRunnerID,
            exchangePenaltySeconds: exchangePenaltySeconds,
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
