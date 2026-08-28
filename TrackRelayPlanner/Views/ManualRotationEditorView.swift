import SwiftUI

#if os(macOS)
/// A hand-built rotation, lap by lap. `StrategyKind.manual` and
/// `manualLapRunnerIDs` have existed end-to-end in the engine
/// (`StrategyBuilder.buildLapSequence`/`makePlan`) since before either
/// platform had UI for it. Reordering and per-lap runner swaps are precise,
/// fiddly-on-touch operations that are natural with a mouse — the reason
/// this editor, and `.manual` in the picker, are macOS-only.
///
/// Edits here don't rebuild the plan immediately, matching how the
/// fixed-blocks steppers behave: adjust, then press "Build plan from
/// selection" to see the result. Auto-rebuilding on every drag or tap would
/// also silently replace a plan built under a *different* strategy the
/// moment the picker switches to Manual, before the user has changed
/// anything here.
struct ManualRotationEditorView: View {
    @Bindable var store: AppStore

    private var maxLaps: Int {
        StrategyBuilder.maxPossibleLaps(runnerA: store.runnerA, runnerB: store.runnerB)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Manual rotation")
                    .font(Theme.body(.subheadline, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("\(store.manualLapRunnerIDs.count) laps")
                    .font(Theme.body(.footnote))
                    .foregroundStyle(Theme.driftwood)
                Button {
                    addLap()
                } label: {
                    Label("Add lap", systemImage: "plus.circle.fill")
                }
                .buttonStyle(.plain)
                .disabled(store.manualLapRunnerIDs.count >= maxLaps)
            }

            if store.manualLapRunnerIDs.isEmpty {
                Text("No laps yet. Add one, then click a lap to swap who runs it, or drag to reorder.")
                    .font(Theme.body(.footnote))
                    .foregroundStyle(Theme.driftwood)
            } else {
                List {
                    ForEach(Array(store.manualLapRunnerIDs.enumerated()), id: \.offset) { index, runnerID in
                        row(index: index, runnerID: runnerID)
                    }
                    .onMove { source, destination in
                        store.manualLapRunnerIDs.move(fromOffsets: source, toOffset: destination)
                    }
                    .onDelete { offsets in
                        store.manualLapRunnerIDs.remove(atOffsets: offsets)
                    }
                }
                .frame(minHeight: 180, maxHeight: 320)
            }
        }
    }

    private func row(index: Int, runnerID: UUID) -> some View {
        let role: RunnerRole = runnerID == store.runnerA.id ? .you : .wife
        let name = runnerID == store.runnerA.id ? store.runnerA.name : store.runnerB.name
        return Button {
            store.manualLapRunnerIDs[index] = runnerID == store.runnerA.id ? store.runnerB.id : store.runnerA.id
        } label: {
            HStack {
                Text("Lap \(index + 1)")
                    .font(Theme.body(.footnote))
                    .foregroundStyle(Theme.inkSoft)
                Spacer()
                Text(name)
                    .font(Theme.body(.subheadline, weight: .semibold))
                    .foregroundStyle(role.deep)
            }
        }
        .buttonStyle(.plain)
    }

    /// Alternates onto A first when the list is empty, so a fresh manual
    /// sequence doesn't default to whichever runner happens to sort first.
    private func addLap() {
        let last = store.manualLapRunnerIDs.last ?? store.runnerB.id
        let next = last == store.runnerA.id ? store.runnerB.id : store.runnerA.id
        store.manualLapRunnerIDs.append(next)
    }
}
#endif
