import Foundation

#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// Keeps the device from sleeping while a race is running, live on Race day.
///
/// iOS and macOS have no shared API for this: iOS toggles a flag on
/// `UIApplication`, macOS holds an activity token from `ProcessInfo` for as
/// long as sleep should stay disabled. This wraps both behind one call so
/// `RaceDayView` doesn't need to know which platform it's on.
enum KeepAwake {
    #if os(macOS)
    private static var activity: NSObjectProtocol?
    #endif

    static func set(_ enabled: Bool) {
        #if os(iOS)
        UIApplication.shared.isIdleTimerDisabled = enabled
        #elseif os(macOS)
        if enabled {
            guard activity == nil else { return }
            activity = ProcessInfo.processInfo.beginActivity(
                options: [.idleSystemSleepDisabled, .idleDisplaySleepDisabled],
                reason: "Live race tracking"
            )
        } else if let activity {
            ProcessInfo.processInfo.endActivity(activity)
            self.activity = nil
        }
        #endif
    }
}
