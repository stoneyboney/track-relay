# Track Relay Planner

iOS MVP for a **2-person track relay**: **10,000 seconds** on a **400 m** track. Runners exchange on the **back straight** after full laps. **Partial laps do not count.**

## Features

- **Team setup** — lap times, fatigue per extra lap, exchange penalty, starting runner
- **Strategy lab** — alternate every lap, fixed blocks, or auto-optimized pattern
- **Race plan** — full lap-by-lap timeline with projected splits
- **Race day** — countdown clock, lap completion, warnings when a full lap won’t fit in remaining time

## Open in Xcode

1. Accept the Xcode license if needed: `sudo xcodebuild -license`
2. Generate the app icon (first time or after a clean checkout):

   ```bash
   python3 scripts/generate_app_icon.py
   ```

3. Open the project:

   ```bash
   open /Users/matthiassteinbeck/Projects/track-relay-planner/TrackRelayPlanner.xcodeproj
   ```

4. Select your **Development Team** in the TrackRelayPlanner target (Signing & Capabilities).
5. Run on an iPhone simulator or device (iOS 17+). Use **iPhone 17** or any available iOS 17+ simulator.

## Regenerate Xcode project

If you add Swift files:

```bash
python3 scripts/generate_xcode_project.py
```

## Build from the command line

```bash
cd /Users/matthiassteinbeck/Projects/track-relay-planner
python3 scripts/generate_app_icon.py
xcodebuild build -scheme TrackRelayPlanner \
  -destination 'platform=iOS Simulator,name=iPhone 17'
```

## Run tests

```bash
cd /Users/matthiassteinbeck/Projects/track-relay-planner
xcodebuild test -scheme TrackRelayPlanner \
  -destination 'platform=iOS Simulator,name=iPhone 17'
```

## Race rules (built in)

| Rule | Value |
|------|--------|
| Duration | 10,000 s |
| Lap | 400 m |
| Team size | 2 |
| Partial laps | Do not count |
| Exchange | Back straight only (end of each lap) |
