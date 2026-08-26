import Foundation

/// Turns a lap sequence into a fuelling schedule.
///
/// The relay structure hands this to the app for free: every lap the
/// non-fuelled runner takes is a ~4:20 window where the other runner is
/// stationary and not breathing hard — a near-ideal feeding slot that no
/// generic running app can know exists, because it doesn't know the race is
/// a relay.
enum FuelScheduling {
    static func schedule(
        legs: [LapLeg],
        runnerA: Runner,
        runnerB: Runner,
        conditions: RaceConditions,
        fuelPlan: FuelPlan
    ) -> [FuelPoint] {
        // Only one runner is expected to carry a durability curve in this
        // app — the walking partner isn't endurance-limited and has nothing
        // to fuel against in this model. If neither or both runners have a
        // curve, there's no well-defined "whose schedule is this," so skip it
        // rather than guessing.
        let fuelledID: UUID
        switch (runnerA.durabilityCurve, runnerB.durabilityCurve) {
        case (.some, .none): fuelledID = runnerA.id
        case (.none, .some): fuelledID = runnerB.id
        default: return []
        }

        guard fuelPlan.carbsPerHourGrams > 0 || fuelPlan.fluidMlPerHour > 0 else { return [] }
        guard legs.count >= 2 else { return [] }

        // A candidate is the fuelled runner's last lap immediately before a
        // handoff into a feed window. The race's very first lap can't have
        // one — there's no completed lap yet to attach a prompt to.
        var candidates: [Int] = []
        for i in 1..<legs.count {
            if legs[i - 1].runnerID == fuelledID && legs[i].runnerID != fuelledID {
                candidates.append(legs[i - 1].lapNumber)
            }
        }
        guard !candidates.isEmpty else { return [] }

        let spacing = max(1, fuelPlan.feedEveryNHandoffs)
        let selected = stride(from: 0, to: candidates.count, by: spacing).map { candidates[$0] }
        guard !selected.isEmpty else { return [] }

        // The dose is derived, not assumed: whatever spacing is chosen, the
        // total across every selected point still sums to the target rate
        // over however much of the race is actually raceable.
        let hours = conditions.availableSeconds / 3600
        let perPointCarbs = (fuelPlan.carbsPerHourGrams * hours) / Double(selected.count)
        let perPointFluid = (fuelPlan.fluidMlPerHour * hours) / Double(selected.count)

        return selected.map { lapNumber in
            FuelPoint(
                id: UUID(),
                afterLapNumber: lapNumber,
                targetCarbsGrams: perPointCarbs,
                targetFluidMl: perPointFluid
            )
        }
    }
}
