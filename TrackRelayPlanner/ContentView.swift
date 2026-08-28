import SwiftUI

struct ContentView: View {
    @Bindable var store: AppStore
    @Environment(\.scenePhase) private var scenePhase
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    var body: some View {
        #if os(macOS)
        splitBody(sections: HomeSection.allCases)
        #elseif os(iOS)
        if horizontalSizeClass == .regular {
            // .scenarios' detail view is macOS-only (it leans on AppKit
            // printing elsewhere in the app) -- excluded from what iPad
            // offers rather than shown and broken.
            splitBody(sections: HomeSection.allCases.filter { $0 != .scenarios })
        } else {
            iOSBody
        }
        #endif
    }

    private var iOSBody: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    NavigationLink {
                        SetupView(store: store)
                    } label: {
                        HomeNavCard(icon: "person.2.fill", title: "Team setup", subtitle: "Paces, fatigue, exchange penalty")
                    }
                    .buttonStyle(.plain)

                    NavigationLink {
                        StrategyLabView(store: store)
                    } label: {
                        HomeNavCard(icon: "chart.bar.fill", title: "Strategy", subtitle: "Pick a pattern, see the projection")
                    }
                    .buttonStyle(.plain)

                    NavigationLink {
                        if let plan = store.plan {
                            PlanReviewView(plan: plan)
                        } else {
                            PlanPlaceholderView(store: store)
                        }
                    } label: {
                        HomeNavCard(icon: "list.bullet.clipboard.fill", title: "Race plan", subtitle: "Full lap-by-lap timeline")
                    }
                    .buttonStyle(.plain)

                    NavigationLink {
                        RaceDayEntryView(store: store)
                    } label: {
                        HomeNavCard(icon: "flag.checkered", title: "Race day", subtitle: "Live lap tracking and warnings")
                    }
                    .buttonStyle(.plain)
                }
                .padding()
            }
            .background(Theme.sand.ignoresSafeArea())
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
        }
        .onChange(of: scenePhase) { _, phase in
            // Backstop for setup edits, which aren't individually persisted.
            // Race state is already written the moment each lap is logged.
            if phase != .active { store.save() }
        }
    }

    #if os(macOS) || os(iOS)
    @State private var selection: HomeSection? = .strategy

    /// Shared between macOS and iPad's regular-width layout — the sidebar
    /// itself doesn't differ, only which sections are offered (`sections`)
    /// and, on iPad, when it's shown at all (see `body`).
    private func splitBody(sections: [HomeSection]) -> some View {
        NavigationSplitView {
            List(sections, selection: $selection) { section in
                Label(section.title, systemImage: section.icon)
            }
            .navigationTitle("Relay strategy")
        } detail: {
            NavigationStack {
                detailView(for: selection ?? .strategy)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { store.save() }
        }
    }

    @ViewBuilder
    private func detailView(for section: HomeSection) -> some View {
        switch section {
        case .teamSetup:
            SetupView(store: store)
        case .strategy:
            StrategyLabView(store: store)
        case .racePlan:
            if let plan = store.plan {
                PlanReviewView(plan: plan)
            } else {
                PlanPlaceholderView(store: store)
            }
        case .raceDay:
            RaceDayEntryView(store: store)
        case .scenarios:
            #if os(macOS)
            ScenarioComparisonView(store: store)
            #else
            EmptyView()   // unreachable: filtered out of `sections` in `body`
            #endif
        }
    }
    #endif

    private var header: some View {
        ZStack(alignment: .topTrailing) {
            VStack(alignment: .leading, spacing: 8) {
                Text("TRACK RELAY · 2026")
                    .font(Theme.body(.caption, weight: .bold))
                    .foregroundStyle(Theme.oceanDeep)

                (
                    Text("Relay\n")
                        .font(Theme.display(.largeTitle, weight: .black))
                        .foregroundStyle(Theme.ink)
                    + Text("strategy")
                        .font(Theme.displayItalic(.largeTitle))
                        .foregroundStyle(Theme.hibiscus)
                )

                Text("How far can you and your wife go together in 10,000 seconds?")
                    .font(Theme.body(.subheadline))
                    .foregroundStyle(Theme.inkSoft)
            }
            .padding(.trailing, 56)

            HibiscusFlower(size: 52)
                .rotationEffect(.degrees(-8))
        }
        .padding(.top, 8)
        .padding(.bottom, 4)
    }
}

#if os(macOS) || os(iOS)
private enum HomeSection: String, CaseIterable, Identifiable {
    case teamSetup, strategy, racePlan, raceDay, scenarios

    var id: Self { self }

