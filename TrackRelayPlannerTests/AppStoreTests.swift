import XCTest
@testable import TrackRelayPlanner

final class AppStoreTests: XCTestCase {
    // Regression: a fresh store used to default to the naive greedy
    // strategy, which with mismatched paces never hands off at all —
    // producing a plan where one runner does 100% of the laps. The store
    // should open with the brute-force result instead, which actually
    // involves both runners.
    @MainActor
    func testFreshStoreBuildsAPlanInvolvingBothRunners() {
        let store = AppStore()

        guard let plan = store.plan else {
            return XCTFail("Expected a plan to be built on init")
        }

        let lapsForA = plan.legs.filter { $0.runnerID == plan.runnerA.id }.count
        let lapsForB = plan.legs.filter { $0.runnerID == plan.runnerB.id }.count

        XCTAssertGreaterThan(lapsForA, 0)
        XCTAssertGreaterThan(lapsForB, 0)
    }
}
