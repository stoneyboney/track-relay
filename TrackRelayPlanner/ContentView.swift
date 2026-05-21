import SwiftUI

struct ContentView: View {
    @State private var store = AppStore()

    var body: some View {
        NavigationStack {
            List {
                NavigationLink("Team setup") {
                    SetupView(store: store)
                }
                NavigationLink("Strategy") {
                    StrategyLabView(store: store)
                }
                NavigationLink("Race plan") {
                    if let plan = store.plan {
                        PlanReviewView(plan: plan)
                    } else {
                        PlanPlaceholderView(store: store)
                    }
                }
                NavigationLink("Race day") {
                    RaceDayEntryView(store: store)
                }
            }
            .navigationTitle("Track Relay")
        }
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
        }
        .navigationTitle("Race Plan")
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
                }
            }
        }
    }
}
