# Traffic Plow for GTA VI

**English** · [简体中文](README.zh-CN.md) · [Download main source](https://github.com/3150214587/gta6-traffic-plow/archive/refs/heads/main.zip) · [Report an issue](https://github.com/3150214587/gta6-traffic-plow/issues)

Part a queue of cars at an intersection or see how many different vehicles you can lift in 60 seconds. Traffic Plow is a VISE Luau driving mod for single-player GTA VI. Inspired by the heavy-car effect in GTA San Andreas, it launches NPC traffic and empty cars ahead of you. It reads your car's motion and leaves shifting, braking and handling to the game and your driving mods.

**[Download 0.6.4-alpha source from main](https://github.com/3150214587/gta6-traffic-plow/archive/refs/heads/main.zip)** · [Packaged 0.6.2-alpha prerelease](https://github.com/3150214587/gta6-traffic-plow/releases/tag/v0.6.2-alpha)

Use all four files under `scripts/` for ten strength levels, seven launch styles, skill chains and the timed challenge. This version leaves player speed alone. The throttle-based recovery in 0.3.1 has been removed. Play in offline free roam on Windows. Press `F2` and check for `关闭` or `OFF` before starting a mission.

| Version | What to download |
| --- | --- |
| **0.6.4-alpha · main** | Install the [entry](scripts/traffic_plow.luau), [core](scripts/lib/traffic_plow_core.luau), [canvas font](scripts/lib/traffic_plow_font.luau) and [fallback sheet](scripts/traffic_plow/hud.png) together. During consecutive lifts, the HUD shows the score first and adds cached captions after the burst. In-game frame times still need testing. |
| **0.6.2-alpha · packaged preview** | [Installation and controls for this ZIP](https://github.com/3150214587/gta6-traffic-plow/blob/v0.6.2-alpha/README.md). Merge the three files under `scripts/` together (entry, core and HUD image). Open settings with Ctrl + backslash. Numpad 0 only closes the menu. |
| **0.3.1-alpha archive** | [Older install ZIP](https://github.com/3150214587/gta6-traffic-plow/releases/download/v0.3.1-alpha/Traffic-Plow-0.3.1-alpha.zip) · [17-second gameplay video](https://github.com/3150214587/gta6-traffic-plow/releases/download/v0.3.1-alpha/Traffic-Plow-0.3.1-demo.mp4). Five strength levels, no settings menu or challenges. |

**Upgrading from five levels?** Both 0.6.2 and 0.6.4 start at **3/10** on a fresh install. Your saved level 5 stays at **5/10**. Press `]` once outside settings to reach 6. Level 0 turns the mod off. The remaining instructions cover the main source.

**0.6.4 quick start**　With Num Lock on, press numpad `0` to open settings. The menu stays open until dismissed. Press `0` again to close. Use `8 / 2` for rows, `4 / 6` to edit and `7 / 9` for pages. Alternatively use `Ctrl + \`, the arrow keys and `Page Up / Page Down`. `F2` or `\` toggles the mod while keeping your place in settings.

[Installation](#installation) · [First drive](#first-drive) · [Controls](#controls) · [Launch styles](#launch-styles) · [Scoring and challenges](#scoring-and-challenges) · [Troubleshooting](#troubleshooting) · [Performance](#performance) · [Compatibility and uninstall](#compatibility-and-uninstall) · [Development and feedback](#development-and-feedback)

![Simulated bilingual preview of the 0.6.3 menu with Hit HUD selected and contextual help.](docs/hud-0.6.3.png)

[Watch the earlier 14-second scoring preview](docs/hud-0.6.1.mp4). The menu controls carry over to 0.6.4. The driving score display has changed.

![In the older gameplay recording a silver sedan tumbles above an intersection as a pink SUV drives through.](docs/cover.jpg)

| Sedan at the lights | Bus and van, back to back | Parked patrol car |
| :---: | :---: | :---: |
| ![A sedan flips above the crossing.](docs/sedan.gif) | ![A bus and van tumble out of the lane.](docs/bus.gif) | ![A parked patrol car flips under a canopy.](docs/parked.gif) |

All clips come from one offline drive with 0.3.1, Victory Bogdy and **level 5**. Look for `LIFT` at the top. The SUV, badges, speedometer and other mods in the recording are separate downloads.

## Installation

Traffic Plow targets GTA VI build **1.0.2.1**. The [aVIary entry](https://github.com/CrumbleCode/aVIary-registry/blob/main/mods/traffic-plow.json) requires [VISE](https://github.com/letilav0/VISE) **1.2.0** or later. Enable Luau, use a native profile that matches your game build and check that `vise.log` records script loading. The nearby vehicle list layout may differ on other builds.

1. Close the game. Find `vise.ini` in the runner you actually launch. If upgrading, back up the existing Traffic Plow files outside the scripts folder and note any remapped keys.
2. Extract the main source ZIP and open `gta6-traffic-plow-main/`. Merge its `scripts/` folder into the directory containing `vise.ini`. Keep other mods in place. Replace all four Traffic Plow files together, including `scripts/traffic_plow/hud.png`.
3. Check for an extra `.txt` or `.html` extension or a nested `scripts/scripts` directory. The entry's `version` must match `Plow.VERSION` in the core. If using an install ZIP built by this repository's test runner, start at the `scripts` folder inside it.
4. Launch the game. Look for `[TrafficPlow] 0.6.4-alpha ready` in the new `vise.log` entries. Check `enabled`, `level`, `preset` and `mode`. Upgrades keep saved options. Reapply custom key codes to the new entry script if needed.

```text
Runner folder/
├── vise.ini
└── scripts/
    ├── traffic_plow.luau
    ├── traffic_plow/
    │   └── hud.png
    └── lib/
        ├── traffic_plow_core.luau
        └── traffic_plow_font.luau
```

With fresh settings, expect a line like this.

```text
[TrafficPlow] 0.6.4-alpha ready; enabled=true level=3 preset=paper mode=classic
```

## First drive

Take the driver's seat in an ordinary car on a straight, level road in offline free roam. Fresh settings start with Classic, Paper level 3, skill rewards and empty vehicles enabled. The startup notice fades. Stop somewhere safe and press numpad `0` to check status and settings.

Approach a slower car from directly behind at about **30 km/h**. Hold `W` without braking or using the handbrake. Look for `100 x1.0 +100` on the first ordinary scoring lift, followed by `ROAD SWEEPER` when available. Unconfirmed lifts earn no points.

To match the **level 5** setting in the clips, press `]` twice from level 3. Keep Classic selected and disable Frenzy and random events. The actual trajectory depends on the cars, closing speed, road and collision. Press `F2` to finish. If you have any verified lifts, a short driving report appears.

## Controls

![Keyboard controls and sample rewards. Three different ordinary cars in a chain earn 400 points.](docs/controls.svg)

| Key | Action |
| --- | --- |
| `F2` or `\` | Toggle the mod without closing the menu. Enabling from level 0 returns to Paper level 3. |
| `[` / `]` | Decrease or increase strength outside the menu. Level 0 disables the mod. Levels 1–10 enable it. |
| `F3` | Outside settings, cycle Paper 3 → Bulldozer 6 → Mayhem 10. After a manual adjustment the next preset is Paper. |
| Numpad `0` (Num Lock on) or `Ctrl + \` | Open or close settings, even when the mod is off. Each visit starts on the first row of page 1. Driving and challenge time continue. |
| Numpad `8 / 2` or `↑ / ↓` | Previous or next row, with wraparound. |
| Numpad `4 / 6` or `← / →` | Previous or next value. Numpad `5` or Enter also selects the next value. |
| Numpad `7 / 9` or `Page Up / Page Down` | Previous or next page. Numpad `0` or Backspace closes settings without toggling the mod. |
| `F3` / `Ctrl + F3` in settings | Next row on this page / next page. Both wrap around. |
| `Shift + F3` in settings | Change the selected option. Release Shift before pressing F3 to move again. |

Starting Bowling selects Arcade. Changing drive mode cancels the round, events and streak.

**Start a timed round.** Stop somewhere safe. Press `Ctrl + \`, tap `F3` once to reach row 2, press `Shift + F3` to set it to `ON` and close with `Ctrl + \`. If you see `ENABLE MOD TO START`, press `F2`. When `60s BOWLING READY` appears, drive toward your first target. The first scoring lift starts the countdown.

| Page and row | Setting | Default and behavior |
| --- | --- | --- |
| 1.1 | MODE | Classic. Change style without changing strength. |
| 1.2 | 60s BOWLING | Off. Start with any launch style. Switch again to cancel the round. |
| 1.3 | REWARDS | On. Turning it off hides the skill ribbon while scoring continues. |
| 1.4 | FRENZY | Off. Scoring chains strengthen subsequent launches up to the speed caps. |
| 1.5 | EVENTS | Off. Scoring lifts can trigger timed events. Switching off ends the current effect. |
| 2.1 | DRIVE | Arcade → Smart → Horn → Pass. |
| 2.2 | BRAKE | On. Holding S or Space suppresses new pushes, including horn requests. |
| 2.3 | PARKED | On. Turning it off skips every driverless vehicle, including cars still rolling. |
| 2.4 | STRICT | Off. When enabled, both the car and its driver, if present, must be types 1–5. Row 6 still applies. |
| 2.5 | PERFORMANCE | Off. When enabled, the scan interval is at least 1.5 times normal. On hosts with native text sizing the skill display keeps just the score line. |
| 3.1 | COMPACT | Off. Shortens driving notices and hides chain details and the next bonus on the ribbon. |
| 3.2 | POSITION | Top center. Move the panel to the upper left or right to clear other gauges. |
| 3.3 | TEXT SIZE | Normal, Large (default), XL. Scales with viewport height. |
| 3.4 | LANGUAGE | Auto, Simplified Chinese or English. Existing overrides take priority. |
| 3.5 | HIT HUD | On. Turn off to hide hit, score and badge overlays. Scoring, settings, status notices and the challenge timer stay active. |

### Driving modes and career

- **ARCADE** keeps all seven launch styles. Frenzy, events and timed bowling apply only in Arcade.
- **SMART** checks closing speed and projected lateral position up to 28 m ahead. It leaves matching or receding traffic alone, skips a detected obstruction on the chosen side and accepts manual horn requests.
- **HORN** acts only on keyboard requests. N matches the local Bogdy horn binding. Release the brakes first, even at a standstill. Tap for one nudge. Tap again within 0.38 s for up to two more. Requests expire after 0.65 s. Set `keys.horn` to your horn key or zero to disable. The script does not play a sound.
- Both assists preserve the target's vertical and player-axis forward velocity. MOVE means a lateral nudge was sent. CLEAR requires at least 0.5 m of outward movement to a position at least 2.5 m from the original centerline. Nearby samples cannot guarantee a free lane. **No mode writes player velocity.** Physical collisions may still slow you down.
- **PASS** never pushes vehicles. At 72 km/h or more, overtake occupied, moving traffic in the same direction with a speed advantage of at least 2 m/s. Keep roughly 2.15–4.25 m between vehicle centers laterally. This uses sampled positions, not contact detection. Score 100 points times the multiplier, up to 5×. Chain within 4 s. Each car has a 5 s cooldown.
- **Career (page 4) and Badges (page 5)** are read-only. VISE Storage saves points, lifts, best bowling score, longest arcade chain, clears, horn clears, passes and best pass streak score under `career_v1`. Six badges show progress or completion. SAVE ERROR means a write failed. A failed save is retried after about five seconds. Live rounds and temporary skills reset on restart.

Press `Ctrl + \` and tap numpad `9` twice to reach HUD. Row 3 adjusts size, row 4 selects language and row 5 controls collision overlays. Auto periodically reads the game language. Both Chinese variants use Simplified Chinese. Other languages use English. If the game API is unavailable, the current display stays in place, initially Chinese. Manual selections persist until you switch back to Auto.

The first HUD upload prepares common driving captions alongside menu text in a 1024 × 512 canvas. Closing the menu restores captions if a language or mode change requires it. On hosts with `draw_text_px`, the overlay draws scores and countdowns directly and skips missing skill captions during impacts. A bundled PNG backs up menu text. Older hosts without sized text retain the image score display. After editing labels, use Pillow and `python tools/hud_atlas.py path/to/NotoSansSC-VF.ttf` to rebuild the font, PNG and coordinates.

<details>
<summary>Remap keys or disable conflicting bracket shortcuts</summary>

Close the game and edit only `options.keys` in the [entry script](scripts/traffic_plow.luau). This example disables the bracket keys but keeps presets on `F3` and both toggle keys. The numbers are Windows virtual key codes.

```luau
keys = {toggle=0x71, backslash=0xDC, menu=0x60, preset=0x72, lower=0, raise=0, horn=0x4E},
```

`menu` controls the dedicated shortcut. Set it to 0 to disable it. If keypad keys also steer, use the arrows, page keys and Backspace. `backslash` controls the single-key toggle and the Ctrl menu shortcut. `preset` controls presets, row selection and the Shift shortcut for changing a value. Setting either to 0 removes the corresponding menu controls. Pick distinct keys and restart to test. Holding Alt suppresses shortcuts.

</details>

## Launch styles

The level sets the base strength. The style distributes it across forward push, sideways kick and vertical lift. These factors are relative to Classic, before extra multipliers and caps.

| Style | Push | Side | Lift | Try it for |
| --- | ---: | ---: | ---: | --- |
| CLASSIC | 1.00 | 1.00 | 1.00 | First drives and comparisons |
| ROCKET | 0.60 | 0.35 | 2.20 | Height at an open intersection |
| BOWLING | 1.65 | 0.15 | 0.48 | Pushing the lead car down a queue |
| SPLIT | 0.65 | 1.45 | 0.75 | Parting traffic according to each car's side |
| HEAVY | 1.22 | 0.55 | 0.28 | Strong forward motion with less lift |
| SPRING | 0.28 | 0.18 | 1.55 | A vertical bounce with little forward push |
| RANDOM | — | — | — | One of the six styles per launch with a further 0.91–1.10 multiplier |

<details>
<summary>Strength levels and speed caps</summary>

Speeds are in m/s. Base push uses the larger of the minimum push and closing speed times the coefficient. Side and lift also take a closing-speed factor between 0.95 and 1.05. These values do not predict flight height or distance by themselves.

| Level | Minimum push | Coefficient | Side | Lift |
| ---: | ---: | ---: | ---: | ---: |
| 1 | 5 | 0.80 | 9 | 3 |
| 2 | 10 | 1.35 | 22 | 9 |
| 3 | 17 | 1.98 | 46 | 21 |
| 4 | 25 | 2.15 | 68 | 30 |
| 5 | 36 | 2.50 | 95 | 40 |
| 6 | 44 | 2.70 | 110 | 46 |
| 7 | 53 | 2.90 | 128 | 53 |
| 8 | 63 | 3.10 | 148 | 60 |
| 9 | 74 | 3.30 | 170 | 68 |
| 10 | 87 | 3.50 | 195 | 76 |

Horizontal target speed is capped at 150 m/s for levels 1–5. The cap increases by 18 m/s per level to 240 m/s at level 10. Vertical speed is capped at 80 m/s. The lateral component also has a limit. High levels combined with Frenzy or an event may already reach these caps.

</details>

## Scoring and challenges

In Arcade, `400 x3.0 +200` means three scoring vehicles worth 400 points in total, including 200 from the latest lift. In Pass, the x value gives the multiplier for the latest pass. The challenge line shows seconds left, total points and distinct cars. The full HUD uses a plum background for awards of 200 points or more and chains of at least five.

Arcade allows two seconds between scoring lifts and Pass allows four. During a burst the score appears first. Cached skill captions return after 0.25 seconds without a request or readback. The full display normally shows the next bonus after 0.58 seconds and a short time bar in the last 0.9 seconds. Banking lasts 1.6 seconds including a 0.28-second fade. Toggle and level notices show for about six visible seconds. A driving report after a lift lasts about eight. Settings have no timeout.

`HITS` counts launch requests. A subsequent velocity reading must confirm enough upward motion before `LIFTS` and `COMBO` increase. An ordinary scoring lift earns 100 points. A car moving toward you at more than 2 m/s along your forward axis earns 150.

| Indicator | How to read it |
| --- | --- |
| `COMBO` / `MAX` | Every confirmed lift counts, including repeats. Two seconds without one resets COMBO. MAX keeps your longest combo this session. |
| `CHAIN` / `PTS` | Each car scores once per COMBO. After two seconds without a new scoring car, `CHAIN BANKED` shows the chain total. Repeats cannot extend the skill timer or sustain Frenzy. |
| `NEXT x3 +100` | The third scoring car earns 100 extra points. The fifth and tenth add 250 and 500 respectively. The twentieth earns a title without an extra chain bonus. |
| `FRENZY` | When enabled, chains of 3, 5, 10 and 20 multiply subsequent launches by 1.10, 1.20, 1.35 and 1.50 respectively. |

With less than two seconds between scoring lifts, three different ordinary cars earn **100 + 100 + 200 = 400 points**. If the third is oncoming, the total rises to 450. Double Points multiplies that lift's base points and bonus together. Only one skill title appears per lift. Another title can take the place of the chain title while the points still count.

<details>
<summary>Skill titles and achievements</summary>

| Title | Trigger |
| --- | --- |
| Road Sweeper / Space Maker | Score a normal lift / score an empty car moving horizontally below 1 m/s. |
| Slalom | Alternate sides for at least three consecutive scoring cars. A lateral offset under 0.16 m in either direction counts as centered and breaks the pattern. |
| Low Gear Hero / Fast Lane | Score three in a row below 30 km/h / score above 150 km/h. |
| Upstream / Counterflow | Score an oncoming vehicle / score three oncoming vehicles in a row. |
| Triple Play / Precision Run / Street Sweep / Unstoppable | Reach 3 / 5 / 10 / 20 vehicles in a scoring chain. |
| Lot Legend / City Legend | Score 10 parked cars / 100 scoring lifts during this script session. |

</details>

### 60-second street bowling

The first scoring car starts the clock. Each vehicle scores only once per round, even after a combo ends. The countdown turns amber for the last ten seconds. Opening settings leaves the clock running. The bottom of the menu shows the ready state, then the time left, score and car count. Cancelling a round or disabling the mod does not update your best.

The challenge turns off when time runs out. If the menu is open, it shows `FINISHED` with your score. Close it to see the full results, including your score, session best, scoring cars and longest chain. The results stay visible for five seconds, excluding time covered by the menu.

![Earlier simulated HUD showing a three-car chain worth 400 points, ten seconds left in the menu and a final best chain of three.](docs/challenge.png)

When the script detects a stopped game clock, a fully faded screen or unavailable natives, the round, skills, events and vehicle cooldowns pause together. Disabling the mod cancels the challenge and active event while retaining session totals. In the driving report, `SCORE` shows session points, `CHAIN` your longest scoring chain and `BEST` your best round. A rolling empty car can count in both `MOVING` and `EMPTY`. The speed is your fastest approach associated with a confirmed lift.

### Random events

Turn on ARCADE row 5 to let an eligible scoring lift trigger an event. The triggering lift scores normally. Another event can start on a scoring lift at least eight seconds after the previous event's scheduled end. Using Lucky Hit early does not shorten that wait.

| Event | Duration | Effect |
| --- | --- | --- |
| LOW GRAVITY | 15 s | Lift ×1.60 |
| POWER BOWL | 20 s | Push ×1.60 and side kick ×0.35 |
| SIDE SWEEP | 10 s | Alternate sides with side kick ×1.35 |
| LUCKY HIT | Once within 15 s | Multiply the next launch by 1.50. A later `CHECK` still consumes it. |
| DOUBLE POINTS | 15 s | Double base points and chain bonuses on scoring launches sent while active. |

## Troubleshooting

Search the current run of `vise.log` for `[TrafficPlow]`. Check the version and switch first, then the selection, request and readback counts in periodic summaries. The script avoids per-hit logging. `ON` means the switch is enabled. Driving state and target position still matter.

| Symptom or log | What to check |
| --- | --- |
| Missing `ready` / `Cannot load` | Check the active runner, Luau, file extensions and directory tree, especially `scripts/lib/traffic_plow_core.luau`. |
| `Core version mismatch` | The core version or its exports are incompatible. Close the game and install all three files from one download. |
| `HUD sheet unavailable` | Check `scripts/traffic_plow/hud.png` and runner support for clipped images. The default text renderer may substitute question marks. |
| `ready` but no key feedback | Focus the game and try numpad `0` with Num Lock on or `Ctrl + \`. Check for `menu=open` and `menu=closed`. `switch=` records a toggle or level change. |
| `SAVE ERROR` / `setting pending` | The change applies for this session. The script retries after about five seconds. Check that the warning clears before exiting. |
| `no player` / `on foot` / `not driver` | Wait for loading and take the driver's seat. A missing player handle is checked again after about 200 ms. |
| `speed` / `airborne` / `own class` | Drive a grounded road car forward, normally at least 7.2 km/h. Avoid testing in reverse, at a standstill or on a motorcycle. |
| `geometry` / `trajectory` | Approach from directly behind on level ground. Distant, off-axis and diverging targets can be skipped. |
| `protected car` / `protected driver` / `unclassified` | Check the type pair. Default filtering accepts `6/6`, sometimes seen in ordinary traffic. Strict filtering skips it. Types 7 and higher are excluded. |
| `parked disabled` / `unknown parked` / `invalid driver` | Check DRIVING → PARKED. Empty cars of unknown type and invalid driver handles are still skipped. |
| `last owned` / `attached/air` / `wheels/class` / `seat changed` | Try a different grounded, unattached road car that you did not just drive. Seats are rechecked before launch. |
| `cooldown` | Each target has a 1.25-second cooldown in active game time. Toggling off and back on preserves the remaining time. |
| `native unavailable` / `list unavailable` | The native interface or vehicle list reader is missing. The mod retries after about half a second. If persistent, check the VISE version, profile and Luau interfaces. |
| `no candidate` / `list unreadable` / `list invalid` / `list changed` | The first can mean an empty road. The other three discard an unreliable list sample. If they recur in traffic, record your build and logs. |
| `SENT` / `sent` | A launch was requested. Despawning, a vehicle switch or a native outage can prevent a readback. |
| `LIFT` / `verified` | The observed upward speed exceeded both the threshold and the earlier upward speed. Flight distance is not measured. |
| `CHECK` / `no lift` | Insufficient lift on readback. No points. Try Classic level 3 on an open, level road. Note the vehicle and other physics mods. |
| `ERROR` / `tick error` / `native binding failed` | Stop testing. Save the first error and check the game build and native profile. |

**Can a collision still slow me down?** Yes. Only the target car receives `SET_ENTITY_VELOCITY`. The script leaves player velocity, mass, torque, grip and `handling.meta` untouched. Collisions and other driving mods can still affect your speed. Logs retain `recoil=0`.

## Performance

Compare the same drive at the same strength and graphics settings with Hit HUD on and off, then with the mod disabled via `F2`. Close settings and wait for notices to disappear. A gap over 50 ms or a HUD callback over 2 ms limits the skill display to numbers for 0.8 seconds. Two gaps over 120 ms within a second suppress hit effects for a second. Scoring rules stay the same. Career saves are batched after 0.45 seconds of quiet or about three seconds of continuous scores. Opening the menu, disabling the mod and normal unload also flush pending scores. An abrupt exit can lose pending progress.

The mod copies up to 24 nearby handles, rotates through up to eight entries per scan, checks at most three cars in detail and selects at most one. Each scan skips duplicate handles. Target classification stays cached for one second. Up to 128 model classifications are shared between vehicles. Wheel contact and seats are rechecked. Performance mode keeps the next physics callback available for readback.

| Summary field | Meaning |
| --- | --- |
| `active` / `avg_ms` / `peak_ms` | Sample count, mean and peak duration of active physics callbacks in this reporting period. Overall frame time includes other work. The HUD settings page's AVG / PEAK cover the session and show `--` without a timer. |
| `hud_peak_ms` / `save_peak_ms` / `writes` | Peak script time submitting the HUD, peak career save time and count of save attempts. Asynchronous GPU work is excluded. |
| `gap120` / `hit_hud` / `utc` | Count of script tick gaps above 120 ms, Hit HUD setting and Unix seconds at report time. |
| `canvas` / `png` / `uploads` | Canvas draws, fallback PNG draws and canvas uploads attempted during the interval. |
| `prepare_ms` / `canvas_batch_ms` / `numeric` | Canvas preparation and batch submission including clips in the slowest HUD callback (ms), plus the interval count of native text attempts. |
| `ticks` / `gap16` / `gap33` / `gap50` | Number of script tick intervals and counts above 16, 33 and 50 ms. Thresholds overlap. |
| `post_ticks` / `post50` / `post_max_ms` | Intervals starting within 250 ms after a launch, nudge, readback or pass, count above 50 ms and longest gap. Overlapping windows count once. |
| `impact_physics_ms` / `impact_hud_ms` / `impact_uploads` | Peak physics callback at those events, peak HUD callback and uploads attempted within the following 250 ms. These show timing correlations only. |
| `self_avg_ms` / `self_max_ms` / `all_avg_ms` / `all_max_ms` | When available after a launch, cumulative VISE tick means and peaks for this script and the Luau runtime. Host counters remain intact. |
| `over1ms` / `scan_scale` | Number of samples taking at least 1 ms / current scan interval multiplier. Every eight samples, an average above 1 ms gradually increases the interval up to 2×. Below 0.8 ms it gradually recovers. |
| `sent` / `verified` | Requests and confirmed lifts during this period. A readback can land in the next period. |

Keep the car, route, traffic density and approach speed consistent. Select Classic and disable Frenzy and random events. Try each level off then on with the same FPS tool. Test moving cars and parked cars separately. There are no active physics samples while disabled. A `vise-luau` hitch can include other scripts. This is a blank worksheet for in-game testing.

| Level | Off, before → after km/h | On, before → after km/h | FPS off / on | avg_ms on | Stutter and visible lifts |
| --- | --- | --- | --- | --- | --- |
| 3 | | | | | |
| 5 | | | | | |
| 8 | | | | | |
| 10 | | | | | |

## Compatibility and uninstall

- **Victory Bogdy, VODKA and Vodka-RDNA** still need in-game verification for this preview. Bogdy can use the bracket keys for aim sensitivity. See the remapping example above.
- **Driving Overhaul** can keep handling shifting, throttle, brakes, traction and camera controls. Compare starts, braking, shifts and HUD overlap with the same driving settings.
- **Kerosene** is optional. VISE's Luau runtime is still required. See [feature discussion #552](https://github.com/ACDevkit/Kerosene/issues/552).
- **Disable temporarily** with `F2` and check for `OFF`. **To uninstall**, close the game and remove only `scripts/traffic_plow.luau`, `scripts/lib/traffic_plow_core.luau`, `scripts/lib/traffic_plow_font.luau` and `scripts/traffic_plow/hud.png`. Keep shared folders, VISE and other mods. To roll back, restore the complete script set from one version.

## Development and feedback

[Report a bug](https://github.com/3150214587/gta6-traffic-plow/issues/new) with your script version, game build, runner, VISE version, other driving mods, level, style, speed, target type and steps to reproduce it. Include the `ready` line, first error and nearby summaries. Redact personal paths and account details. A short clip with the HUD visible helps distinguish a missed target from a weak launch.

Install Python 3, `luau`, `luau-compile` and `luau-analyze`. Run the appropriate command from the repository root.

```powershell
luau tests/plow.luau
python -X utf8 tests/check.py
python -X utf8 tests/check.py --bin-dir "C:\Tools\Luau" --package-dir dist
```

The first command runs the simulations. The second runs the full checks. The third shows how to supply a custom tools directory and create an install ZIP. Replace the example path with your own. [The runner](tests/check.py) checks compilation, static analysis, entry loading, default execution, `--codegen`, `-O2` and documentation in a temporary staging directory. If Luau cannot resolve a Unicode temporary path, set `TMPDIR` to an ASCII-only directory for that command.

After all checks pass, the packaging option writes `dist/Traffic-Plow-0.6.4-alpha.zip` with three Luau files, the HUD sheet and MIT license, and prints its SHA-256. Identical inputs can be packaged repeatedly. If an existing ZIP has different content, choose another output directory.

The [offline SDK tests](tests/strength.test.luau) use simulated input and temporary storage. The 0.6.2 tag and 0.6.4 source passed these checks on the Windows x64 [VISE 1.2.0](https://github.com/letilav0/VISE/releases/tag/v1.2.0) and [1.3.0](https://github.com/letilav0/VISE/releases/tag/v1.3.0) Developer SDKs. They cover startup, presets, manual levels and menu controls. In-game rendering, physics and frame times still need testing. From the repository root, point `$sdk` at the extracted folder containing `bin` and `scripts`.

```powershell
$sdk = 'C:\Tools\VISE-Offline-Luau-0.1.0-windows-x64'
& "$sdk\bin\vise-mod-test.exe" scripts --tests tests --lib "$sdk\scripts\lib" --verbose
```

For in-game checks, try repeat lifts and two-second chain banking. Open settings during the last ten seconds to check the amber countdown and score. Wait for `FINISHED`, then close settings to check that the full results remain visible for five seconds. Also test pause and resume, driverless vehicles, the compact HUD, language switching, all three text sizes and the driving report.

[Simulation cases](tests/plow.luau) · [Core logic](scripts/lib/traffic_plow_core.luau) · [MIT license](LICENSE)

Unofficial fan project. The MIT license covers the mod code. Gameplay footage is for demonstration only.
