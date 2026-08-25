import XCTest
@testable import TrackRelayPlanner

final class SoloBaselineTests: XCTestCase {
    func testReferenceValues() {
        XCTAssertEqual(SoloBaseline.laps, 63)
        XCTAssertEqual(SoloBaseline.distanceKilometers, 25.2, accuracy: 0.001)
    }

    func testDeltaAboveBaseline() {
        XCTAssertEqual(SoloBaseline.delta(totalLaps: 67), 4)
    }

    func testDeltaBelowBaseline() {
        XCTAssertEqual(SoloBaseline.delta(totalLaps: 50), -13)
    }

    func testDeltaAtBaseline() {
        XCTAssertEqual(SoloBaseline.delta(totalLaps: 63), 0)
    }
}
