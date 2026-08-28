import XCTest
@testable import TrackRelayPlanner

final class PacePrognosisTests: XCTestCase {
    /// The reference athlete's own results, in running metres and running
    /// seconds. The 10 K is where his physiology and his performance still
    /// agree; the 2025 solo is where they don't.
    private let tenK = RaceAnchor(
        label: "10 K PB", distanceMeters: 10_000, runningSeconds: 44 * 60 + 54
    )
    private let marathon = RaceAnchor(
        label: "Marathon PB", distanceMeters: 42_195, runningSeconds: 4 * 3600 + 12 * 60 + 33
    )
    private var solo2025: RaceAnchor { .solo2025 }

    /// 55 of 60 laps is what the shipped 10:1 rotation gives runner A.
    private var shippedTargetMeters: Double { 55 * Physiology.defaultMetersPerCountedLap }

    private func calibrated() -> DurabilityExponent {
        guard let fitted = DurabilityExponent.fitted(from: [tenK, solo2025]) else {
            XCTFail("two anchors at different distances must fit")
            return .standard
        }
        return fitted
    }

    // MARK: - Units

    /// The unit trap this feature had to avoid. 10,000 s over 63 counted laps
    /// is 158.7 s, but that is per 428 m *and* includes 329 s of standing
    /// around. Treating it as a per-400 m running pace would overstate the
    /// durability deficit by roughly 10 percentage points.
    func testSoloAnchorIsRunningPacePer400mNotElapsedPerCountedLap() {
        XCTAssertEqual(solo2025.secondsPer400m, 143.5, accuracy: 0.5)
        XCTAssertEqual(solo2025.runningSeconds, 9671, accuracy: 0.5)
        XCTAssertNotEqual(solo2025.secondsPer400m, 10_000.0 / 63, accuracy: 5)
    }

    // MARK: - The exponent

    /// The evidence that the deficit is duration-dependent rather than a level
    /// effect: two independent pairs both land far above the textbook 1.06.
    func testPersonalExponentIsFarSteeperThanTextbook() {
        let fromRelay = DurabilityExponent.fit(shorter: tenK, longer: solo2025)
        let fromMarathon = DurabilityExponent.fit(shorter: tenK, longer: marathon)

        XCTAssertEqual(try XCTUnwrap(fromRelay), 1.289, accuracy: 0.02)
        XCTAssertEqual(try XCTUnwrap(fromMarathon), 1.200, accuracy: 0.02)
        XCTAssertGreaterThan(try XCTUnwrap(fromRelay), DurabilityExponent.standardValue)
        XCTAssertGreaterThan(try XCTUnwrap(fromMarathon), DurabilityExponent.standardValue)
    }

    func testTwoAnchorsAtTheSameDistanceCannotFitASlope() {
        let a = RaceAnchor(label: "a", distanceMeters: 10_000, runningSeconds: 2700)
        let b = RaceAnchor(label: "b", distanceMeters: 10_100, runningSeconds: 2730)
        XCTAssertNil(DurabilityExponent.fit(shorter: a, longer: b))
    }

    /// Least squares must reduce to the exact pairwise slope for two points,
    /// so adding the third-anchor machinery didn't move the shipped fit.
    func testTwoAnchorsFitExactlyTheLineThroughThem() throws {
        let fitted = try XCTUnwrap(DurabilityExponent.fitted(from: [tenK, solo2025]))
        let pairwise = try XCTUnwrap(DurabilityExponent.fit(shorter: tenK, longer: solo2025))
        XCTAssertEqual(fitted.value, pairwise, accuracy: 1e-9)
    }

    /// **Regression.** `fitted` originally averaged pairwise slopes, which
    /// inverts the answer once a third anchor lands near an existing one: the
    /// near-degenerate pair produces a wild slope that dominates the mean, and
    /// a demonstrably *slower* race came out as a *flatter* fade rate. Least
    /// squares weights by leverage in log-distance instead.
    func testASlowerThirdResultSteepensTheFitRatherThanFlatteningIt() throws {
        let baseline = try XCTUnwrap(DurabilityExponent.fitted(from: [tenK, solo2025]))

        // Same event distance as 2025, but meaningfully slower.
        let slower = RaceAnchor(
            label: "a slower year",
            distanceMeters: solo2025.distanceMeters * 0.85,
            runningSeconds: solo2025.runningSeconds * 0.95
        )
        let refitted = try XCTUnwrap(DurabilityExponent.fitted(from: [tenK, solo2025, slower]))

        XCTAssertGreaterThan(
            refitted.value, baseline.value,
            "a slower result at a shorter distance means more fade, not less"
        )
        XCTAssertEqual(refitted.fittedFromAnchorCount, 3)
    }

