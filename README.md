# Traffic Plow · 开路先锋

**English** · [简体中文](README.zh-CN.md) · [Download v0.3.1-alpha](https://github.com/3150214587/gta6-traffic-plow/releases/download/v0.3.1-alpha/Traffic-Plow-0.3.1-alpha.zip) · [Gameplay · 1080p MP4](https://github.com/3150214587/gta6-traffic-plow/releases/download/v0.3.1-alpha/Traffic-Plow-0.3.1-demo.mp4) · [Report a bug](https://github.com/3150214587/gta6-traffic-plow/issues)

![Traffic Plow: a pink SUV drives through the intersection beneath an airborne sedan.](docs/cover.jpg)

Drive straight at a slow car and watch it sail out of your lane. Traffic Plow is a standalone **GTA VI offline mod** for VISE Luau. It works on moving traffic and parked cars without changing your vehicle’s mass, torque or grip. Start at **3/5** or press `]` twice for the mayhem shown below.

### One pink SUV, three encounters

| A sedan at the lights | Bus and van, back to back | Parked patrol car |
| :---: | :---: | :---: |
| ![Sedan flies above the intersection](docs/sedan.gif) | ![Bus and van are pushed aside in succession](docs/bus.gif) | ![Parked patrol car lifts under the canopy](docs/parked.gif) |

Captured in single-player at **5/5**. Look for `LIFT` above the car. The speedometer and other mods visible in the footage are not included.

> **Experimental build.** Simulated tests cannot verify in-game physics. Level 3 uses 1.98 times closing speed for the forward impulse, plus lateral throw and lift. Level 5 exaggerates the rebound. With W held, up to two forward speed corrections are allowed within 160 ms of a launch. Small steering inputs are fine. Releasing W, braking, handbraking or turning sharply cancels recovery. Collisions can still slow you down.

## Install

Target: game build **1.0.2.1**, **VISE 1.0.0** with its Luau runtime and matching native profile. No trainer menu is required. This is a standalone community script, not a built-in Kerosene feature.

1. Close the game and extract [Traffic-Plow-0.3.1-alpha.zip](https://github.com/3150214587/gta6-traffic-plow/releases/download/v0.3.1-alpha/Traffic-Plow-0.3.1-alpha.zip).
2. Merge its `scripts` folder into the folder that already contains your VISE `scripts` directory. Keep other mods in place. Check that you don’t have `scripts/scripts/`.
3. Start offline free roam. Press `F2` to toggle. Leave it **ON** and hold `W` to drive normally. No special ram key is needed.

```text
scripts/
├── traffic_plow.luau
└── lib/
    └── traffic_plow_core.luau
```

## Behind the wheel

![Controls: left bracket reduces strength, right bracket increases it, backslash toggles. HUD example at 3/5.](docs/controls.svg)

| Key | Action |
| --- | --- |
| `[` | Lower strength by one. Level 0 switches the effect off. |
| `]` | Raise strength by one, up to 5, and enable the effect. |
| `\` or `F2` | Toggle without losing your level. From 0, restart at 3. |

The mod starts **on at 3/5** and remembers each runner’s settings separately. Press keys without Ctrl, Shift or Alt. The ASCII HUD shows **ON**, **OFF** or **ERROR** for 2.5 seconds after a key press.

Drive straight toward slower traffic at about **30 km/h**. Minimum forward speed is **7.2 km/h**. The script rotates through up to 10 candidates per scan, checks at most three in detail and selects one. Reach varies from 5.25 to 15 m with closing speed, with a **1.25 s** cooldown per car. No sustained traffic scans while parked, on foot or disabled. A wall or tree alone cannot trigger recovery.

Moving, stopped and parked road vehicles must appear in the nearby list. The script accepts 6/6 vehicle/driver pairs and empty vehicles of types 1–6. It skips the last vehicle reported by the game, other player drivers, attached targets and vehicle or driver types 7 and above. It cannot recognize every scripted scene. **Switch it off before missions.**

## Troubleshooting and development

`SENT` means a launch was requested. `LIFT` means the next sample showed substantial upward speed; `CHECK` means it did not. Search `vise.log` for `[TrafficPlow]` to see filter counters and any `tick error`. `ready` includes the initial switch and level. `avg_ms` and `peak_ms` time active physics callbacks, not whole frames. Remove personal paths before sharing logs.

To uninstall, close the game and remove only the two `.luau` files shown above. To run the [simulated tests](tests/plow.luau) from the repository root with the Luau CLI:

```sh
luau tests/plow.luau
```

If the Windows CLI cannot resolve the module, try a checkout path with ASCII characters only. [Core logic](scripts/lib/traffic_plow_core.luau) · [MIT license](LICENSE) · [Kerosene feature request #552](https://github.com/ACDevkit/Kerosene/issues/552)

**Found your sweet spot?** Give Traffic Plow a ⭐ **Star** at the top of this repo and tell us which car and level made your best run.

The MIT license covers the mod code. Gameplay captures are for demonstration only. This is an unofficial fan project.
