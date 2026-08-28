import SwiftUI

struct RaceDayView: View {
    @Bindable var session: RaceDaySession
    let plan: RelayPlan

    /// Calibration updates offered by this race, once it's finished. Passed in
    /// rather than read from a store, so this view stays store-free the way
    /// the rest of it already is.
    var refitProposals: [RefitProposal] = []
    var onAcceptRefit: ((RefitProposal) -> Void)?
    var onDeclineRefit: ((RefitProposal) -> Void)?

    @State private var isHoldingEndRace = false

    private let timer = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()

    // Scale relative to largeTitle so these stay Dynamic Type-safe while
    // being genuinely huge at the default size — a glance-from-arm's-length
    // display, not just a slightly bigger label.
    @ScaledMetric(relativeTo: .largeTitle) private var runnerNameSize: CGFloat = 56
    @ScaledMetric(relativeTo: .largeTitle) private var lapNumberSize: CGFloat = 84

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                clockCard
                refitCards
                heroCard
                fuelPromptCard
                liveProjectionCard
                statusCard
                actionButtons
                progressCard
            }
            .padding()
        }
        .background(Theme.sand.ignoresSafeArea())
        .navigationTitle("Race day")
        .onReceive(timer) { date in
            session.updateElapsed(from: date)
        }
        .onAppear {
            KeepAwake.set(session.isRunning)
        }
        .onChange(of: session.isRunning) { _, isRunning in
            KeepAwake.set(isRunning)
        }
        .onDisappear {
            KeepAwake.set(false)
        }
    }

    /// Only ever non-empty once the race is over — `AppStore` gates the
    /// proposals on `isFinished`, so there's nothing to offer mid-race.
    @ViewBuilder
    private var refitCards: some View {
        ForEach(refitProposals) { proposal in
            RefitProposalCard(
                proposal: proposal,
                role: proposal.runnerID == plan.runnerA.id ? .you : .wife,
                onAccept: { onAcceptRefit?(proposal) },
                onDecline: { onDeclineRefit?(proposal) }
            )
        }
    }

    private var clockCard: some View {
        VStack(spacing: 8) {
            Text("Race clock")
                .font(Theme.body(.subheadline))
                .foregroundStyle(Theme.inkSoft)
            Text(TimeFormatting.clock(raceClockElapsed))
                .font(Theme.numeric(.largeTitle, weight: .bold))
                .foregroundStyle(Theme.ink)
            Text("Remaining: \(TimeFormatting.clock(raceClockRemaining))")
                .font(Theme.body(.title3))
                .foregroundStyle(session.isFinished ? Theme.driftwood : Theme.inkSoft)
        }
        .frame(maxWidth: .infinity)
        .themedCard()
    }

    private var heroCard: some View {
        VStack(spacing: 16) {
            if let runner = currentRunner {
                let role = plan.role(for: runner.id)
                Text(runner.name)
                    .font(.system(size: runnerNameSize, weight: .black, design: .serif))
                    .foregroundStyle(Theme.ink)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
                    .background(role.mid, in: RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous))
                    .accessibilityLabel("\(runner.name), \(role.label), on track now")
            }

            VStack(spacing: 2) {
                Text("\(session.completedLegs.count + (session.isFinished ? 0 : 1))")
                    .font(.system(size: lapNumberSize, weight: .black, design: .monospaced))
                    .foregroundStyle(Theme.ink)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                Text("of \(plan.legs.count) laps")
                    .font(Theme.body(.title3, weight: .semibold))
                    .foregroundStyle(Theme.driftwood)
            }

            lapsAheadBadge
        }
        .frame(maxWidth: .infinity)
        .themedCard()
    }

    private var lapsAheadBadge: some View {
        let delta = session.lapsAheadOfPlan
        let text: String
        let symbol: String
        let color: Color
        if delta > 0 {
            text = "+\(delta) ahead of plan"
            symbol = "arrow.up"
            color = Theme.palm
        } else if delta < 0 {
            text = "\(abs(delta)) behind plan"
            symbol = "arrow.down"
            color = Theme.clay
        } else {
            text = "On pace"
            symbol = "equal"
            color = Theme.driftwood
        }
        return Label(text, systemImage: symbol)
            .font(Theme.body(.subheadline, weight: .bold))
            .foregroundStyle(color)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(color.opacity(0.15), in: Capsule())
    }

    /// Dismissible in one tap, and never disables `Lap complete` below it —
    /// this is just another card in the scroll view, not a modal, so there is
    /// nothing for it to block.
    @ViewBuilder
    private var fuelPromptCard: some View {
        if let point = session.nextFuelPoint {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Fuel now", systemImage: "fork.knife")
                        .font(Theme.body(.body, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    Button {
                        session.dismissFuelPoint(point)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(Theme.driftwood)
                    }
                    .accessibilityLabel("Dismiss fuel prompt")
                }
                Text("\(Int(point.targetCarbsGrams)) g carbohydrate · \(Int(point.targetFluidMl)) ml fluid")
                    .font(Theme.numeric(.subheadline, weight: .semibold))
                    .foregroundStyle(Theme.inkSoft)
                Button {
                    session.logFuel(point)
                } label: {
                    Text("Took it")
                        .font(Theme.body(.subheadline, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Theme.sun, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .themedCard()
        }
    }

    /// One number, at most one recommendation — this is a screen read while
    /// breathing hard at arm's length. Shown once there's a race clock to
    /// project from; at zero laps logged the live number equals the plan's,
    /// so the "plan projected" line self-suppresses rather than needing its
    /// own visibility check.
    @ViewBuilder
    private var liveProjectionCard: some View {
        if session.isRunning || session.isFinished {
            let projection = session.liveProjection
            VStack(alignment: .leading, spacing: 6) {
                Text("Live projection")
                    .font(Theme.body(.subheadline))
                    .foregroundStyle(Theme.inkSoft)
                Text("\(projection.liveLaps) laps")
                    .font(Theme.numeric(.title2, weight: .bold))
                    .foregroundStyle(Theme.ink)
                if projection.liveLaps != projection.plannedLaps {
                    Text("Plan projected \(projection.plannedLaps).")
                        .font(Theme.body(.footnote))
                        .foregroundStyle(Theme.driftwood)
                }
                if let recommendation = stintRecommendationText(projection) {
                    Text(recommendation)
                        .font(Theme.body(.footnote, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .themedCard()
        }
    }

    private func stintRecommendationText(_ projection: ObservedPaceEstimator.LiveProjection) -> String? {
        guard let blockSize = projection.suggestedBlockSizeA,
              let laps = projection.projectedLapsAtSuggestedBlockSize else { return nil }
        let direction = blockSize > plan.blockSizeA ? "Lengthening" : "Shortening"
        return "\(direction) stints to \(blockSize) projects \(laps)."
    }

    @ViewBuilder
    private var statusCard: some View {
        if session.isRunning && !session.canStartAnotherLap {
            warningBanner
        } else {
            exchangeCard
        }
    }

    private var warningBanner: some View {
        VStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 32, weight: .bold))
            Text("No time for another lap")
                .font(Theme.display(.title2, weight: .black))
            Text("Partial laps don't count. Don't start again.")
                .font(Theme.body(.subheadline, weight: .semibold))
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(Theme.paper)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .background(Theme.clay, in: RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var exchangeCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let next = nextRunner, next.id != currentRunner?.id {
                Label("After this lap: exchange at back straight", systemImage: "arrow.left.arrow.right")
                    .foregroundStyle(Theme.ink)
                RunnerBadge(runner: next, role: plan.role(for: next.id))
            } else {
                Label("Stay on same runner — no exchange this lap", systemImage: "figure.run")
                    .foregroundStyle(Theme.ink)
            }
            if let need = session.nextLapTime {
                Text("Need \(TimeFormatting.lapSplit(need)) for a counted lap.")
                    .font(Theme.body(.footnote))
                    .foregroundStyle(Theme.driftwood)
            }
        }
        .font(Theme.body(.body, weight: .semibold))
        .frame(maxWidth: .infinity, alignment: .leading)
        .themedCard()
    }

    private var actionButtons: some View {
        VStack(spacing: 12) {
            if !session.isRunning && !session.isFinished {
                Button {
                    session.startRace()
                } label: {
                    Text("Start race")
                        .font(Theme.body(.body, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(Theme.oceanMid, in: RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            if session.isRunning {
                Button {
                    session.completeLap()
                } label: {
                    Text("Lap complete")
                        .font(Theme.body(.title2, weight: .bold))
                        .foregroundStyle(canCompleteLap ? Theme.ink : Theme.driftwood)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                        .background(canCompleteLap ? Theme.sun : Theme.sand, in: RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(!canCompleteLap)

                endRaceControl
            }

            if session.isFinished {
                Button {
                    session.reset()
                } label: {
                    Text("Reset race")
                        .font(Theme.body(.subheadline, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Theme.paper, in: RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous)
                                .stroke(Theme.sand, lineWidth: 2)
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// Deliberately hard to trigger by accident mid-race: small, subdued,
    /// and requires a one-second hold rather than a single tap.
    private var endRaceControl: some View {
        Text(isHoldingEndRace ? "Keep holding to end…" : "Hold to end race")
            .font(Theme.body(.footnote, weight: .semibold))
            .foregroundStyle(Theme.clay.opacity(isHoldingEndRace ? 1 : 0.7))
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
            .onLongPressGesture(
                minimumDuration: 1.0,
                pressing: { pressing in isHoldingEndRace = pressing },
                perform: { session.finishRace() }
            )
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Double tap and hold for one second to end the race early")
    }

    private var progressCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Completed: \(session.completedLegs.count) laps · \(TimeFormatting.distance(kilometers: Double(session.completedLegs.count * RaceRules.lapMeters) / 1000))")
                .font(Theme.body(.body, weight: .medium))
                .foregroundStyle(Theme.ink)
            if session.isRunning || session.isFinished {
                fuelProgressLine
            }
            if let last = session.completedLegs.last {
                // Pace earns its place here — "was that lap on pace?" is the
                // question mid-race — but only in this bottom card. The hero
                // block above is deliberately huge and glanceable, and the
                // "need X for a counted lap" line is split *plus* the exchange
                // penalty, so its pace equivalent wouldn't be a running pace.
                Text("Last split: \(TimeFormatting.lapSplit(last.splitSeconds)) · \(plan.pace(for: last)) at \(TimeFormatting.clock(last.cumulativeSeconds))")
                    .font(Theme.numeric(.footnote))
                    .foregroundStyle(Theme.driftwood)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(
                        "Last split \(TimeFormatting.lapSplit(last.splitSeconds)), "
                        + "\(plan.paceAccessibilityLabel(for: last)), "
                        + "at \(TimeFormatting.clock(last.cumulativeSeconds))"
                    )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themedCard()
    }

    /// Cumulative intake against the rate-implied target *to now*, not the
    /// whole-race total — that's the comparison that answers "am I on pace,"
    /// and it stays meaningful whether or not every scheduled prompt was
    /// actually taken.
    private var fuelProgressLine: some View {
        let carbsOnPace = session.cumulativeCarbsGrams >= session.targetCarbsGramsToNow - 5
        return Text("Carbs: \(Int(session.cumulativeCarbsGrams))g / \(Int(session.targetCarbsGramsToNow))g · Fluid: \(Int(session.cumulativeFluidMl))ml / \(Int(session.targetFluidMlToNow))ml")
            .font(Theme.numeric(.footnote))
            .foregroundStyle(carbsOnPace ? Theme.driftwood : Theme.clay)
    }

    private var raceClockElapsed: Double {
        session.isRunning || session.isFinished ? session.elapsedRaceSeconds : 0
    }

    private var raceClockRemaining: Double {
        max(0, RaceRules.durationSeconds - raceClockElapsed)
    }

    private var currentRunner: Runner? {
        guard let id = session.currentRunnerID else { return nil }
        return plan.runner(for: id)
    }

    private var nextRunner: Runner? {
        guard let id = session.nextRunnerID else { return nil }
        return plan.runner(for: id)
    }

    private var canCompleteLap: Bool {
        session.canCompleteLap
    }
}
