import SwiftUI

#if os(macOS)
import AppKit
#endif

@main
struct TrackRelayPlannerApp: App {
    @State private var store = AppStore()

    var body: some Scene {
        WindowGroup {
            ContentView(store: store)
                .preferredColorScheme(.light)
                #if os(macOS)
                .frame(minWidth: 420, idealWidth: 480, minHeight: 700, idealHeight: 800)
                #endif
        }
        .commands {
            #if os(macOS)
            // A second window would own a second, independent AppStore that
            // silently drifts from the first (edits in one wouldn't appear
            // in the other until relaunch) -- there's exactly one store, so
            // there's exactly one window.
            CommandGroup(replacing: .newItem) { }
            CommandGroup(after: .saveItem) {
                Button("Print Race Plan…") {
                    printRacePlan()
                }
                .keyboardShortcut("p", modifiers: .command)
                .disabled(store.plan == nil)
            }
            #endif
        }

        #if os(macOS)
        Settings {
            SetupView(store: store)
                .frame(minWidth: 480, minHeight: 600)
        }
        #endif
    }

    #if os(macOS)
    private func printRacePlan() {
        guard let plan = store.plan else { return }
        let hostingView = NSHostingView(
            rootView: PlanReviewView(plan: plan, initialShowAllLaps: true)
                .frame(width: 612)   // US Letter width in points
        )
        hostingView.setFrameSize(hostingView.fittingSize)

        let printInfo = NSPrintInfo.shared
        printInfo.verticalPagination = .automatic
        printInfo.horizontalPagination = .automatic

        NSPrintOperation(view: hostingView, printInfo: printInfo).run()
    }
    #endif
}
