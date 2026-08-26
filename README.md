# Track Relay Planner

iOS app for planning and running a **2-person track relay**: **10,000 seconds** on a **400 m** track. Runners exchange on the **back straight** after full laps. **Partial laps do not count.**

## Features

- **Team setup** — lap times (with the equivalent `MM:SS/km` pace shown alongside), fatigue per extra lap, exchange penalty, starting runner
- **Strategy lab** — alternate every lap, fixed blocks, or "Fastest overall" (a greedy pattern); **Find best strategy** brute-forces block sizes for the actual best plan; a stint-length sensitivity chart shows how total laps change as your stint length varies
- **Solo baseline** — every projection shows a "+N vs solo" delta against a stored reference result (63 laps, 2025-08-30)
- **Race plan** — full lap-by-lap timeline with projected splits
- **Race day** — huge glanceable current-runner/lap display, an ahead/behind-plan indicator, a full-width banner when a lap won't fit in the time left, a hold-to-confirm end-race control (so a mistap can't end the race), and the screen stays awake while the race is running
- **Crash-safe race** — an in-progress race survives an app kill; setup survives between launches

## Surviving an interrupted race

The race lasts 2 h 46 m on a phone, outdoors, so a crash or an accidental swipe-to-kill must not lose it.

- Every logged lap is written to disk the moment it happens, not at some later checkpoint.
- **Elapsed time is recomputed from a stored wall-clock start date, never from a counter.** Time that passes while the app is suspended or terminated still counts against the 10,000 s — the race clock doesn't pause because the app died.
- A race whose 10,000 s ran out while the app was closed restores as *finished*, with the laps that were actually logged, rather than resuming an expired race.
- On relaunch, the Race day screen offers **Resume** or **Discard** — a saved race is never silently restored, because an abandoned race shouldn't resurrect itself. Discarding asks for confirmation and names how many laps it will throw away.
- Setup (paces, fatigue, exchange penalty, chosen strategy) persists too, and a relaunch restores it rather than re-running the optimizer over a deliberate choice.

Snapshots are JSON under Application Support (`race-session.json`, `app-settings.json`). They're versioned; an unreadable or unknown-schema file degrades to a fresh start instead of half-restoring.

## How "Find best strategy" searches

It brute-forces fixed-block patterns and compares them against alternating and the greedy heuristic. The per-runner block bound is **derived from the race** — you can't use more consecutive laps than fit in 10,000 s at that pace — rather than hardcoded, with a named safety cap so a pathological pace can't derive an enormous search.

This matters at real paces. With a 2:10/lap run against a 4:19/lap walk, long blocks for the faster runner dominate and the optimum is a **13-lap block**; an earlier hardcoded `1...6` search returned 6 — its own boundary — and cost two laps. If a winning pattern ever lands on the edge of the searched range, the UI says so instead of presenting it as a confident optimum.

Cost at those paces: 2280 combinations, ~48 ms optimized. The search is deliberately exhaustive rather than pruning "obviously bad" long blocks for the slower runner, because fatigue doesn't guarantee the monotonicity such pruning would assume.

Note the distinction in the picker: **"Fastest overall (greedy)"** is a one-lap-lookahead heuristic, not the optimizer. When paces are far apart it can degenerate into never handing off at all — it's kept as a comparison point, and **Find best strategy** is what finds the actual best plan.

## Pace display

Lap times are stored, entered, and simulated in **seconds per 400 m lap** — that stays the single source of truth. Alongside each one, the app shows the equivalent **pace in `MM:SS/km`**, because that's how runners actually read effort. A 130 s lap shows `5:25/km`; a 259 s walking lap shows `10:48/km`.

The conversion lives in one place, `TimeFormatting.pacePerKilometre`, and the lap-to-kilometre multiplier is derived from `RaceRules.lapMeters` rather than hardcoded to 2.5.

It is **derived display only — never an input**. 325 s and 326 s both render as `5:25/km`, so an editable pace field would silently change the stored lap time on round-trip.

