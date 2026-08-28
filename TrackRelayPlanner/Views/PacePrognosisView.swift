import SwiftUI

/// Optional pace suggestion for one team member.
///
/// **This screen suggests and never decides.** `baseLapSeconds` stays whatever
/// the person typed until they press "Use this pace" — nothing here writes to
/// it, and nothing prevents them entering a lap time the model disagrees with.
///
/// The presentation is deliberately un-confident. Every number shown is a
/// modelled estimate resting on a fade rate fitted from a couple of races, and
/// the screen says so in plain language rather than showing a single figure
/// that invites being trusted over what the body reports at lap 40.
struct PacePrognosisView: View {
    @Bindable var store: AppStore
    let role: RunnerRole

    private var runner: Binding<Runner> {
        role == .you ? $store.runnerA : $store.runnerB
    }

    private var current: Runner { role == .you ? store.runnerA : store.runnerB }

    private var suggestion: PaceSuggestion? { store.paceSuggestion(for: current) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                kindCard
                switch current.kind {
                case .runner:
                    physiologyCard
                    fadeRateCard
                case .walker:
                    walkCard
                }
                resultsCard
                suggestionCard
            }
            .padding()
        }
        .background(Theme.sand.ignoresSafeArea())
        .navigationTitle("Pace prognosis")
    }

    // MARK: - Which model applies

    private var kindCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Which model applies")
                .font(Theme.display(.title3))
                .foregroundStyle(Theme.ink)

            Picker("Model", selection: runner.kind) {
                ForEach(RunnerKind.allCases) { kind in
                    Text(kind.label).tag(kind)
                }
            }
            .pickerStyle(.segmented)

            Text(current.kind == .walker
                 ? "Critical Power, LTHR and VO₂max aren't asked for — they describe a metabolic ceiling, and a walker is nowhere near hers. One known walk is the whole model."
                 : "Estimated from physiological ceilings, corrected by how much this athlete fades with duration.")
                .font(Theme.body(.caption))
                .foregroundStyle(Theme.driftwood)
        }
        .themedCard()
    }

    // MARK: - Runner inputs

    private var physiologyCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Physiology")
                .font(Theme.display(.title3))
                .foregroundStyle(Theme.ink)
            Text("All optional. Leave anything blank and the estimate leans on what's left, saying so.")
                .font(Theme.body(.caption))
                .foregroundStyle(Theme.driftwood)

            optionalStepper(
                label: "Critical Power",
                value: profileBinding(\.criticalPowerWatts),
                range: RaceRules.criticalPowerRange,
                step: RaceRules.criticalPowerStep,
                format: { "\(Int($0)) W" },
                defaultValue: 300,
                note: "Strongest input."
            )

            optionalStepper(
                label: "Body mass",
                value: profileBinding(\.bodyMassKg),
                range: RaceRules.bodyMassRange,
                step: RaceRules.bodyMassStep,
                format: { String(format: "%.1f kg", $0) },
                defaultValue: 75,
                note: "Used by the power↔pace conversion."
            )

            optionalStepper(
                label: "LT pace",
                value: profileBinding(\.lactateThresholdSecondsPerKm),
                range: RaceRules.lactateThresholdPaceRange,
                step: RaceRules.lactateThresholdPaceStep,
                format: { TimeFormatting.pacePerKilometre(secondsPerKilometre: $0) },
                defaultValue: 300,
                note: "Needs no conversion, so it's trusted above Critical Power."
            )

            optionalIntStepper(
                label: "LT heart rate",
                value: profileHRBinding(),
                range: RaceRules.lactateThresholdHRRange,
                format: { "\($0) bpm" },
                defaultValue: 170,
                note: "Anchors the suggested heart-rate band."
            )

            optionalStepper(
                label: "VO₂max",
                value: profileBinding(\.vo2max),
                range: RaceRules.vo2maxRange,
                step: RaceRules.vo2maxStep,
                format: { String(format: "%.1f", $0) },
                defaultValue: 50,
                note: "Weakest input — it governs 5–8 minute efforts, not a 2¾ hour one. Used only as a cross-check."
            )
        }
        .themedCard()
    }

    // MARK: - Fade rate

    private var fadeRateCard: some View {
        let exponent = current.effectiveDurabilityExponent
        return VStack(alignment: .leading, spacing: 12) {
            Text("Fade rate")
                .font(Theme.display(.title3))
                .foregroundStyle(Theme.ink)

            HStack(alignment: .firstTextBaseline) {
                Text("How fast pace decays with duration")
                    .font(Theme.body(.subheadline))
                    .foregroundStyle(Theme.inkSoft)
                Spacer(minLength: 8)
                Text(String(format: "%.3f", exponent.value))
                    .font(Theme.numeric(.title3, weight: .bold))
                    .foregroundStyle(role.deep)
            }

            Stepper(
                value: Binding(
                    get: { current.effectiveDurabilityExponent.value },
                    set: { newValue in
                        runner.wrappedValue.durabilityExponent = DurabilityExponent(
                            value: newValue,
                            fittedFromAnchorCount: current.effectiveDurabilityExponent.fittedFromAnchorCount
                        )
                    }
                ),
                in: RaceRules.durabilityExponentRange,
                step: RaceRules.durabilityExponentStep
            ) {
                Text("Adjust by hand")
                    .font(Theme.body(.footnote))
                    .foregroundStyle(Theme.inkSoft)
            }
            .tint(role.accent)

            Text("Textbook is 1.06. Higher means you lose more to duration than the textbook athlete — that's real information about how to pace, not a flaw.")
                .font(Theme.body(.caption))
                .foregroundStyle(Theme.driftwood)

            if exponent.isCalibrated {
                Label(
                    "Fitted from \(exponent.fittedFromAnchorCount) of your own results.",
                    systemImage: "checkmark.seal.fill"
                )
                .font(Theme.body(.footnote, weight: .semibold))
                .foregroundStyle(Theme.oceanDeep)
            } else {
                noticeBox(
                    "Not calibrated — this is the textbook rate, which is optimistic past two hours. Add a second result below to fit your own.",
                    systemImage: "exclamationmark.triangle.fill"
                )
            }

            if current.durabilityExponent != nil {
                Button("Refit from my results") {
                    runner.wrappedValue.durabilityExponent = nil
                }
                .font(Theme.body(.footnote, weight: .semibold))
                .foregroundStyle(Theme.oceanDeep)
            }
        }
        .themedCard()
    }

    // MARK: - Walker input

    private var walkCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Known walk")
                .font(Theme.display(.title3))
                .foregroundStyle(Theme.ink)
            // The range/flatness explanation deliberately lives only on the
            // suggestion card. Repeating it here printed the same sentence
            // twice on one screen.
            Text("Her pace comes from one demonstrated walk and nothing else — listed under Results below. Critical Power and the rest aren't part of this model.")
                .font(Theme.body(.caption))
                .foregroundStyle(Theme.driftwood)
        }
        .themedCard()
    }

    // MARK: - Results

    private var resultsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Results")
                .font(Theme.display(.title3))
                .foregroundStyle(Theme.ink)
            Text(current.kind == .walker
                 ? "A demonstrated walk. More results widen the range the estimate is measured over instead of extrapolated."
                 : "Two or more let the fade rate be fitted from you rather than assumed.")
                .font(Theme.body(.caption))
                .foregroundStyle(Theme.driftwood)

            if current.anchors.isEmpty {
                Text("None yet.")
                    .font(Theme.body(.footnote))
                    .foregroundStyle(Theme.driftwood)
            } else {
                ForEach(current.anchors) { anchor in
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(anchor.label)
                                .font(Theme.body(.subheadline, weight: .semibold))
                                .foregroundStyle(Theme.ink)
                            Text("\(TimeFormatting.distance(kilometers: anchor.distanceMeters / 1000)) in \(TimeFormatting.clock(anchor.runningSeconds))")
                                .font(Theme.body(.caption))
                                .foregroundStyle(Theme.driftwood)
                        }
                        Spacer(minLength: 8)
                        Text(TimeFormatting.lapSplit(anchor.secondsPer400m))
                            .font(Theme.numeric(.subheadline, weight: .bold))
                            .foregroundStyle(role.deep)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .themedCard()
    }

    // MARK: - The suggestion

    @ViewBuilder
    private var suggestionCard: some View {
        if let suggestion {
            VStack(alignment: .leading, spacing: 14) {
                Text("Suggested lap pace")
                    .font(Theme.display(.title3))
                    .foregroundStyle(Theme.ink)

                Text("\(TimeFormatting.lapSplit(suggestion.fastestSecondsPer400m)) – \(TimeFormatting.lapSplit(suggestion.slowestSecondsPer400m))")
                    .font(Theme.numeric(.title, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                // Fastest lap first in *both* lines. A slower lap time is a
                // larger per-km pace, so ordering this range by slowest-lap
                // first would render it descending ("5:53 – 5:43") while the
                // line above ascends — the same range read two ways.
                Text("\(TimeFormatting.pacePerKilometre(lapSeconds: suggestion.fastestSecondsPer400m)) – \(TimeFormatting.pacePerKilometre(lapSeconds: suggestion.slowestSecondsPer400m))")
                    .font(Theme.numeric(.subheadline))
                    .foregroundStyle(Theme.inkSoft)

                Text(confidenceSentence(for: suggestion))
                    .font(Theme.body(.footnote))
                    .foregroundStyle(Theme.driftwood)

                if case .runner(let prognosis) = suggestion {
                    runnerDetail(prognosis)
                }

                Divider()

                Button {
                    runner.wrappedValue.baseLapSeconds =
                        (suggestion.suggestedSecondsPer400m * 10).rounded() / 10
                    store.buildPlan()
                    store.save()
                } label: {
                    Text("Use \(TimeFormatting.lapSplit(suggestion.suggestedSecondsPer400m)) as the lap time")
                        .font(Theme.body(.body, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(role.mid, in: RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous))
                }
                .buttonStyle(.plain)

                Text("Nothing is applied until you tap that. You can always type a different lap time.")
                    .font(Theme.body(.caption))
                    .foregroundStyle(Theme.driftwood)
            }
            .themedCard()
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text("No estimate yet")
                    .font(Theme.display(.title3))
                    .foregroundStyle(Theme.ink)
                Text(current.kind == .walker
                     ? "Add a known walk result and an estimate will appear."
                     : "Add Critical Power, LT pace or VO₂max — or a race result — and an estimate will appear.")
                    .font(Theme.body(.footnote))
                    .foregroundStyle(Theme.inkSoft)
            }
            .themedCard()
        }
    }

    @ViewBuilder
    private func runnerDetail(_ prognosis: PacePrognosis) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let watts = prognosis.impliedWatts {
                detailRow(
                    "Implied power",
                    prognosis.percentOfCriticalPower.map {
                        "\(Int(watts)) W · \(Int($0))% of CP"
                    } ?? "\(Int(watts)) W"
                )
            }
            if let band = prognosis.heartRateBand {
                detailRow("Heart-rate band", "\(band.lowerBound)–\(band.upperBound) bpm")
            }

            if !prognosis.sources.isEmpty {
                Text("What drove this")
                    .font(Theme.body(.caption, weight: .bold))
                    .foregroundStyle(Theme.inkSoft)
                    .textCase(.uppercase)
                ForEach(prognosis.sources) { source in
                    HStack(alignment: .firstTextBaseline) {
                        Text(source.kind.label)
                            .font(Theme.body(.footnote))
                            .foregroundStyle(Theme.inkSoft)
                        Spacer(minLength: 8)
                        Text(TimeFormatting.lapSplit(source.secondsPer400m))
                            .font(Theme.numeric(.footnote, weight: .semibold))
                            .foregroundStyle(Theme.ink)
                    }
                }
            }

            if prognosis.hasMaterialSourceDisagreement {
                noticeBox(
                    "Critical Power and LT pace disagree materially here. That conflict is worth understanding rather than averaging away — one of the two inputs is probably stale.",
                    systemImage: "questionmark.circle.fill"
                )
            }

            if let naive = prognosis.naivePercentOfCPSecondsPer400m {
                noticeBox(
                    "A naive % of Critical Power would say \(TimeFormatting.lapSplit(naive)). That's the pace this correction exists to talk you out of.",
                    systemImage: "hand.raised.fill"
                )
            }
        }
    }

    private func confidenceSentence(for suggestion: PaceSuggestion) -> String {
        switch suggestion {
        case .runner(let prognosis):
            let basis = prognosis.exponent.isCalibrated
                ? "fade rate fitted from \(prognosis.exponent.fittedFromAnchorCount) of your results"
                : "uncalibrated — textbook fade rate, optimistic past two hours"
            return "Over \(TimeFormatting.distance(kilometers: prognosis.targetRunningMeters / 1000)) of running at this rotation · \(basis) · \(prognosis.confidence.label)."
        case .walker(let walk):
            return "\(walk.explanation) · \(walk.confidence.label)."
        }
    }

    // MARK: - Small pieces

    private func detailRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .font(Theme.body(.subheadline))
                .foregroundStyle(Theme.inkSoft)
            Spacer(minLength: 8)
            Text(value)
                .font(Theme.numeric(.subheadline, weight: .bold))
                .foregroundStyle(role.deep)
        }
    }

    private func noticeBox(_ text: String, systemImage: String) -> some View {
        Label(text, systemImage: systemImage)
            .font(Theme.body(.footnote, weight: .semibold))
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Theme.sun.opacity(0.25), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    /// An optional numeric input: a toggle to include it at all, then a stepper.
    /// "Off" means *absent*, not zero — the engine treats a missing input as
    /// missing and says the estimate is weaker for it, rather than inventing a
    /// value.
    @ViewBuilder
    private func optionalStepper(
        label: String,
        value: Binding<Double?>,
        range: ClosedRange<Double>,
        step: Double,
        format: @escaping (Double) -> String,
        defaultValue: Double,
        note: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: Binding(
                get: { value.wrappedValue != nil },
                set: { value.wrappedValue = $0 ? defaultValue : nil }
            )) {
                Text(label)
                    .font(Theme.body(.subheadline))
                    .foregroundStyle(Theme.inkSoft)
            }
            .tint(role.accent)

            // The value is the stepper's own label rather than a separate row:
            // a stepper labelled `EmptyView` renders as a pair of -/+ buttons
            // floating against nothing, which reads as broken.
            if let v = value.wrappedValue {
                Stepper(
                    value: Binding(get: { v }, set: { value.wrappedValue = $0 }),
                    in: range,
                    step: step
                ) {
                    Text(format(v))
                        .font(Theme.numeric(.subheadline, weight: .bold))
                        .foregroundStyle(role.deep)
                }
                .tint(role.accent)
            }

            Text(note)
                .font(Theme.body(.caption))
                .foregroundStyle(Theme.driftwood)
        }
    }

    @ViewBuilder
    private func optionalIntStepper(
        label: String,
        value: Binding<Int?>,
        range: ClosedRange<Int>,
        format: @escaping (Int) -> String,
        defaultValue: Int,
        note: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: Binding(
                get: { value.wrappedValue != nil },
                set: { value.wrappedValue = $0 ? defaultValue : nil }
            )) {
                Text(label)
                    .font(Theme.body(.subheadline))
                    .foregroundStyle(Theme.inkSoft)
            }
            .tint(role.accent)

            if let v = value.wrappedValue {
                Stepper(
                    value: Binding(get: { v }, set: { value.wrappedValue = $0 }),
                    in: range
                ) {
                    Text(format(v))
                        .font(Theme.numeric(.subheadline, weight: .bold))
                        .foregroundStyle(role.deep)
                }
                .tint(role.accent)
            }

            Text(note)
                .font(Theme.body(.caption))
                .foregroundStyle(Theme.driftwood)
        }
    }

    private func profileBinding(_ keyPath: WritableKeyPath<AthleteProfile, Double?>) -> Binding<Double?> {
        Binding(
            get: { current.profile?[keyPath: keyPath] },
            set: { newValue in
                var profile = runner.wrappedValue.profile ?? AthleteProfile()
                profile[keyPath: keyPath] = newValue
                runner.wrappedValue.profile = profile
            }
        )
    }

    private func profileHRBinding() -> Binding<Int?> {
        Binding(
            get: { current.profile?.lactateThresholdHR },
            set: { newValue in
                var profile = runner.wrappedValue.profile ?? AthleteProfile()
                profile.lactateThresholdHR = newValue
                runner.wrappedValue.profile = profile
            }
        )
    }
}
