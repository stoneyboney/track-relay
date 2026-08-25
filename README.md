# Track Relay Planner

iOS app for planning and running a **2-person track relay**: **10,000 seconds** on a **400 m** track. Runners exchange on the **back straight** after full laps. **Partial laps do not count.**

## Features

- **Team setup** — lap times, fatigue per extra lap, exchange penalty, starting runner
- **Strategy lab** — alternate every lap, fixed blocks, or "Fastest overall" (a greedy pattern); **Find best strategy** brute-forces block sizes for the actual best plan; a stint-length sensitivity chart shows how total laps change as your stint length varies
- **Solo baseline** — every projection shows a "+N vs solo" delta against a stored reference result (63 laps, 2025-08-30)
- **Race plan** — full lap-by-lap timeline with projected splits
- **Race day** — huge glanceable current-runner/lap display, an ahead/behind-plan indicator, a full-width banner when a lap won't fit in the time left, a hold-to-confirm end-race control (so a mistap can't end the race), and the screen stays awake while the race is running

## Design

Retheme with a Lilo & Stitch–inspired palette — ocean for you, hibiscus for your teammate — defined as semantic tokens in `TrackRelayPlanner/Theme/Theme.swift` and backed by the asset catalog. The app is locked to light mode (no dark variant). Type uses the closest system font equivalents rather than bundled fonts: New York (serif) for display headings, SF Pro Rounded for body text, SF Mono for numerics.

## Open in Xcode

1. Accept the Xcode license if needed: `sudo xcodebuild -license`
2. Generate the app icon (first time or after a clean checkout):

   ```bash
   python3 scripts/generate_app_icon.py
   ```

3. Open the project (from the repo root):

   ```bash
   open TrackRelayPlanner.xcodeproj
   ```

4. Select your **Development Team** in the TrackRelayPlanner target (Signing & Capabilities).
5. Run on an iPhone simulator or device (iOS 17+). Use **iPhone 17** or any available iOS 17+ simulator.

## Run on a physical device

1. In Xcode: **Settings → Accounts**, sign in with your Apple ID, then select that team under the target's **Signing & Capabilities**.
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

If you add Swift files:

```bash
python3 scripts/generate_xcode_project.py
```

New files are otherwise silently excluded from the build.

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

## Race rules (built in)

| Rule | Value |
|------|--------|
| Duration | 10,000 s |
| Lap | 400 m |
| Team size | 2 |
| Partial laps | Do not count |
| Exchange | Back straight only (end of each lap) |
| Solo baseline | 63 laps, 2025-08-30 |