    var title: String {
        switch self {
        case .teamSetup: "Team setup"
        case .strategy: "Strategy"
        case .racePlan: "Race plan"
        case .raceDay: "Race day"
        case .scenarios: "Scenarios"
        }
    }

    var icon: String {
        switch self {
        case .teamSetup: "person.2.fill"
        case .strategy: "chart.bar.fill"
        case .racePlan: "list.bullet.clipboard.fill"
        case .raceDay: "flag.checkered"
        case .scenarios: "square.stack.3d.up.fill"
        }
    }
}
#endif

private struct HomeNavCard: View {
    let icon: String
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Theme.sun.opacity(0.2))
                    .frame(width: 48, height: 48)
                Image(systemName: icon)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.sun.opacity(0.9))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(Theme.body(.body, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Text(subtitle)
                    .font(Theme.body(.footnote))
                    .foregroundStyle(Theme.inkSoft)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.driftwood)
        }
        .frame(minHeight: 44)
        .themedCard()
    }
}

private struct PlanPlaceholderView: View {
    @Bindable var store: AppStore

    var body: some View {
        ContentUnavailableView {
            Label("No plan yet", systemImage: "list.bullet.clipboard")
        } description: {
            Text("Build a strategy plan first.")
        } actions: {
            Button("Build plan") {
                store.buildPlan()
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.ocean)
        }
        .background(Theme.sand.ignoresSafeArea())
        .navigationTitle("Race plan")
    }
}

private struct RaceDayEntryView: View {
    @Bindable var store: AppStore

    var body: some View {
        Group {
            if let snapshot = store.resumableSnapshot {
                // A saved race takes priority over starting a new one, but is
                // never adopted silently — an abandoned race shouldn't
                // resurrect itself just because you opened the screen.
                ResumeRaceCard(snapshot: snapshot, store: store)
            } else if let session = store.raceSession, let plan = store.plan {
                RaceDayView(
                    session: session,
                    plan: plan,
                    refitProposals: store.pendingRefitProposals,
                    onAcceptRefit: { store.acceptRefit($0) },
                    onDeclineRefit: { store.declineRefit($0) }
                )
            } else {
                ContentUnavailableView {
                    Label("Race not ready", systemImage: "flag.checkered")
                } description: {
                    Text("Create a plan, then start race day.")
                } actions: {
                    Button("Prepare race day") {
                        store.startRaceDay()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.ocean)
                }
                .background(Theme.sand.ignoresSafeArea())
            }
        }
    }
}

private struct ResumeRaceCard: View {
    let snapshot: RaceDaySessionSnapshot
    @Bindable var store: AppStore

    @State private var confirmingDiscard = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 12) {
                    Label("Race in progress", systemImage: "figure.run")
                        .font(Theme.display(.title2))
                        .foregroundStyle(Theme.ink)

                    Text("A race was still running when the app closed. Its clock has kept going since then.")
                        .font(Theme.body(.subheadline))
                        .foregroundStyle(Theme.inkSoft)

                    VStack(spacing: 8) {
                        detailRow("Laps logged", "\(snapshot.completedLegs.count)")
                        if let startedAt = snapshot.raceStartedAt {
                            detailRow("Started", startedAt.formatted(date: .abbreviated, time: .shortened))
                            detailRow("Elapsed now", TimeFormatting.clock(min(RaceRules.durationSeconds, Date().timeIntervalSince(startedAt))))
                        }
                    }
                }
                .themedCard()

                Button {
                    store.resumeSavedRace()
                } label: {
                    Text("Resume race")
                        .font(Theme.body(.title3, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 20)
                        .background(Theme.oceanMid, in: RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous))
                }
                .buttonStyle(.plain)

                Button(role: .destructive) {
                    confirmingDiscard = true
                } label: {
                    Text("Discard it")
                        .font(Theme.body(.subheadline, weight: .semibold))
                        .foregroundStyle(Theme.clay)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.plain)
            }
            .padding()
        }
        .background(Theme.sand.ignoresSafeArea())
        .navigationTitle("Race day")
        .confirmationDialog(
            "Discard the saved race?",
            isPresented: $confirmingDiscard,
            titleVisibility: .visible
        ) {
            Button("Discard \(snapshot.completedLegs.count) logged laps", role: .destructive) {
                store.discardSavedRace()
            }
            Button("Keep it", role: .cancel) {}
        } message: {
            Text("This can't be undone.")
        }
    }

    private func detailRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(Theme.body(.subheadline))
                .foregroundStyle(Theme.inkSoft)
            Spacer()
            Text(value)
                .font(Theme.numeric(.subheadline, weight: .bold))
                .foregroundStyle(Theme.ink)
        }
    }
}
