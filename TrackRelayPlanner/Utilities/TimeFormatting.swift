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
}
