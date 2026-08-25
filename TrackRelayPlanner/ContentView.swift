import SwiftUI

struct ContentView: View {
    @State private var store = AppStore()

    var body: some View {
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
            .navigationBarTitleDisplayMode(.inline)
        }
    }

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
            if let session = store.raceSession, let plan = store.plan {
                RaceDayView(session: session, plan: plan)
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
