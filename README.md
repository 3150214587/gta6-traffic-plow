# Traffic Plow — GTA VI vehicle ramming mod for VISE Luau

**English** · [简体中文：开路先锋](README.zh-CN.md) · [Last published ZIP (0.3.1)](https://github.com/3150214587/gta6-traffic-plow/releases/download/v0.3.1-alpha/Traffic-Plow-0.3.1-alpha.zip) · [Watch the 17-second demo (MP4)](https://github.com/3150214587/gta6-traffic-plow/releases/download/v0.3.1-alpha/Traffic-Plow-0.3.1-demo.mp4) · [Report an issue](https://github.com/3150214587/gta6-traffic-plow/issues)

**Traffic Plow (开路先锋)** is an open-source GTA 6 single-player driving mod. It throws moving NPC vehicles and parked cars up and out of your lane while leaving your car’s mass, engine torque, grip and velocity untouched. Inspired by the heavy-car effect in GTA San Andreas.

**Source preview 0.5.1-alpha** uses the two Luau files below. Fresh settings start with Paper (level 3), Classic launches, skill rewards and parked cars enabled. Open settings with `Ctrl + \`. Upgrades keep the saved level. The linked ZIP and demo are for 0.3.1 and predate these features.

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
| Build | 0.5.1-alpha source preview · Windows · offline free roam · in-game testing pending |
| Game and runtime | GTA VI build **1.0.2.1** · [VISE](https://github.com/letilav0/VISE) **1.0.0** with Luau enabled and the matching native profile |
| Test files | [Entry script](scripts/traffic_plow.luau) and [core module](scripts/lib/traffic_plow_core.luau) |

1. Close the game. Check that both files show `0.5.1-alpha` before replacing an older pair.
2. Find `vise.ini` in the installation you launch. Place both files at the relative paths below and keep other mods intact. On startup, check `vise.log` for `[TrafficPlow] 0.5.1-alpha ready`.
3. Enter offline free roam as the driver of a road car. The effect starts **ON** with fresh settings. If you press `F2` to check the status and see `OFF`, press again to enable it.
4. Drive straight toward a slower car at about **30 km/h**. Hold `W` and look for `LIFT`. Turn the mod **OFF before missions** because it cannot identify every scripted vehicle.

```text
Folder containing vise.ini/
├── vise.ini                         (already installed)
└── scripts/
    ├── traffic_plow.luau
    └── lib/
        └── traffic_plow_core.luau
```

## Controls

![Controls and sample rewards. One ordinary lift earns 100 points. Three different cars in a chain earn 400 points.](docs/controls.svg)

| Key | In-game action |
| --- | --- |
| `F2` or `\` | Toggle at any time, including while the menu is open. Toggling from level 0 starts at 3. |
| `[` / `]` | Lower or raise the level. Nonzero levels enable the mod. Level 0 turns it off. |
| `F3` | Outside the menu, cycle Paper (3), Bulldozer (6) and Mayhem (10). After a manual adjustment the next preset is Paper. |
| `Ctrl + \` | Open or close settings. Driving continues while the menu is open. |
| `F3` / `Shift + F3` in settings | Move to the next row / change the current value. |

**Check for OFF before starting a mission.** Choosing a nonzero level or switching presets enables the mod. The switch, level, preset and regular options save automatically. Challenge progress, points and records last for the session only.

The menu follows this order. Fresh settings enable skill rewards and parked cars. Other optional effects and restrictions start off.

| Option | Effect |
| --- | --- |
| 1 · Launch style | Cycle Classic, Rocket, Bowling, Split, Heavy, Spring and Random independently of the strength level. |
| 2 · 60-second bowling challenge | Arm a round with any launch style. The first confirmed lift starts the timer. |
| 3 · Skill rewards | Show the skill name and points earned. |
| 4 · Frenzy | At combos of 3, 5, 10 and 20, launch multipliers rise to 1.10, 1.20, 1.35 and 1.50. Target speed caps still apply. |
| 5 · Random events | Successful lifts can trigger timed effects at intervals. Look for extra lift, forward pushes, alternating sides, a lucky hit or double points. |
| 6 · Parked cars | Turn off to skip vehicles without a driver. |
| 7 · Strict filtering | Accept only vehicles and drivers of types 1–5. The parked car setting still applies. |
| 8 · Compact HUD | Show fewer details while driving. |
| 9 · HUD position | Choose top center (default), top left or top right. |
| 10 · Performance priority | Scan less often. Try it in dense traffic. |

The HUD includes Simplified Chinese and English. If the renderer raises an error or returns false, the HUD switches to English for the session. English labels remain visible even if the font silently substitutes boxes for missing glyphs.

## Driving challenges

Try Split at a queue of cars to send traffic out to either side. Switch to Bowling to push the lead car forward. Rocket and Spring favor vertical motion, while Heavy keeps cars closer to the ground.

**Skill chains.** `HITS` counts launch requests. Only a lift confirmed on the next sample (`LIFT` / `verified`) increases `LIFTS` and `COMBO`. A regular lift earns Road Sweeper (+100). Try alternating left and right approaches, meeting oncoming traffic, clearing a lane at speed or stringing together low-speed lifts. Skill checks use pre-launch speed, position and travel direction. A centered approach counts for neither side.

**Two counters track your run.** `COMBO` counts every confirmed lift and resets after two seconds without one. `MAX` shows the session's longest combo. A car scores once per combo. Repeat lifts keep the combo going but do not extend the skill timer, sustain Frenzy or advance Lot Legend and City Legend.

`CHAIN` counts scoring vehicles. After two seconds without a new scoring vehicle, the HUD shows the chain total. The third, fifth and tenth scoring vehicles earn bonuses of 100, 250 and 500 points. In the full HUD, `NEXT x3 +100` previews the bonus for the third vehicle. Three ordinary cars earn 100 + 100 + 200 for a total of 400.

**60-second street bowling.** Enable the second menu option. If the mod is OFF, press `F2` to enable it. The first confirmed lift starts the countdown. The timer turns amber for the last ten seconds. Each distinct vehicle scores once per round for 100 base points, plus 50 for oncoming traffic and any chain bonuses. The round, chains and timed events pause when the script detects a stopped game clock, a faded screen or unavailable natives.

The results show your score, session best, scoring cars and longest chain. The settings menu leaves the round running but preserves any result display time it covers. Turning the mod off cancels the round and shows the session summary.

**Random events.** Enable the fifth menu option. The triggering hit scores normally. Low Gravity boosts lift for 15 seconds, Power Bowl boosts forward push for 20 seconds and Side Sweep alternates sides for 10 seconds. Lucky Hit boosts only the next launch request within 15 seconds. Double Points doubles scoring for 15 seconds, including chain bonuses. Effects apply only to targets or scores.

## Troubleshooting

### Why is Traffic Plow ON but nothing flies?

Drive forward at **7.2 km/h or more** toward an ordinary car directly in your path. Try another target if the first is airborne, attached, off to the side or the last vehicle you drove. Reversing or sitting still will not start a launch.

Search `vise.log` for `[TrafficPlow]` and check the `ready` version. Some ordinary cars and drivers return the type pair `6/6`. The default filter allows this pair. Strict filtering skips it. If parked cars stay put, check the parked car setting as well.

| HUD or log | What it means and what to do |
| --- | --- |
| No `ready` line | Check Luau is loaded, both filenames match and there is no `scripts/scripts/` nesting. `Cannot load` points to the core module path. |
| `Core version mismatch` | The new entry stops if the core version or exports are incompatible. Close the game and use both scripts from the same build. |
| `ready` but F2 does nothing | Try `\` with the game focused. Check `switch=` in the log. If the switch changes but no bar appears, check the VISE overlay and other UI mods. |
| `geometry` / `trajectory` | The car is outside the predicted path. Try a straight approach on level ground. |
| `SENT` / `sent` | A launch was requested. This does not prove that the target moved. |
| `LIFT` / `verified` | A subsequent velocity sample showed upward movement above the detection threshold. It does not measure flight distance. |
| `CHECK` / `no lift` | The next sample did not show enough lift. Retry in an open area. If it repeats, note the target vehicle, build and other physics mods. |
| `ERROR` / `tick error` | Stop the test. Check the first error and the native profile for build 1.0.2.1. Include the error line in your report. |

### Why do I still lose speed? Does this change handling.meta?

The script predicts a close pass and changes the **target’s** velocity. In Classic at level 3 without bonus multipliers, the forward kick uses 1.98 times closing speed, with a minimum kick and a speed cap. Lift and sideways throw are separate. The script leaves `handling.meta` untouched.

Traffic Plow never calls `SET_ENTITY_VELOCITY` on the player’s car. Normal collision physics and other driving mods can still change your speed. The log retains `recoil=0` for compatibility.

### Is Traffic Plow causing stutter or FPS drops?

Compare the same route with `F2` off and on, at similar traffic density. In `vise.log`, `avg_ms`, `peak_ms` and `over1ms` describe active Traffic Plow physics callbacks. Overall frame time includes additional work. A `vise-luau` hitch can include other scripts. For a cleaner comparison, change only one mod at a time.

Each scan considers up to eight entries from the nearby list, checks up to three in detail and selects at most one. A vehicle has a 1.25-second cooldown. Model classification stays cached for one second. The script rechecks wheel contact and seats. If the native interface is unavailable, it waits at least half a second before trying again.

With timing available, the script checks the mean every eight active physics callbacks. Above 1 ms the scan interval grows in steps up to 2×. Below 0.8 ms it gradually recovers. Launch strength and next-tick readback stay unchanged. The log shows the interval multiplier (`scan_scale`) and reporting-period mean (`avg_ms`). The HUD shows the session mean and peak. Without a timer, it displays `--` and uses the normal scan interval.

### 0.5.1-alpha in-game comparison

Choose Classic and disable Frenzy and random events. Use the same player car, road, target type and approach speed in offline free roam. Match traffic density as closely as possible. Run each level with the mod off, then on. Use the same FPS counter throughout. Record `avg_ms` from the corresponding active log period. There are no active samples while disabled. Repeat for parked and moving cars.

| Level | Off, before → after (km/h) | On, before → after (km/h) | FPS off / on | avg_ms on | Stutter off / on | Visible launch off / on |
| --- | --- | --- | --- | --- | --- | --- |
| 3 | | | | | | |
| 5 | | | | | | |
| 8 | | | | | | |
| 10 | | | | | | |

## Compatibility

- The **Victory Bogdy** clips show 0.3.1. In-game checks for 0.5.1-alpha are pending on Victory Bogdy, VODKA and Vodka-RDNA. This project targets offline free roam only.
- **Kerosene** is optional. VISE’s Luau runtime is required even if you use another trainer. [Kerosene feature discussion #552](https://github.com/ACDevkit/Kerosene/issues/552).
- **Driving Overhaul** keeps control of shifting, throttle, brakes, traction and camera settings. Traffic Plow only reads the player's car and leaves other mods' settings alone. Test shifts, launch control, braking and HUD overlap with the same driving settings and Traffic Plow off, then on.
- **Bogdy** may also bind `[` / `]` to aim sensitivity. Set `lower` and `raise` to `0` under `options.keys` in the [entry script](scripts/traffic_plow.luau) to disable the brackets. Use `F3` for presets. Remap shortcuts using Windows virtual key codes. Menu combinations follow `backslash` and `preset`.
- **Mission safety** depends on the nearby list and vehicle classification. The default filter accepts empty cars of types 1–6 and skips vehicles and drivers of types 7 and above. Even strict filtering can miss scripted vehicles. Turn the mod off before missions.

## Uninstall

Close the game and remove **only** `scripts/traffic_plow.luau` and `scripts/lib/traffic_plow_core.luau`. Leave shared directories, VISE and other mods in place. To disable temporarily, press `F2` until the HUD shows `OFF`.

## Feedback and development

[Report a bug](https://github.com/3150214587/gta6-traffic-plow/issues/new) with your runner, game build, VISE version, level, vehicle, other driving mods and a few `[TrafficPlow]` lines. Redact local paths and account names. A short clip showing the HUD helps distinguish a missed target from a weak launch.

Run `luau tests/plow.luau` from the repository root for a quick check. For the full suite, run `python -X utf8 tests/check.py` with Python 3. Add `--bin-dir "path to Luau tools"` if the tools are outside PATH. Add `--package-dir dist` after the checks to create a reproducible install ZIP containing only the two scripts and the MIT license. [The runner](tests/check.py) checks compilation, static analysis, entry loading, three execution modes and documentation using a temporary checkout of the scripts. If Windows cannot resolve modules in your temporary directory, set `TMPDIR` to an ASCII-only directory for this command.

In game, verify repeat scoring, `CHECK`, two-second chain banking and 60-second rounds. Open settings in the last ten seconds, wait 15 seconds, then close settings and check the results. Test the compact HUD, English fallback and session summary when you turn the mod off.

[Test cases](tests/plow.luau) · [Core logic](scripts/lib/traffic_plow_core.luau) · [MIT license](LICENSE).

**Got a better double launch?** Share the clip and your level. A ⭐ **Star** helps other players find the project.

Unofficial fan project. The MIT license covers the mod code. Gameplay footage is for demonstration only.
