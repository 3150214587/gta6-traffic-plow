# Traffic Plow · 开路先锋

**English** · [简体中文](README.zh-CN.md) · [Download v0.1.1-alpha](https://github.com/3150214587/gta6-traffic-plow/releases/download/v0.1.1-alpha/Traffic-Plow-v0.1.1-alpha.zip) · [Report a bug](https://github.com/3150214587/gta6-traffic-plow/issues)

![Concept diagram: the red player car continues straight as the yellow NPC car is nudged aside.](docs/traffic-plow.svg)

**Keep your handling. Move the traffic.** Traffic Plow is an offline GTA VI mod for VISE Luau. When you catch up to an NPC car in your path, the script gives that car a sideways push and a little lift. It never writes to your car’s speed, mass, acceleration or grip.

> **Experimental build.** The diagrams illustrate the design, not recorded gameplay. The script has passed simulated tests; in-game physics and Chinese font rendering still need verification. Collisions can still slow you down.

## Install

Target: game build **1.0.2.1**, **VISE 0.9.7** with its Luau runtime and matching native profile. No trainer menu is required. This is a standalone community script, not a built-in Kerosene feature.

1. Close the game. Download the **Traffic-Plow** ZIP above and extract it.
2. Merge its `scripts` folder into the folder that already contains your VISE `scripts` directory. Keep other mods in place. Check that you don’t have `scripts/scripts/`.
3. Start offline free roam. On a fresh install, press `[` twice to go from level 3 to level 1. The status bar should briefly appear near the top of the screen.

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
| `\` | Toggle without losing your level. From 0, restart at 3. |

The mod starts **on at 3/5** and remembers changes through VISE storage. The Chinese HUD shows **ON**, **OFF** or **ERR**. It appears for 2.5 seconds after a key press, not continuously. Strength changes the push, not the weight of your car.

For a first run, drive straight toward slower traffic at about **30 km/h**. The script checks one candidate ahead at a time. You must be driving forward at **12.6 km/h** or more and gaining on the other car by at least **4.32 km/h**. The reach grows with closing speed, up to **7.2 m**. The same car gets a **1.25 s** cooldown.

Empty cars, player drivers, attached targets and flagged mission vehicles or drivers are skipped. The script cannot recognize every scripted scene. **Switch it off before missions.**

## Troubleshooting and development

No HUD? Check the folder layout and search `vise.log` for `[TrafficPlow]`. `ready` means the script started. `impulse requested` records one of the first three push requests, not proof the car moved. For `ERR`, switch off and [open an issue](https://github.com/3150214587/gta6-traffic-plow/issues) with the game build, VISE version, level and relevant log lines. Remove personal paths first.

To uninstall, close the game and remove only the two `.luau` files shown above. To run the [simulated tests](tests/plow.luau) from the repository root with the Luau CLI:

```sh
luau tests/plow.luau
```

If the Windows CLI cannot resolve the module, try a checkout path with ASCII characters only. [Core logic](scripts/lib/traffic_plow_core.luau) · [MIT license](LICENSE) · [Kerosene feature request #552](https://github.com/ACDevkit/Kerosene/issues/552)

**Found your sweet spot?** Give Traffic Plow a ⭐ **Star** at the top of this repo and tell us which car and level made your best run.
