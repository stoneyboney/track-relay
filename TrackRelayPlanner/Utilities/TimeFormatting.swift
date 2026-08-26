import Foundation

enum TimeFormatting {
    static func clock(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded()))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }

    static func lapSplit(_ seconds: Double) -> String {
        String(format: "%.1f s", seconds)
    }

    static func distance(kilometers: Double) -> String {
        String(format: "%.2f km", kilometers)
    }

    // MARK: - Pace

    /// Shown instead of a pace when the lap time can't produce a meaningful one.
    static let pacePlaceholder = "—/km"

    /// How many laps make a kilometre — the multiplier from lap time to pace.
    /// Derived from the track distance rather than hardcoded to 2.5, so it
    /// stays correct if `lapMeters` ever becomes configurable.
    static var lapsPerKilometre: Double {
        1000 / Double(RaceRules.lapMeters)
    }

    /// Pace equivalent of a lap time, as `MM:SS/km` — seconds zero-padded,
    /// minutes unpadded (`5:05/km`, `10:50/km`).
    ///
    /// Derived display only. Seconds remain the stored value: 325 s and 326 s
    /// both render as `5:25/km`, so this conversion is deliberately one-way.
    ///
    /// Doesn't assume the caller clamped its input — a non-positive or
    /// non-finite lap time yields a placeholder rather than a nonsense pace.
    static func pacePerKilometre(lapSeconds: Double) -> String {
        guard lapSeconds.isFinite, lapSeconds > 0 else { return pacePlaceholder }

        let (minutes, seconds) = paceComponents(lapSeconds: lapSeconds)
        return String(format: "%d:%02d/km", minutes, seconds)
    }

    /// Spoken form for VoiceOver — "5 minutes 25 seconds per kilometre" rather
    /// than the raw glyphs, which would otherwise be read as a time of day.
    static func pacePerKilometreAccessibilityLabel(lapSeconds: Double) -> String {
        guard lapSeconds.isFinite, lapSeconds > 0 else { return "Pace unavailable" }

        let (minutes, seconds) = paceComponents(lapSeconds: lapSeconds)
        let minutePart = "\(minutes) minute\(minutes == 1 ? "" : "s")"
        guard seconds > 0 else { return "\(minutePart) per kilometre" }
        return "\(minutePart) \(seconds) second\(seconds == 1 ? "" : "s") per kilometre"
    }

    /// Whole minutes and seconds per kilometre, rounded to the nearest second.
    /// Rounding is applied to the total before splitting so a value like 59.6 s
    /// per km becomes 1:00, never 0:60.
    private static func paceComponents(lapSeconds: Double) -> (minutes: Int, seconds: Int) {
        let totalSeconds = Int((lapSeconds * lapsPerKilometre).rounded())
        return (totalSeconds / 60, totalSeconds % 60)
    }
}
