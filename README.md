# Track Relay Planner

iOS, iPadOS, and macOS app for planning and running a **2-person track relay**: **10,000 seconds** on a **400 m** track. Runners exchange on the **back straight** after full laps. **Partial laps do not count.**

## Features

- **Team setup** — paces (with the equivalent `MM:SS/km` shown alongside), within-stint fatigue, exchange penalty, lap distance/lane, a consecutive-lap cap, starting runner, and carbohydrate/fluid targets
- **Optional pace prognosis** — suggest a lap pace from Critical Power, LT pace, or VO₂max, corrected for how much *this* athlete fades with duration rather than trusting a textbook rate; a separate model for a walking teammate; and a post-race prompt to refit the correction from what actually happened — see [Pace prognosis](#pace-prognosis)
- **Strategy lab** — alternate every lap, fixed blocks, or "Fastest overall" (a greedy pattern); **Find best strategy** brute-forces block sizes for the actual best plan; a stint-length sensitivity chart shows how total laps change as your stint length varies
- **Solo baseline** — every projection shows a "+N vs solo" delta against a stored reference result (63 laps, 2025-08-30)
- **Race plan** — full lap-by-lap timeline with projected splits, and which exchanges are fuel points
- **Race day** — huge glanceable current-runner/lap display, an ahead/behind-plan indicator, a **live projection** re-forecast from your actual splits, a one-tap fuel prompt at scheduled exchanges, a full-width banner when a lap won't fit in the time left, a hold-to-confirm end-race control (so a mistap can't end the race), and the screen stays awake while the race is running
- **Crash-safe race** — an in-progress race survives an app kill; setup survives between launches
- **Native on macOS too** — one codebase, a real Mac app: a sidebar in place of the phone's nav cards, Team setup as a proper ⌘,-Settings window, and printing/exporting the race plan as a PDF via the system print panel — see [macOS](#macos)
- **A real iPad experience** — the same sidebar macOS gets, adapted to iPad's regular-width size class, with orientation unlocked (iPhone stays portrait-locked) — see [iPad](#ipad)

## The fatigue model

Lap time is the sum of two additive terms on top of a fresh pace, then one conversion from pace to counted-lap distance:

- **Cumulative durability decay** — a function of that runner's *own accumulated running seconds across the whole race*. Does not reset at a handoff. Standing at the exchange doesn't deplete you, so a relay runner reaches any given point on the curve later in race time than a solo runner does; that is the mechanism that makes a relay worth running at all.
- **Stint-length recovery** — a function of how long the *current* stint is planned to run, separate from total elapsed time. A short stint is a little faster than a long one even at the very start of the race, before any cumulative fatigue has had a chance to accrue — the same reason a mile PR beats marathon pace even fully rested for both. Expressed as a credit against the runner's own base pace that vanishes as the stint gets long, so a runner planning one enormous stint (the solo case) is priced identically to a model without this term at all — provably, not just approximately; see `StintRecoveryCurveTests`.
- **Within-stint fatigue** — accumulation inside the current block, cleared when the runner comes off the track. Small. Its 0.3 s/lap default is a placeholder: there is no relay-stint data to fit it from, only a solo race with no handoffs in it.

A runner can also carry **no curve at all** for either mechanism (`durabilityCurve: nil`, `stintRecovery: nil`). That's a modelling statement, not a missing value — it says this runner's limiter isn't endurance or isn't rest-frequency-sensitive, which is correct for a partner walking ~4 km across the whole race against a recent 5 k walk in 54:00.

