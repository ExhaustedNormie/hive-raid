# Hive-Raid

Daily number-puzzle raid for exhaustednormie.com. Godot 4.7, GDScript, single-threaded web export on the Compatibility renderer.

## Quick start

Needs Godot 4.7.x on your PATH as `godot` (tested with 4.7.2).

```bash
godot --headless --path . --import                       # builds the class cache; once per clone
godot --headless --path . --script tests/run_tests.gd    # 1179 checks, about a second
godot --path .                                           # play today's raid as flat shapes
godot --headless --path . --script tools/daily_tool.gd -- --from=2027-01-16 --days=14 --verbose
```

The first command matters: the scripts find each other by `class_name`, and a fresh clone has no class cache until an import (or opening the editor once) creates it.

## Web build

Install the **Web single-threaded** export template for your exact 4.7.x version (Editor > Manage Export Templates). Godot 4.7 lists templates individually; the "with extensions" variants are for GDExtension, which this project does not use. Then:

```bash
mkdir -p build/web
godot --headless --path . --export-release "Web" build/web/index.html
```

`export_presets.cfg` already has thread support and GDExtension support off, so the build runs on hosts that cannot send cross-origin isolation headers. `.github/workflows/deploy.yml` runs the tests and deploys the build to GitHub Pages on every push to `main`.

## Where things are

| Path | What |
| --- | --- |
| `core/raid_level.gd` | A raid as data: nodes, edges, JSON in and out |
| `core/raid_rules.gd` | Ruleset v1.0: what entering a node does |
| `core/raid_state.gd` | One run: legal taps, previews, moves, win / loss |
| `core/raid_solver.gd` | Exact MaxScore and an optimal route; the "obvious player" baseline |
| `core/raid_generator.gd` | Seeded generator with a solver-backed quality gate |
| `core/daily_raid.gd` | UTC date to raid number, seed, countdown, share text |
| `game/debug_raid.*` | Week 1 placeholder view. Replace in Week 2 |
| `tests/run_tests.gd` | Headless tests, including solver vs exhaustive search |
| `tools/daily_tool.gd` | Preview or bake upcoming dailies |
| `docs/RULES.md` | The ruleset and every ruling on it |
| `docs/TASKS.md` | The backlog, week by week |
| `CLAUDE.md` | Rules for Claude Code in this repo |

<br>
Copyright © 2026 Exhausted Normie. All rights reserved.