    func testAnchorsAllAtOneDistanceCannotFitASlope() {
        let a = RaceAnchor(label: "a", distanceMeters: 10_000, runningSeconds: 2_700)
        let b = RaceAnchor(label: "b", distanceMeters: 10_000, runningSeconds: 2_800)
        XCTAssertNil(DurabilityExponent.fitted(from: [a, b]))
    }

    func testASingleAnchorCannotCalibrate() {
        XCTAssertNil(DurabilityExponent.fitted(from: [solo2025]))
        XCTAssertFalse(DurabilityExponent.standard.isCalibrated)
    }

    // MARK: - Acceptance

    /// **The acceptance criterion for the whole feature.** Fed the real
    /// physiological values and the real 2025 result, the corrected prognosis
    /// has to land near 2:16–2:22 per lap — not the 2:10 that a naive
    /// percentage-of-CP calculation produces, which is a pace this athlete has
    /// never sustained over this event.
    func testCalibratedPrognosisLandsInTheDemonstratedRangeNotTheNaiveOne() throws {
        let prognosis = try XCTUnwrap(
            PacePrognosisEngine.prognosis(
                profile: .reference,
                exponent: calibrated(),
                anchors: [tenK, solo2025],
                targetRunningMeters: shippedTargetMeters
            )
        )

        XCTAssertGreaterThanOrEqual(prognosis.fastestSecondsPer400m, 136, "faster than 2:16")
        XCTAssertLessThanOrEqual(prognosis.slowestSecondsPer400m, 142, "slower than 2:22")
        XCTAssertTrue(prognosis.isCalibrated)
    }

    /// The foil, kept in the output so the correction's purpose is visible:
    /// a naive % of CP says 2:10.
    func testNaivePercentOfCPReproducesTheOptimisticNumberThisFeatureCorrects() throws {
        let prognosis = try XCTUnwrap(
            PacePrognosisEngine.prognosis(
                profile: .reference,
                exponent: calibrated(),
                anchors: [tenK, solo2025],
                targetRunningMeters: shippedTargetMeters
            )
        )
        let naive = try XCTUnwrap(prognosis.naivePercentOfCPSecondsPer400m)

        XCTAssertEqual(naive, 130, accuracy: 2, "a naive %CP calculator says ~2:10")
        XCTAssertGreaterThan(
            prognosis.midpointSecondsPer400m, naive,
            "the corrected prognosis must be slower than the naive one"
        )
    }

    /// Uncalibrated must be optimistic *and* say so. The flag is the point:
    /// an uncalibrated estimate is precisely the failure mode this feature
    /// exists to prevent, so it must never present as trustworthy.
    func testUncalibratedIsOptimisticAndFlagged() throws {
        let uncalibrated = try XCTUnwrap(
            PacePrognosisEngine.prognosis(
                profile: .reference,
                exponent: .standard,
                anchors: [tenK, solo2025],
                targetRunningMeters: shippedTargetMeters
            )
        )
        let corrected = try XCTUnwrap(
            PacePrognosisEngine.prognosis(
                profile: .reference,
                exponent: calibrated(),
                anchors: [tenK, solo2025],
                targetRunningMeters: shippedTargetMeters
            )
        )

        XCTAssertFalse(uncalibrated.isCalibrated)
        XCTAssertEqual(uncalibrated.confidence, .uncalibrated)
        XCTAssertLessThan(
            uncalibrated.midpointSecondsPer400m, corrected.midpointSecondsPer400m,
            "textbook fade rate must read faster than this athlete's fitted one"
        )
    }

    // MARK: - Strategy dependence