**Stint-length recovery is honestly small, not the whole fix for long-stint rotations.** Calibrated against the shipped pace, it moves the optimizer's pick from a 30-lap block to a 20-lap one at the same total — a re-ranking among long stints, not an argument against them. A 30-lap stint is still, on its own economics, nearly as good as a 6-lap one: the fixed handoff cost and the much slower partner both make long blocks efficient in a way a few seconds of stint credit can't outweigh. The [consecutive-lap cap](#how-find-best-strategy-searches) is what actually keeps the recommended rotation runnable.

Every physiological and course parameter lives in `Models/Physiology.swift` with its provenance in a comment, because these are expected to be refitted after each running of the event.

## Does the model match reality?

The simulator is checked against a race that actually happened: **63 officially completed laps solo in 10,000 s on 2025-08-30** (Runalyze activity 146098674 / Strava 15640466803). Fitting the curve to the raw distance stream rather than to quoted split paces turned up three things worth recording, because each one contradicts the obvious reading of the data.

**A counted lap took 428 m, not 400 m.** The file records 26,964.6 m over 63 counted laps — an outer lane. Every pace a runner quotes is naturally *per 400 m*, but the race counts *laps*, so the engine needs a counted-lap time 7% longer. Conflating the two was the single largest error in the earlier model and it inflated every projection. It's now an editable parameter (`metersPerCountedLap`); set it to 400 for lane 1. Honest caveat: a GPS overmeasure on the curves produces exactly the same number, and this race cannot separate the two causes.

**The knee is not identifiable from this race.** The felt experience is a cliff at about two hours. Fitting both shapes to 94 clean stream segments:

| Shape | SSE |
|---|---|
| Constant pace | 13465 |
| **Straight line** | **10107** |
| Flat-then-knee | 10603 |

The straight line fits *better*. Per-segment residual SD is 11 s/lap against a total fade of 21 s/lap, and binned pace isn't even monotone — the 6000–8000 s window was faster than 4000–6000 s. So the shipped default is linear, with the knee parameterisation kept and a named `kneeFit2025` alternative ready for the moment there's data that actually shows one.

**Both shapes reproduce 63 laps, which is the point.** Total laps is an integral over the curve and is very nearly shape-independent, so reproducing the real result is *not* evidence that the shape is right. `DurabilityCalibrationTests` asserts this explicitly, to stop anyone later concluding otherwise.

~329 s of that race was spent not running (five outlying stream segments; Strava's own moving time agrees). That's kept as its own parameter rather than folded into the fade curve — doing so would have roughly doubled the apparent fade and hidden the most addressable loss in the race. It cost about two laps, **more than the physiological fade itself did**.

**The relay is roughly break-even with going solo.** Her counted lap costs ~277 s against his ~145, so the best rotation the app can find projects 60 laps on the outer lane against the 63-lap solo result (64 in lane 1). `SoloBaselineRealityTests` used to assert the relay wins; it now records break-even, because that's what honest parameters produce. Lane choice is worth more than any rotation decision the app can make.

## Pace prognosis

Optional, and deliberately secondary: manual lap-time entry is still the primary path, and nothing here writes to a runner's pace until "Use this pace" is tapped in `PacePrognosisView`. What it adds is a suggested pace, range and confidence, derived from physiological inputs — Critical Power, LT pace, VO₂max — corrected for how much *this specific athlete* fades with duration.

**The correction is a personal duration exponent, not a scalar factor.** The original brief asked for a fitted percentage — "you run x% slower than your physiology predicts." The athlete's own results rule that out: his 10 K sits almost exactly on his physiological prediction, while his marathon and this event's solo race sit far under it. If the deficit were a level effect, his 10 K would be off by the same factor as his marathon, and a standard Riegel projection from the 10 K would land on his actual marathon time. It doesn't — it over-predicts by 37 minutes. So the deficit **grows with duration**, which a single scalar cannot express and a duration exponent (`t₂ = t₁ · (d₂/d₁)^k`) captures directly. Fitted from his 10 K and this event's 2025 solo result, `k ≈ 1.289` against a textbook `1.06`. `DurabilityExponent.fitted(from:)` fits this by least squares in log-log space across every result on file, not by averaging pairwise slopes — an earlier version did average, and two anchors close in distance but far apart in effort produced a wild slope that dominated the mean, actually *inverting* the direction of a refit (a demonstrably slower race would have fitted as a flatter fade rate). `PacePrognosisTests` and `DurabilityRefitTests` both pin this the right way round now.

**A second unit trap, the same shape as the counted-lap one above.** The brief's own worked example compared a "2:10 predicted" pace against a "2:39 demonstrated" one — but 2:39 is per *counted* 428 m lap *including* ~329 s of stoppage, while 2:10 is a per-400 m running pace. Converted to the same units the model actually uses, the real gap is 130 s → 143.5 s, not 130 s → 159 s. Calibrating against the larger, wrong gap would have over-corrected every suggestion by roughly 10 percentage points. `RaceAnchor.secondsPer400m` is the one place this conversion happens, and `testSoloAnchorIsRunningPacePer400mNotElapsedPerCountedLap` guards it.

**Intermittency is deliberately not modelled here a second time.** `StintRecoveryCurve` already prices a short stint faster than a long one; a work:rest term inside the prognosis too would double-count exactly the way this codebase has been burned before (see [The fatigue model](#the-fatigue-model)). The prognosis returns the long-stint *base* pace that curve is defined relative to, and lets it handle stint length the way it already does for a manually-entered pace.

**A walking teammate gets a different model, not the same one with different numbers.** Critical Power, LTHR and VO₂max describe where a metabolic ceiling sits, and a walker covering 2–5 km across a 2 h 46 race is nowhere near hers — they're the wrong *kind* of quantity for her, not merely unavailable. `RunnerKind` routes to a separate `WalkPrognosisEngine` that never sees a physiological profile at all (`testAWalkerIgnoresCriticalPowerLTHRAndVO2maxEntirely` asserts this directly, not just by convention), built from one demonstrated walk: flat within the demonstrated distance, because there's no evidence of a fade to model there and none is invented; never faster than demonstrated, because one training walk isn't known to have been maximal; and only a textbook fade beyond it, explicitly labelled extrapolated rather than personal.

**Closing the loop.** After a race, `AppStore.pendingRefitProposals` offers to record the result and refit the exponent from it — never automatically. `RefitProposalCard` shows the fade rate before and after, and warns that a lap where the runner stopped mid-race is recorded as a slow lap with no way for the code to tell the difference, so a contaminated result is something to catch by eye before accepting. Declining records nothing; a race run sick is evidence about that day, not about the athlete. The anchor conversion reuses `LapLeg.splitSeconds`, which is already the runner's own running time with the handoff cost stripped out — using elapsed race time instead would reintroduce the same unit error described above.

Every number this feature produces says plainly what it rests on: `PaceSuggestion`'s `confidence` never exceeds "moderate," an uncalibrated exponent is labelled as textbook rather than personal, and the naive percentage-of-CP figure is kept visible next to the corrected one as an explicit foil — "a naive % of Critical Power would say 2:09.5; that's the pace this correction exists to talk you out of."

## How "Find best strategy" searches

It brute-forces fixed-block patterns and compares them against alternating and the greedy heuristic. The per-runner block bound is **derived from the race** — you can't use more consecutive laps than fit in 10,000 s at that pace — rather than hardcoded, with a named safety cap so a pathological pace can't derive an enormous search.

This matters at real paces. With the shipped defaults — a 2:18/400 m run against a 4:19/400 m walk — long blocks for the faster runner dominate on economics alone: the fixed handoff cost and the much slower partner both reward fewer, longer stints, and the physiological terms above aren't large enough to outweigh that. Uncapped, the optimum is a 20-lap block projecting 61 laps. An earlier hardcoded `1...6` search once returned 6 — its own boundary, not an optimum — for the same underlying reason.

**A consecutive-lap cap is what actually bounds this to something runnable.** Default 10, editable in Team setup, applied to both runners' search range and to the manual block-size steppers alike. With the shipped defaults this pins the optimum at **10:1 → 60 laps** on the outer lane (64 in lane 1) — the walking partner waits **~27 minutes** between laps rather than the ~53 minutes an uncapped 20-lap block would mean at these paces (the precise `RelayPlan.longestGapSeconds`, not a block-size × pace estimate — real laps run slower than the flat base pace this late in the race, which is why it's higher than 10 × 138 s would suggest). `OptimizationResult.isAtConsecutiveLapCap` is tracked separately from `isAtSearchEdge`: a result pinned by the cap gets "raise your own limit if you want more," not a claim that it's a physiological boundary — the app says which constraint is actually binding rather than presenting a capped answer as a confident optimum.

Search cost: `maxUsefulBlock` derives a 60 × 38 physiological grid (2280 combinations) before the cap is applied; the cap then narrows what's actually searched to 10 × 10 at the shipped default. Both are well under a button tap's worth of time — the search is deliberately exhaustive within whatever range is in play, rather than pruning "obviously bad" long blocks, because fatigue doesn't guarantee the monotonicity such pruning would assume.

Note the distinction in the picker: **"Fastest overall (greedy)"** is a one-lap-lookahead heuristic, not the optimizer. When paces are far apart it can degenerate into never handing off at all — it's kept as a comparison point, and **Find best strategy** is what finds the actual best plan.

## Adaptive re-forecasting

Race day fits your *observed* splits and re-projects the finish from them, shown alongside the pre-race number rather than replacing it.

The fit is blended toward the pre-race curve by `n / (n + 12)`, so a handful of laps barely moves the forecast and the observed data dominates only once real evidence has accumulated — two fast laps shouldn't swing the projection. A stint-length recommendation appears only when the live projection actually drifts off plan, and while you're fading the search is restricted to stints **at or below** the current one: the app can suggest less work, never more.

Two limitations, both deliberate and both documented in the source:

- The fit has no within-stint term, so within-stint growth and cumulative decay are conflated into one slope. A runner with a large within-stint fatigue reads as fading even when matching the plan exactly. The bias only ever pushes the search toward the more cautious branch, so it's conservative rather than dangerous.
- A negative-split window can regress to a negative slope, which extrapolated forward implies a runner accelerating toward zero-second laps. The blended slope is floored at zero; a real negative split still raises the projection through the blended base pace, it just can't compound forever.

`completeLap` used to store the *planned* split regardless of the clock, so measured pace was never retained anywhere and nothing could be fitted from it. It now records the real split.

## Fuelling schedule

Every lap the walking partner takes is a stationary window where the other runner isn't breathing hard — a near-ideal feeding slot that no generic running app can know exists, because it doesn't know the race is a relay. The schedule is generated once alongside the lap plan: find the runner with a durability curve, locate their last lap before each of the partner's stints, and prompt at a configurable spacing (default every exchange — see below for why).

Whatever the spacing, the per-prompt dose is the target rate's whole-race total divided across however many points get selected, so the total is invariant to spacing — spacing changes only the batching. Race day's prompt is dismissible in one tap and is an ordinary card in the scroll view, not a modal, so there's nothing for it to block. Cumulative intake is compared against the rate implied by *elapsed race time so far*, not the whole-race total, since "am I on pace" is the useful mid-race question and it keeps working even if a prompt is skipped.

Grams and millilitres against a schedule — no nutrition database, no branded products, no meal planning, deliberately.

**On the numbers:** 60–90 g carbohydrate/hour is the standard endurance range, so 75 g/h is a defensible default. The 500 ml/hour fluid default has no equivalent citation behind it — it's a reasonable warm-weather estimate for this athlete, and it's flagged as such in the model, on the Setup screen, and here, rather than presented as if it were equally well-founded.

**Why the default spacing changed to every exchange.** The schedule needs handoffs to hang prompts on, and this only works because the [consecutive-lap cap](#how-find-best-strategy-searches) keeps the optimizer from driving handoffs toward zero — an uncapped 30-lap rotation leaves only a couple of stints in the whole race, collapsing the schedule to one enormous feed instead of a spread-out one. At the shipped 10:1 rotation the cap actually produces, feeding every exchange yields **5 feeds of ~42 g and ~278 ml** — the intended shape, and the reason `FuelPlan.default.feedEveryNHandoffs` is 1, not 2: a 10-lap stint is already a ~27-minute gap, long enough that skipping every other one would undershoot the hourly target.

## Pace display

Paces are entered and stored in **seconds per 400 m** — that stays the single source of truth for what a runner can do. Alongside each one, the app shows the equivalent **pace in `MM:SS/km`**, because that's how runners actually read effort. A 130 s pace shows `5:25/km`; a 259 s walking pace shows `10:48/km`.

**Two different quantities share the formatter, and confusing them was a real bug.** A *pace* covers 400 m. A **counted lap** (`LapLeg.splitSeconds`) covers `metersPerCountedLap` — 428 m by default, because the reference race was run in an outer lane. When the lane factor was introduced, the pace display kept dividing by a fixed 400 m, so Team setup showed a runner as `5:25/km` while Race plan and Race day showed that same runner at that same effort as `5:48/km`.

All 17 `PaceFormattingTests` passed throughout, because every one exercised the formatter in isolation and the formatter was never wrong — its *callers* changed meaning underneath it. `TimeFormatting.pacePerKilometre` now takes an optional `metersPerLap` defaulting to the nominal 400 m, so pace-domain call sites are untouched; anything holding a counted-lap split goes through `RelayPlan.pace(for:)`, so the knowledge of which distance a split belongs to lives with the plan that defines it. The regression tests compare Setup's input against the plan the engine generates from it — the comparison a person actually makes, and the one a unit test of the formatter cannot see.

It is **derived display only — never an input**. 325 s and 326 s both render as `5:25/km`, so an editable pace field would silently change the stored value on round-trip.

Pace appears only next to genuine lap durations. Fatigue per extra lap and the exchange penalty use the same seconds formatter but are *increments*, not laps, so they show no pace. Race day shows it on "Last split" only: the hero block stays uncluttered, and "Need N s for a counted lap" is the split *plus* the exchange penalty, so a pace figure there would understate the pace you actually need to run.

## Surviving an interrupted race

The race lasts 2 h 46 m on a phone, outdoors, so a crash or an accidental swipe-to-kill must not lose it.

- Every logged lap is written to disk the moment it happens, not at some later checkpoint.
- **Elapsed time is recomputed from a stored wall-clock start date, never from a counter.** Time that passes while the app is suspended or terminated still counts against the 10,000 s — the race clock doesn't pause because the app died.
- A race whose 10,000 s ran out while the app was closed restores as *finished*, with the laps that were actually logged, rather than resuming an expired race.
- On relaunch, the Race day screen offers **Resume** or **Discard** — a saved race is never silently restored, because an abandoned race shouldn't resurrect itself. Discarding asks for confirmation and names how many laps it will throw away.
- Setup (paces, fatigue, exchange penalty, lane, fuelling targets, chosen strategy) persists too, and a relaunch restores it rather than re-running the optimizer over a deliberate choice.

Snapshots are JSON under Application Support (`race-session.json`, `app-settings.json`). They're versioned; an unreadable or unknown-schema file degrades to a fresh start instead of half-restoring.

## Input validation

Lap times, fatigue, and exchange penalty are clamped to a workable range in the model, so the engine can't divide by zero, hang, or let a runner speed up forever — this matters most when restoring a snapshot, where nobody is watching. Clamping is never silent: the UI shows what was entered alongside what's actually being used.

## Editable ranges live in one place

Every stepper's `in:` range is a named constant on `RaceRules` (`lapSecondsRange`, `fatigueSecondsRange`, `exchangePenaltyRange`, `carbsPerHourGramsRange`, `fluidMlPerHourRange`, `feedEveryNHandoffsRange`, `maxConsecutiveLapsRange`) rather than a literal in the view. This exists because of a real bug: the lap-time stepper once carried its own `45...180 s` range while the shipped default was `259 s`, so that runner's lap time couldn't be edited at all — the UI's range and the model's clamp (`20...900 s`) had drifted apart without anything comparing them. `lapSecondsRange` is now defined as exactly `minimumLapSeconds...maximumLapSeconds`, so the UI can always reach any value the engine accepts, and `SetupRangeTests` asserts every shipped default falls inside the control that edits it.

## macOS

The Xcode project is a genuine **multiplatform target** — one target, one scheme, two destinations — not Mac Catalyst and not a second duplicated target. `scripts/generate_xcode_project.py` sets `SUPPORTED_PLATFORMS = "iphoneos iphonesimulator macosx"` and `SDKROOT = auto` on the app target, with the handful of iOS-only build settings (`TARGETED_DEVICE_FAMILY`, the `INFOPLIST_KEY_UI*` scene/launch-screen/orientation keys) scoped to iOS SDKs via Xcode's `[sdk=iphoneos*]` conditional-setting syntax so they don't leak into the Mac build. The test target stays iOS-only — there's no platform-specific logic under test, so running the suite once is enough.

Almost none of the app needed to change to run natively:

- **`KeepAwake`** (`TrackRelayPlanner/Support/KeepAwake.swift`) is the one piece of platform-divergent *behaviour*, not just UI — it keeps the screen from sleeping during a live race using `UIApplication.isIdleTimerDisabled` on iOS and an `NSProcessInfo` activity token on macOS, hidden behind one call so `RaceDayView` doesn't know which platform it's on.
- Two `#if os(iOS)` guards cover the rest: `ContentView`'s `.navigationBarTitleDisplayMode` (a modifier that doesn't exist on macOS) and the window's default size hint on macOS (phone-first layouts would otherwise open in an arbitrary AppKit-default window size).

Mac-native additions, not present on iOS:

- **Sidebar home screen.** macOS gets a `NavigationSplitView` with five sections (Team setup, Strategy, Race plan, Race day, Scenarios) as a sidebar list, the pattern Mail/Notes/Reminders use — the same `splitBody`/`detailView` iPad uses (see [iPad](#ipad)), just with all five sections rather than four. The hero header/tagline from the phone layout doesn't reappear here — the sidebar *is* the navigation, and repeating a marketing splash in the detail pane on every selection would be noise.
- **Settings scene (⌘,).** Team setup reuses `SetupView` unchanged inside a `Settings { }` scene, so paces/fatigue/exchange penalty/lane/consecutive-lap cap live where a Mac user expects to find them, sharing the same `AppStore` (and the same `save()` path) as the main window.
- **Print / export the race plan as PDF (⌘P).** `NSPrintOperation` against an `NSHostingView` wrapping `PlanReviewView` (forced to show every lap, not just the on-screen default of 20) gets PDF export for free — every macOS print panel has a "PDF" button — so there's no separate export code path, just one print command.

One correctness fix that came out of adding the above: macOS's default ⌘N ("New Window") is removed (`CommandGroup(replacing: .newItem) { }`). `AppStore` is a single `@State` instance owned by `TrackRelayPlannerApp` and shared by the main window and the Settings scene; a second window from ⌘N would have owned a second, independent `AppStore` that silently drifted from the first — edits in one window wouldn't appear in the other until relaunch. One store, one window, no ambiguity about which one is current.

### Mac-only planning features

Four more, all justified the same way as the additions above: a real desk activity that's fiddly or meaningless on a phone, sitting on top of engine logic that's mostly cross-platform already.

- **Manual rotation editor.** `StrategyKind.manual` and `manualLapRunnerIDs` have existed end-to-end in `StrategyBuilder` since before either platform had UI for it. `.manual` is now selectable in the Strategy picker on macOS only, revealing `ManualRotationEditorView` — a reorderable list where you build a rotation lap by lap and click any lap to swap who runs it. Hand-building a sequence like this is fiddly on a touch screen and natural with a mouse.
- **Every block combination searched, not just the winner.** `StrategyBuilder.optimize()` used to compute every `(your block × her block) → total laps` combination and discard everything but the best one. That loop is now `StrategyBuilder.searchGrid(...)`, and `optimize()` calls it rather than duplicating it. On macOS, the Strategy screen shows the whole grid as a sortable `Table` — up to 10×10 at the shipped cap, up to 60×38 uncapped — so you can see how close the runner-up patterns actually are. Selecting a row loads that combination into the block-size steppers.
- **Export the race plan as CSV (⌘⇧E).** Sits next to Print in the File menu — `RelayPlan.csvExport()` writes one row per lap (number, runner, split, cumulative time, fuel point) via a standard `NSSavePanel`, for loading into a spreadsheet.
- **Saved scenario comparison.** The new Scenarios sidebar section lets you save the current full setup under a name and compare it against others in a table: total laps, `RelayPlan.longestGapSeconds` (the precise version of the "how long do you stand around" number — see above), and fuel feed count. `AppStore.loadScenario(_:)` restores a saved one as the live setup without touching the others. Persisted as `ScenarioConfiguration` — deliberately its own type rather than reusing `AppStoreSnapshot` directly, since a scenario's own configuration must not carry a copy of every other saved scenario.

Run it: open the project in Xcode, switch the destination picker to **My Mac**, and hit Run — or from the command line, `xcodebuild build -scheme TrackRelayPlanner -destination 'platform=macOS'`.

## iPad

`TARGETED_DEVICE_FAMILY = "1,2"` has included iPad since before this app had any iPad-specific code — it already installed and ran there, just as a portrait-locked, stretched iPhone layout with no adaptation. Two changes make it a real iPad experience instead:

- **Orientation unlocked, iPhone untouched.** Xcode's per-idiom Info.plist key suffix (`~ipad`) lets one physical Info.plist carry a different orientation list per idiom — `scripts/generate_xcode_project.py` sets `INFOPLIST_KEY_UISupportedInterfaceOrientations~ipad` to all four orientations while the plain (iPhone) key stays `UIInterfaceOrientationPortrait`. Race day's huge glanceable-from-arm's-length layout was built around the phone's portrait lock, and nothing about supporting iPad argues for changing that.
- **The Mac sidebar, reused rather than reimplemented.** `ContentView`'s `splitBody(sections:)`/`detailView` — built for macOS — aren't macOS-specific in what they do, only in when they're shown. iPad now calls the exact same functions, gated on `@Environment(\.horizontalSizeClass) == .regular` rather than on OS: regular width (landscape on every iPad, portrait on larger ones) gets the sidebar; compact width (portrait on smaller iPads, narrow Split View) falls back to the phone's existing hero-header-and-cards layout unchanged. `.scenarios` is filtered out of the sections iPad offers — its detail view leans on AppKit printing elsewhere in the app and has no iOS equivalent yet.

Every other screen reached through the sidebar (Team setup, Strategy, Race plan, Race day) needed no iPad-specific work — they're already `ScrollView`/`VStack`-based rather than fixed-width, so they simply use the extra room. The three Mac-only planning features ([above](#mac-only-planning-features)) are deliberately not part of this — the manual editor and both `Table`s would likely port close to verbatim, but CSV/print export leans on `NSSavePanel`/`NSPrintOperation`, which have no iOS equivalent (`.fileExporter`/`ShareLink`/`UIPrintInteractionController` would be needed instead) — real, separate work, not bundled into "does iPad work."

Run it: open the project in Xcode, pick an iPad simulator or device as the destination, and hit Run — or from the command line, `xcodebuild build -scheme TrackRelayPlanner -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)'` (substitute whatever iPad simulator is installed).

## Design

Retheme with a Lilo & Stitch–inspired palette — ocean for you, hibiscus for your teammate — defined as semantic tokens in `TrackRelayPlanner/Theme/Theme.swift` and backed by the asset catalog. The app is locked to light mode (no dark variant). Type uses the closest system font equivalents rather than bundled fonts: New York (serif) for display headings, SF Pro Rounded for body text, SF Mono for numerics.

## Open in Xcode

1. Accept the Xcode license if needed: `sudo xcodebuild -license`
2. **Generate the project and app icon.** `TrackRelayPlanner.xcodeproj/project.pbxproj` is not in git — it's fully generated, and it carries a local signing team — so a fresh clone has to build it first:

   ```bash
   python3 scripts/generate_xcode_project.py    # also runs the icon script
   ```

3. Open the project (from the repo root):

   ```bash
   open TrackRelayPlanner.xcodeproj
   ```

4. Select your **Development Team** in the TrackRelayPlanner target (Signing & Capabilities).
5. Pick a destination and Run: an iPhone simulator or device (iOS 17+ — use **iPhone 17** or any available iOS 17+ simulator), or **My Mac** (macOS 14+) for the native Mac app — see [macOS](#macos).

## Run on a physical device

1. In Xcode: **Settings → Accounts**, sign in with your Apple ID, then select that team under the target's **Signing & Capabilities**.

   **Then record the team ID so it survives regeneration.** `project.pbxproj` is generated from scratch, so a team picked in Xcode is wiped the next time you run `generate_xcode_project.py`, and the following device build fails with *"requires a development team"*. Write it to a gitignored file at the repo root instead:

   ```bash
   echo "YOURTEAMID" > .development-team    # or export DEVELOPMENT_TEAM=YOURTEAMID
   ```

   Find your team ID with — it's the `OU=` value:

   ```bash
   security find-identity -v -p codesigning
   security find-certificate -c "Apple Development: you@example.com" -p \
     | openssl x509 -noout -subject
   ```

2. On the device: **Settings → Privacy & Security → Developer Mode** → turn on, then restart and confirm.
3. The first install is blocked until you trust the certificate: **Settings → General → VPN & Device Management**, tap your Apple ID's developer profile, tap **Trust**.
4. From Xcode, pick the device as the run destination and hit Run — or from the command line:

   ```bash
   xcodebuild build -scheme TrackRelayPlanner \
     -destination 'platform=iOS,name=<Your iPhone>' -allowProvisioningUpdates

   xcrun devicectl device install app --device <device-id> <path-to-.app>
   xcrun devicectl device process launch --device <device-id> com.trackrelay.planner
   ```

   `xcrun xctrace list devices` lists connected devices and their IDs.

## Regenerate Xcode project

Required after adding or renaming Swift files — new files are otherwise silently excluded from the build:

```bash
python3 scripts/generate_xcode_project.py
```

The resulting `project.pbxproj` is **not tracked in git**. It's derived entirely from the files on disk, and it embeds whatever signing team you've configured, so keeping it out of the repo avoids both merge noise and publishing a personal Team ID.

## Regenerate the app icon

`scripts/generate_app_icon.py` draws a diagonal ocean-to-hibiscus gradient with the app's hibiscus bloom on top, entirely with the standard library (no Pillow) — run it after changing the palette in `Theme.swift` or the flower geometry in `HibiscusFlower.swift` to keep the icon in sync.

## Build from the command line

```bash
# from the repo root
python3 scripts/generate_app_icon.py
xcodebuild build -scheme TrackRelayPlanner \
  -destination 'platform=iOS Simulator,name=iPhone 17'

# or natively on macOS
xcodebuild build -scheme TrackRelayPlanner -destination 'platform=macOS'
```

## Run tests

```bash
# from the repo root
xcodebuild test -scheme TrackRelayPlanner \
  -destination 'platform=iOS Simulator,name=iPhone 17'
```

199 tests across 23 suites. The ones worth knowing about:

| Suite | Guards |
|---|---|
| `DurabilityCalibrationTests` | **the gate** — the model reproduces the real 63-lap result, degrades monotonically, and the knee shape reproduces it equally well (so the total does not identify the shape) |
| `StintRecoveryCurveTests` | the no-double-counting invariant — a solo-scale stint is bit-identical with or without the curve; monotonic credit; floors on degenerate input |
| `PacePrognosisTests` | the unit trap (running pace vs. elapsed-per-counted-lap); the personal exponent is fitted correctly by least squares, not by averaging pairwise slopes; the acceptance criterion (calibrated prognosis lands at 2:17–2:21, not the naive 2:10); uncalibrated is optimistic and flagged as such |
| `WalkPrognosisTests` | a walker's suggestion is provably unaffected by attaching a full physiological profile; flat within the demonstrated range; never faster than demonstrated; a textbook fade only beyond it |
| `DurabilityRefitTests` | a finished race proposes a refit; nothing changes until it's accepted; a slower race steepens the fitted rate and a faster one flattens it (the regression the least-squares fix above was for); a declined refit stays declined across relaunch |
| `ObservedPaceEstimatorTests` | live re-forecasting against synthetic steady / fading / negative-split sequences; blending weight; the never-suggest-more-work guardrail |
| `FuelSchedulingTests` | feed-window selection, spacing, dose-sum invariance, the default-spacing behaviour, and the cases that correctly produce no schedule |
| `RaceDaySessionFuelTests` | one-tap logging and dismissal, cumulative math, snapshot round-trip |
| `RaceSimulatorTests` | clock cutoff, partial laps, exchange penalty, stint-length classification across a completed/pending boundary |
| `StrategyBuilderTests` | hand-checked lap counts, stint sensitivity |
| `OptimizerSearchRangeTests` | optimum can exceed the old cap; derived bounds; boundary flagging; the consecutive-lap cap binds correctly and is distinguished from the physiological edge; search stays interactive; `searchGrid()` contains the exact winner `optimize()` reports |
| `ManualRotationTests` | a manual sequence is used verbatim; an empty one produces zero laps, not a crash; a too-long one is truncated by the simulator like any other strategy |
| `RelayPlanCSVTests` | one CSV row per leg plus a header; fuel points flagged correctly; a runner name containing a comma is quoted |
| `ScenarioMetricsTests` | metrics match a hand-checked fixed-block configuration; the longest-gap calculation is zero when only one runner ever runs |
| `RaceDaySessionTests` | next-lap/next-runner resolution, ahead/behind-plan math |
| `RaceDaySessionPersistenceTests` | save→restore round-trips, wall-clock rebuild across suspension, expired-race handling |
| `AppStorePersistenceTests` | settings survive relaunch, each lap persisted immediately, resume vs. discard, manual rotation and saved scenarios survive relaunch |
| `SoloBaselineRealityTests` | the relay is roughly break-even with going solo; lane choice beats the rotation |
| `ValidationTests` | clamping, issue reporting, engine stays bounded on garbage input |
| `PaceFormattingTests` | pace conversion and formatting edges, **and that Setup's pace agrees with the plan generated from it** |
| `SetupRangeTests` | every shipped default falls inside the control that edits it (including the lap-distance picker and the consecutive-lap cap); UI range matches the model clamp |

## Race rules (built in)

| Rule | Value |
|------|--------|
| Duration | 10,000 s |
| Lap (nominal) | 400 m — the distance a *pace* is expressed in |
| Lap (counted) | `metersPerCountedLap`, default 428 m — the ground a credited lap actually covers; set 400 for lane 1 |
| Team size | 2 |
| Partial laps | Do not count |
| Exchange | Back straight only (end of each lap) |
| Consecutive-lap cap | `maxConsecutiveLaps`, default 10 — practical, not physiological |
| Solo baseline | 63 laps, 2025-08-30 |
