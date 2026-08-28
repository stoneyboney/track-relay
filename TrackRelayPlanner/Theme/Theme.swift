import SwiftUI

/// Lilo & Stitch–inspired palette and type scale, backed by the asset
/// catalog so every screen pulls from the same semantic tokens instead of
/// scattering raw hex values through views.
///
/// Locked to light mode: the app calls `.preferredColorScheme(.light)` at
/// the root (see `TrackRelayPlannerApp`) and none of these color sets
/// define a dark-mode override, so the palette below is what renders
/// regardless of the system appearance setting.
enum Theme {
    // MARK: Surfaces

    static let sand = Color("Sand")
    static let paper = Color("Paper")

    // MARK: Text

    static let ink = Color("Ink")
    static let inkSoft = Color("InkSoft")
    static let driftwood = Color("Driftwood")

    // MARK: Ocean — you

    static let ocean = Color("Ocean")
    static let oceanMid = Color("OceanMid")
    static let oceanDeep = Color("OceanDeep")
    static let oceanSoft = Color("OceanSoft")

    // MARK: Hibiscus — your wife

    static let hibiscus = Color("Hibiscus")
    static let hibiscusMid = Color("HibiscusMid")
    static let hibiscusDeep = Color("HibiscusDeep")
    static let hibiscusSoft = Color("HibiscusSoft")

    // MARK: Status

    static let palm = Color("Palm")
    static let sun = Color("Sun")
    static let clay = Color("Clay")

    /// Corner radius used for card-style surfaces throughout the app.
    static let cardCornerRadius: CGFloat = 24
}

/// Which runner a piece of UI represents. Keeps "ocean = you, hibiscus =
/// wife" consistent everywhere instead of re-deriving it ad hoc from IDs.
enum RunnerRole: Identifiable {
    /// `Identifiable` so a role can drive a `.sheet(item:)` presentation.
    var id: Self { self }

    case you
    case wife

    /// Full-saturation accent — safe for icons, borders, small dots. Never
    /// put white or ink text directly on this fill; use `mid` instead.
    var accent: Color {
        switch self {
        case .you: Theme.ocean
        case .wife: Theme.hibiscus
        }
    }

    /// The fill to use behind `ink`-colored text or icons. White text on
    /// `accent` reads poorly — this mid tone keeps dark text legible.
    var mid: Color {
        switch self {
        case .you: Theme.oceanMid
        case .wife: Theme.hibiscusMid
        }
    }

    /// High-contrast text tone for use on `soft` or `paper` backgrounds.
    var deep: Color {
        switch self {
        case .you: Theme.oceanDeep
        case .wife: Theme.hibiscusDeep
        }
    }

    /// Faint tinted surface for badges, stat tiles, and callouts.
    var soft: Color {
        switch self {
        case .you: Theme.oceanSoft
        case .wife: Theme.hibiscusSoft
        }
    }

    var label: String {
        switch self {
        case .you: "You"
        case .wife: "Wife"
        }
    }
}

extension RelayPlan {
    /// Ocean for runner A ("you"), hibiscus for runner B ("wife") — the
    /// fixed mapping every themed view should use instead of picking
    /// colors from raw runner IDs.
    func role(for runnerID: UUID) -> RunnerRole {
        runnerID == runnerA.id ? .you : .wife
    }
}

extension AppStore {
    func role(for runnerID: UUID) -> RunnerRole {
        runnerID == runnerA.id ? .you : .wife
    }
}

// MARK: - Typography

extension Theme {
    /// Fraunces stand-in: New York, the system serif, via `design: .serif`.
    static func display(_ style: Font.TextStyle, weight: Font.Weight = .bold) -> Font {
        .system(style, design: .serif).weight(weight)
    }

    static func displayItalic(_ style: Font.TextStyle, weight: Font.Weight = .medium) -> Font {
        .system(style, design: .serif).weight(weight).italic()
    }

    /// Nunito stand-in: SF Pro Rounded, via `design: .rounded`.
    static func body(_ style: Font.TextStyle = .body, weight: Font.Weight = .regular) -> Font {
        .system(style, design: .rounded).weight(weight)
    }

    /// JetBrains Mono stand-in: SF Mono, via `design: .monospaced`, for
    /// paces, splits, clocks, and lap counts.
    static func numeric(_ style: Font.TextStyle = .body, weight: Font.Weight = .semibold) -> Font {
        .system(style, design: .monospaced).weight(weight)
    }
}

// MARK: - Card surface

extension View {
    /// Rounded, softly shadowed card on `Theme.paper`, matching the
    /// reference design's `.soft-card` treatment.
    func themedCard(padding: CGFloat = 16) -> some View {
        self
            .padding(padding)
            .background(Theme.paper, in: RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous))
            .shadow(color: Theme.ink.opacity(0.06), radius: 12, x: 0, y: 4)
    }
}