    /// The prognosis is a function of the strategy: run more of the race and
    /// the sustainable pace drops. This is what a scalar correction could not
    /// express, and the reason the model uses an exponent.
    func testMoreRunningMeansASlowerSuggestedPace() throws {
        let exponent = calibrated()
        func pace(laps: Int) throws -> Double {
            try XCTUnwrap(
                PacePrognosisEngine.prognosis(
                    profile: .reference, exponent: exponent, anchors: [tenK, solo2025],
                    targetRunningMeters: Double(laps) * Physiology.defaultMetersPerCountedLap
                )
            ).midpointSecondsPer400m
        }

        let short = try pace(laps: 30)
        let shipped = try pace(laps: 55)
        let long = try pace(laps: 63)

        XCTAssertLessThan(short, shipped)
        XCTAssertLessThan(shipped, long)
    }

    /// A textbook exponent still slows with distance — just far less than this
    /// athlete actually does. Pins that the two are distinguishable.
    func testTheFittedExponentFadesFasterThanTextbookAcrossTheSameRange() throws {
        func spread(_ exponent: DurabilityExponent) throws -> Double {
            func pace(laps: Int) throws -> Double {
                try XCTUnwrap(
                    PacePrognosisEngine.prognosis(
                        profile: .reference, exponent: exponent, anchors: [tenK, solo2025],
                        targetRunningMeters: Double(laps) * Physiology.defaultMetersPerCountedLap
                    )
                ).midpointSecondsPer400m
            }
            return try pace(laps: 63) - pace(laps: 30)
        }

        XCTAssertGreaterThan(try spread(calibrated()), try spread(.standard))
    }

    // MARK: - Degrading, not crashing

    func testAnEmptyProfileWithNoAnchorsProducesNothing() {
        XCTAssertNil(
            PacePrognosisEngine.prognosis(
                profile: .empty, exponent: .standard, targetRunningMeters: 20_000
            )
        )
    }

    func testZeroTargetDistanceProducesNothing() {
        XCTAssertNil(
            PacePrognosisEngine.prognosis(
                profile: .reference, exponent: .standard, targetRunningMeters: 0
            )
        )
    }

    /// VO₂max alone still answers, but it is the weakest input extrapolated
    /// from a six-minute anchor to a two-hour target — it must not present as
    /// confident, and the extrapolation factor has to make that visible.
    func testVO2maxAloneAnswersButIsWeakAndHeavilyExtrapolated() throws {
        let profile = AthleteProfile(vo2max: 52)
        let prognosis = try XCTUnwrap(
            PacePrognosisEngine.prognosis(
                profile: profile, exponent: .standard, targetRunningMeters: shippedTargetMeters
            )
        )

        XCTAssertEqual(prognosis.sources.map(\.kind), [.vo2max])
        XCTAssertEqual(prognosis.confidence, .uncalibrated)
        XCTAssertGreaterThan(try XCTUnwrap(prognosis.sources.first).extrapolationFactor, 10)
        XCTAssertNil(prognosis.percentOfCriticalPower)
        XCTAssertNil(prognosis.heartRateBand)
    }

    func testMissingBodyMassFallsBackRatherThanFailing() throws {
        var profile = AthleteProfile.reference
        profile.bodyMassKg = nil
        XCTAssertNotNil(
            PacePrognosisEngine.prognosis(
                profile: profile, exponent: calibrated(), anchors: [tenK, solo2025],
                targetRunningMeters: shippedTargetMeters
            )
        )
    }

    // MARK: - Reported detail

    func testSourcesAreRankedWithDemonstratedResultsFirstAndVO2maxLast() throws {
        var profile = AthleteProfile.reference
        profile.vo2max = 52
        let prognosis = try XCTUnwrap(
            PacePrognosisEngine.prognosis(
                profile: profile, exponent: calibrated(), anchors: [tenK, solo2025],
                targetRunningMeters: shippedTargetMeters
            )
        )

        XCTAssertEqual(prognosis.sources.first?.kind, .raceResult)
        XCTAssertEqual(prognosis.sources.last?.kind, .vo2max)
    }

