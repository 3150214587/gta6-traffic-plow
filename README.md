# Traffic Plow — GTA VI vehicle ramming mod for VISE Luau

**English** · [简体中文：开路先锋](README.zh-CN.md) · [Download ZIP](https://github.com/3150214587/gta6-traffic-plow/releases/download/v0.3.1-alpha/Traffic-Plow-0.3.1-alpha.zip) · [Watch the 17-second demo (MP4)](https://github.com/3150214587/gta6-traffic-plow/releases/download/v0.3.1-alpha/Traffic-Plow-0.3.1-demo.mp4) · [Report an issue](https://github.com/3150214587/gta6-traffic-plow/issues)

**Traffic Plow (开路先锋)** is an open-source GTA 6 single-player driving mod. It throws moving NPC vehicles and parked cars up and out of your lane, then helps recover lost forward speed while you hold `W`. Inspired by the heavy-car effect in GTA San Andreas, it leaves your car’s mass, engine torque and grip alone.

**Quick answer:** Install both Luau files under VISE. Start at **3/5**. Press `]` twice for the **5/5** demo setting. `F2` or `\` toggles the effect. No special ram button or trainer menu.

![A pink SUV drives through an intersection as a silver sedan flips overhead in GTA VI.](docs/cover.jpg)

[Install](#installation) · [Controls](#controls) · [Driving challenges](#driving-challenges) · [Troubleshooting](#troubleshooting) · [Compatibility](#compatibility) · [Uninstall](#uninstall)

## One pink SUV, three encounters

| Sedan at the lights | Bus and van, back to back | Parked patrol car |
| :---: | :---: | :---: |
| ![A sedan tumbles high above the intersection as the SUV continues forward.](docs/sedan.gif) | ![A bus and a van leave the lane in succession as the SUV accelerates.](docs/bus.gif) | ![A stationary patrol car flips under a canopy at low speed.](docs/parked.gif) |

These clips are from the same offline drive at **level 5**. Watch the top of the screen for `LIFT`. The pink SUV, badges, speedometer and other mods in the recording are not included. Traffic Plow does not increase top speed.

## Installation

| Requirement | What to use |
| --- | --- |
| Release | [v0.3.1-alpha](https://github.com/3150214587/gta6-traffic-plow/releases/tag/v0.3.1-alpha) · Windows · offline free roam |
| Game and runtime | GTA VI build **1.0.2.1** · [VISE](https://github.com/letilav0/VISE) **1.0.0** with Luau enabled and the matching native profile |
| Package | `Traffic-Plow-0.3.1-alpha.zip` · 7,971 bytes · two Luau files and the MIT license |

1. Close the game. Download the named ZIP above, not the video or GitHub’s **Source code** archive.
2. Find `vise.ini` in the installation you actually launch. Merge the ZIP’s `scripts` folder into **that folder**, keeping the existing contents. When updating, replace both Traffic Plow files together.
3. Enter offline free roam as the driver of a road car. On a fresh install the effect is already **ON**. If unsure, tap `F2` and read the status; tap again if it now says `OFF`.
4. Drive straight toward a slower car at about **30 km/h**. Keep `W` held and look for `LIFT`. Turn the mod **OFF before missions**; it cannot identify every scripted vehicle.

```text
Folder containing vise.ini/
├── vise.ini                         (already installed)
└── scripts/
    ├── traffic_plow.luau
    └── lib/
        └── traffic_plow_core.luau
```

## Controls

![Left bracket lowers strength, right bracket raises it, backslash or F2 toggles. Three bars mean level 3.](docs/controls.svg)

| Key | In-game action |
| --- | --- |
| `F2` or `\` | Toggle and remember the level. Toggling from level 0 starts at 3. |
| `[` / `]` | Lower / raise by one. Nonzero levels enable the mod. Level 0 is off. |
| `W` | Normal throttle. Keep it held for forward-speed recovery. |
| `S` or `Space` | Brake or handbrake. Cancels recovery, not the mod itself. |

Press shortcuts without Ctrl, Shift or Alt. The status bar lasts **2.5 seconds**. It uses short ASCII labels to avoid missing glyphs. Each installation remembers its own settings. There is no entry in Kerosene’s F4 menu.

## Driving challenges

- **1–2 · Thread the needle.** Take a small car down a straight road. Can you move one slow car aside without crossing the center line?
- **3 · Paperweight.** Approach a queue at a red light. Compare the same stretch with the mod off and on. Watch how far the lead car travels, not just the speedometer.
- **4–5 · Double feature.** Try to repeat the bus-and-van sequence. Then look for a parked car in an open lot: you do not need a high-speed run-up. A low roof can cut the flight short.

## Troubleshooting

### Why is Traffic Plow ON but nothing flies?

`ON` confirms the switch, not a hit. Drive forward at **7.2 km/h or more** toward an ordinary car directly in your path. Try another target if the first is airborne, attached, off to the side or the last vehicle you drove. Reversing or sitting still will not start a launch.

Search `vise.log` for `[TrafficPlow]`. A real example from testing: the old build repeatedly logged `unclassified 6/6` and never sent a launch. **v0.3.1-alpha** accepts this vehicle/driver combination. If you still see that exact rejection, check the `ready` version and replace both scripts in the active installation.

| HUD or log | What it means and what to do |
| --- | --- |
| No `ready` line | Check Luau is loaded, both filenames match and there is no `scripts/scripts/` nesting. `Cannot load` points to the core module path. |
| `ready` but F2 does nothing | Try `\` with the game focused. Check `switch=` in the log. If the switch changes but no bar appears, check the VISE overlay and other UI mods. |
| `geometry` / `trajectory` | The car is outside the predicted path. Try a straight approach on level ground. |
| `SENT` / `sent` | A launch was requested. This does not prove that the target moved. |
| `LIFT` / `verified` | A subsequent velocity sample showed upward movement above the detection threshold. It does not measure flight distance. |
| `CHECK` / `no lift` | The next sample did not show enough lift. Retry in an open area. If it repeats, note the target vehicle, build and other physics mods. |
| `ERROR` / `tick error` | Stop the test. Check the first error and the native profile for build 1.0.2.1. Include the error line in your report. |

### Why do I still lose speed? Does this change handling.meta?

There is no mass edit, speed lock, invincibility or ghost mode. The script predicts a close pass and changes the **target’s** velocity. At level 3, the forward kick uses 1.98 times closing speed, with a minimum kick and a speed cap. Lift and sideways throw are separate.

After a launch, holding `W` allows up to **two** forward corrections within **160 ms**. `recoil` counts corrections, not successful recoveries. Braking, releasing throttle, turning sharply or hitting a fixed obstacle can still cost you speed. Controller-only throttle does not satisfy the `W` check.

### Is Traffic Plow causing stutter or FPS drops?

Compare the same route with `F2` off and on, at similar traffic density. In `vise.log`, `avg_ms`, `peak_ms` and `over1ms` describe active Traffic Plow physics callbacks, **not frame time**. A `vise-luau` hitch can include other scripts. For a cleaner comparison, change only one mod at a time.

The script reuses a short-lived vehicle list, examines up to 10 candidates per scan and checks at most three in detail. It selects one target per scan with a 1.25-second cooldown per vehicle. In the 600-tick, 24-distant-car simulation, list queries fell from 120 to 34 compared with 0.3.0. This is a simulation, not an FPS claim.

## Compatibility

- **Victory Bogdy:** gameplay demonstrated on the setup above. **VODKA and Vodka-RDNA:** files deployed, separate gameplay verification pending. No console or multiplayer support is claimed.
- **Kerosene:** not required. VISE’s Luau runtime is required even if you use another trainer. [Kerosene feature discussion #552](https://github.com/ACDevkit/Kerosene/issues/552).
- **Driving Overhaul / traction control:** Traffic Plow does not tune tire grip. Other mods can still change velocity. If results differ, compare with the same car and road, changing just the driving mod.
- **Parked cars:** the game must return the car in its nearby list. Empty vehicles of types 1–6 are eligible. Types 7 and above are excluded for vehicles and drivers. This is a filter, not a guarantee of mission safety.

## Uninstall

Close the game and remove **only** `scripts/traffic_plow.luau` and `scripts/lib/traffic_plow_core.luau`. Leave shared directories, VISE and other mods in place. To disable temporarily, press `F2` until the HUD shows `OFF`.

## Feedback and development

[Report a bug](https://github.com/3150214587/gta6-traffic-plow/issues/new) with your runner, game build, VISE version, level, vehicle, other driving mods and a few `[TrafficPlow]` lines. Redact local paths and account names. A short clip showing the HUD helps distinguish a missed target from a weak launch.

Run `luau tests/plow.luau` from the repository root with Luau CLI. [Test cases](tests/plow.luau) · [Core logic](scripts/lib/traffic_plow_core.luau) · [MIT license](LICENSE). On Windows, try a checkout path without non-ASCII characters if module loading fails.

**Got a better double launch?** Share the clip and your level. A ⭐ **Star** helps other players find the project.

Unofficial fan project. The MIT license covers the mod code. Gameplay footage is for demonstration only.