Pace appears only next to genuine lap durations. Fatigue per extra lap and the exchange penalty use the same seconds formatter but are *increments*, not laps, so they show no pace. Race day shows it on "Last split" only: the hero block stays uncluttered, and "Need N s for a counted lap" is the split *plus* the exchange penalty, so a pace figure there would understate the pace you actually need to run.

## Input validation

Lap times, fatigue, and exchange penalty are clamped to a workable range in the model, so the engine can't divide by zero, hang, or let a runner speed up forever — this matters most when restoring a snapshot, where nobody is watching. Clamping is never silent: the UI shows what was entered alongside what's actually being used.

## Editable ranges live in one place

Every stepper's `in:` range is a named constant on `RaceRules` (`lapSecondsRange`, `fatigueSecondsRange`, `exchangePenaltyRange`) rather than a literal in the view. This exists because of a real bug: the lap-time stepper once carried its own `45...180 s` range while the shipped default was `259 s`, so that runner's lap time couldn't be edited at all — the UI's range and the model's clamp (`20...900 s`) had drifted apart without anything comparing them. `lapSecondsRange` is now defined as exactly `minimumLapSeconds...maximumLapSeconds`, so the UI can always reach any value the engine accepts, and `SetupRangeTests` asserts every shipped default falls inside the control that edits it.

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
5. Run on an iPhone simulator or device (iOS 17+). Use **iPhone 17** or any available iOS 17+ simulator.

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
```

## Run tests

```bash
# from the repo root
xcodebuild test -scheme TrackRelayPlanner \
  -destination 'platform=iOS Simulator,name=iPhone 17'
```

81 tests across 12 suites. The ones worth knowing about:

| Suite | Guards |
|---|---|
| `RaceSimulatorTests` | clock cutoff, partial laps, exchange penalty |
| `StrategyBuilderTests` | hand-checked lap counts, stint sensitivity |
| `OptimizerSearchRangeTests` | optimum can exceed the old cap; derived bounds; boundary flagging; search stays interactive |
| `RaceDaySessionTests` | next-lap/next-runner resolution, ahead/behind-plan math |
| `RaceDaySessionPersistenceTests` | save→restore round-trips, wall-clock rebuild across suspension, expired-race handling |
| `AppStorePersistenceTests` | settings survive relaunch, each lap persisted immediately, resume vs. discard |
| `SoloBaselineRealityTests` | the model still reproduces the real 63-lap result |
| `ValidationTests` | clamping, issue reporting, engine stays bounded on garbage input |
| `PaceFormattingTests` | pace conversion, zero-padding, rounding carry, invalid input, derived multiplier |
| `SetupRangeTests` | every shipped default falls inside the control that edits it; UI range matches the model clamp |

## Does the model match reality?

The simulator is checked against a race that actually happened: **63 officially completed laps solo in 10,000 s on 2025-08-30**, averaging ~2:39/lap with a fade from roughly 2:26 early to 2:42 late. Modelling one runner taking every lap (so fatigue accumulates and never resets at a handoff):

| Assumption | Projected laps |
|---|---|
| Documented fade, 2:26 → 2:42 | **64** |
| 2:26 start, 0.35 s/lap fade | **63** |
| 2:28 start, 0.30 s/lap fade | **63** |
| Even 2:39/lap, no fade | 62 |

Within one lap of the real result using the documented pacing, and exactly right under nearby assumptions — the real outcome sits inside the model's plausible range rather than needing contrived inputs. Locked in by `SoloBaselineRealityTests`, so a future change to the engine that breaks this fails the build.

The model deliberately keeps two things the simpler `design/relay-strategy_3.jsx` calculator ignores: **fatigue per consecutive lap** (reset when a runner comes off the track) and an **exchange penalty** per handoff.

## Race rules (built in)

| Rule | Value |
|------|--------|
| Duration | 10,000 s |
| Lap | 400 m |
| Team size | 2 |
| Partial laps | Do not count |
| Exchange | Back straight only (end of each lap) |
| Solo baseline | 63 laps, 2025-08-30 |