    func testHeartRateBandIsAnchoredToLTHRAndBracketsTheDemonstratedRaceAverage() throws {
        let prognosis = try XCTUnwrap(
            PacePrognosisEngine.prognosis(
                profile: .reference, exponent: calibrated(), anchors: [tenK, solo2025],
                targetRunningMeters: shippedTargetMeters
            )
        )
        let band = try XCTUnwrap(prognosis.heartRateBand)

        // The 2025 race averaged 156 bpm against an LTHR of 170.
        XCTAssertTrue(band.contains(156), "band \(band) should contain the demonstrated average")
        XCTAssertLessThan(band.upperBound, 170, "a whole-race band must sit below LTHR")
    }

    func testImpliedPowerIsReportedAsAFractionOfCriticalPower() throws {
        let prognosis = try XCTUnwrap(
            PacePrognosisEngine.prognosis(
                profile: .reference, exponent: calibrated(), anchors: [tenK, solo2025],
                targetRunningMeters: shippedTargetMeters
            )
        )
        let percent = try XCTUnwrap(prognosis.percentOfCriticalPower)

        // The 2025 race ran at 68% of CP on elapsed average; a corrected
        // prognosis for a shorter, rested workload should sit modestly above.
        XCTAssertGreaterThan(percent, 65)
        XCTAssertLessThan(percent, 85)
    }

    /// A real conflict between the two strong inputs is diagnostic and must be
    /// surfaced rather than averaged into silence.
    func testMaterialDisagreementBetweenCPAndLTPaceIsSurfaced() throws {
        var conflicted = AthleteProfile.reference
        conflicted.lactateThresholdSecondsPerKm = 4 * 60 + 10   // implausibly fast vs his CP

        let prognosis = try XCTUnwrap(
            PacePrognosisEngine.prognosis(
                profile: conflicted, exponent: calibrated(), anchors: [tenK, solo2025],
                targetRunningMeters: shippedTargetMeters
            )
        )

        XCTAssertTrue(prognosis.hasMaterialSourceDisagreement)
    }

    func testConsistentInputsDoNotReportDisagreement() throws {
        let prognosis = try XCTUnwrap(
            PacePrognosisEngine.prognosis(
                profile: .reference, exponent: calibrated(), anchors: [tenK, solo2025],
                targetRunningMeters: shippedTargetMeters
            )
        )
        XCTAssertFalse(prognosis.hasMaterialSourceDisagreement)
    }

    // MARK: - Presentation invariants

    /// A per-km pace formatter distinct from `lapSplit`, which renders
    /// "%.1f s". Running an LT pace through `lapSplit` printed "293.0 s/km"
    /// on the setup screen — right for a lap time, meaningless for a pace.
    func testSecondsPerKilometreFormatsAsMinutesAndSeconds() {
        XCTAssertEqual(TimeFormatting.pacePerKilometre(secondsPerKilometre: 293), "4:53/km")
        XCTAssertEqual(TimeFormatting.pacePerKilometre(secondsPerKilometre: 648), "10:48/km")
        XCTAssertEqual(TimeFormatting.pacePerKilometre(secondsPerKilometre: 0), TimeFormatting.pacePlaceholder)
        XCTAssertEqual(TimeFormatting.pacePerKilometre(secondsPerKilometre: -5), TimeFormatting.pacePlaceholder)
    }

    /// The UI prints the range as "fastest – slowest" in both lap seconds and
    /// per-km pace. A slower lap time is a *larger* per-km figure, so the two
    /// lines only agree if `fastest <= slowest` holds — it briefly rendered
    /// "5:53/km – 5:43/km", descending, against an ascending line above it.
    func testSuggestionRangeIsOrderedFastestFirst() throws {
        let runner = Runner(
            name: "You", baseLapSeconds: 138, kind: .runner,
            profile: .reference, anchors: [.reference10K, .solo2025]
        )
        let suggestion = try XCTUnwrap(
            PaceSuggestion.make(for: runner, targetRunningMeters: 55 * Physiology.defaultMetersPerCountedLap)
        )

        XCTAssertLessThanOrEqual(suggestion.fastestSecondsPer400m, suggestion.slowestSecondsPer400m)
        XCTAssertGreaterThanOrEqual(suggestion.suggestedSecondsPer400m, suggestion.fastestSecondsPer400m)
        XCTAssertLessThanOrEqual(suggestion.suggestedSecondsPer400m, suggestion.slowestSecondsPer400m)
    }
}
