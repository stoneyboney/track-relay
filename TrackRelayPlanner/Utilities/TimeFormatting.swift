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

    /// A duration already expressed per kilometre, as `MM:SS/km`.
    ///
    /// Distinct from `pacePerKilometre(lapSeconds:)`, which *converts* a lap
    /// time into a pace. This one takes a value that is already seconds per
    /// km — a lactate-threshold pace, say — and only formats it. Running it
    /// through `lapSplit` instead renders "293.0 s", which is right for a lap
    /// time and meaningless for a pace.
    static func pacePerKilometre(secondsPerKilometre seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else { return pacePlaceholder }
        let whole = Int(seconds.rounded())
        return String(format: "%d:%02d/km", whole / 60, whole % 60)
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
    /// - Parameter metersPerLap: ground actually covered by this lap. Defaults
    ///   to the nominal 400 m, which is right for a *pace* entered per 400 m.
    ///   A **counted lap** on an outer lane covers more than that (see
    ///   `RaceConditions.metersPerCountedLap`), and passing its real distance
    ///   is what keeps the pace shown next to a lap split equal to the pace
    ///   that runner was entered with.
    static func pacePerKilometre(
        lapSeconds: Double,
        metersPerLap: Double = Double(RaceRules.lapMeters)
    ) -> String {
        guard lapSeconds.isFinite, lapSeconds > 0 else { return pacePlaceholder }

        let (minutes, seconds) = paceComponents(lapSeconds: lapSeconds, metersPerLap: metersPerLap)
        return String(format: "%d:%02d/km", minutes, seconds)
    }

    /// Spoken form for VoiceOver — "5 minutes 25 seconds per kilometre" rather
    /// than the raw glyphs, which would otherwise be read as a time of day.
    static func pacePerKilometreAccessibilityLabel(
        lapSeconds: Double,
        metersPerLap: Double = Double(RaceRules.lapMeters)
    ) -> String {
        guard lapSeconds.isFinite, lapSeconds > 0 else { return "Pace unavailable" }

        let (minutes, seconds) = paceComponents(lapSeconds: lapSeconds, metersPerLap: metersPerLap)
        let minutePart = "\(minutes) minute\(minutes == 1 ? "" : "s")"
        guard seconds > 0 else { return "\(minutePart) per kilometre" }
        return "\(minutePart) \(seconds) second\(seconds == 1 ? "" : "s") per kilometre"
    }

    /// Whole minutes and seconds per kilometre, rounded to the nearest second.
    /// Rounding is applied to the total before splitting so a value like 59.6 s
    /// per km becomes 1:00, never 0:60.
    private static func paceComponents(
        lapSeconds: Double,
        metersPerLap: Double
    ) -> (minutes: Int, seconds: Int) {
        let metres = metersPerLap > 0 ? metersPerLap : Double(RaceRules.lapMeters)
        let totalSeconds = Int((lapSeconds * (1000 / metres)).rounded())
        return (totalSeconds / 60, totalSeconds % 60)
    }
}
