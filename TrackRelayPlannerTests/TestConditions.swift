import Foundation
@testable import TrackRelayPlanner

extension RaceConditions {
    /// Conditions for tests that are checking **engine mechanics** — the clock
    /// cutoff, exchange costs, alternation, optimizer bounds — rather than
    /// physiology.
    ///
    /// Pinned to a nominal 400 m lap and no stoppage so the arithmetic in those
    /// tests stays hand-checkable. The shipped default is an outer-lane 428 m
    /// (see `Physiology.defaultMetersPerCountedLap`); tests that care about that
    /// conversion should say so explicitly rather than inherit it here.
    static func test(penalty: Double = 0) -> RaceConditions {
        RaceConditions(
            exchange: ExchangeCost(handoffSeconds: penalty),
            metersPerCountedLap: Physiology.nominalLapMeters
        )
    }
}
