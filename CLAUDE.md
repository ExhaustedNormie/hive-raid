# Hive-Raid (Exhausted Normie)

Daily number-puzzle raid for the web: a Marine climbs an alien hive tower, order of operations decides the score. Godot 4.7, GDScript, solo dev at 8 h/week, v0.1 ships 2027-01-16 on exhaustednormie.com.

Before changing anything, read `docs/RULES.md` (the ruleset and every ruling on it) and `docs/TASKS.md` (the only backlog).

## Commands

```bash
godot --headless --path . --import                       # once per clone, and after adding or renaming a class_name
godot --headless --path . --script tests/run_tests.gd    # must exit 0 before every commit
godot --headless --path . --script tools/daily_tool.gd -- --from=2027-01-16 --days=30 [--verbose] [--bake]
godot --headless --path . --export-release "Web" build/web/index.html
```

## Hard rule 1: `core/` is headless

- `core/` holds every rule, the solver and the generator. `game/` draws and forwards taps. `game/` may call `core/`. `core/` never references `game/`, a Node, the scene tree, Input, a resource path or an autoload.
- Every `core/` script `extends RefCounted`, declares a `class_name`, and is statically typed throughout.
- No clock, no files, no global RNG in `core/`. Time arrives as an `int` argument. Randomness is a seeded `RandomNumberGenerator` passed in, and the only call allowed on it is `randi_range`.
- Banned in `core/`: `randi()`, `randf()`, `randomize()`, `Array.shuffle()`, `pick_random()`, `Time.get_*_from_system()`, `OS.*`, `FileAccess`, `await`, signals, floats.
- Integer math only in rules, scoring and generation. Percentages go through `RaidRules.score_percent`.
- One source of truth: what happens on entering a node is computed in `RaidRules` and nowhere else. `RaidState` and `RaidSolver` both call it. `game/` never re-implements a rule; it asks `RaidState` (`legal_moves`, `preview`, `path_to`, `move_to`).
- A rule change is one commit that edits `RaidRules`, `docs/RULES.md` and a test together.
- Generator output is a contract. If a change alters the raid for any existing seed, bump `RaidGenerator.GEN_VERSION` and re-record the golden test on purpose. Never edit the golden hash just to turn a test green.
- Budget: a 15-node raid generates and solves in under 50 ms in the web build on a mid-range phone. `RaidLevel.MAX_NODES` stays at or below 24.

## Hard rule 2: mobile WebGL

- Renderer is Compatibility (`gl_compatibility`) only. No Forward+ or Mobile renderer features.
- Web export stays single-threaded with no GDExtension (`variant/thread_support=false`, `variant/extensions_support=false`). Never add `Thread`, `WorkerThreadPool`, a GDExtension addon, or anything that needs `SharedArrayBuffer` or COOP/COEP headers. GitHub Pages cannot send them.
- The site is static files. No server, no backend calls, no secrets in the repo or the build. Member codes are compared as salted SHA-256 hashes read from a static JSON. Never commit a plaintext code.
- Touch first: one-finger taps do everything. Nothing may depend on hover, right-click, keyboard or drag.
- Tap targets are at least 96 px in the 720x1280 base viewport (about 48 CSS px on a phone).
- Portrait 720x1280 base, stretch `canvas_items`, aspect `expand`. Anchor UI to edges and centre; never assume the exact size. Check 360x640 and 430x932.
- No audio before the first tap (browser autoplay rules). Nothing audible in `_ready`.
- Browser APIs (clipboard, Web Share, URL parameters) live in one wrapper under `game/platform/`, built on `JavaScriptBridge`, guarded by `OS.has_feature("web")`, with a no-op desktop fallback.
- Saves go to `user://` only. Treat them as losable (in-app browsers and Safari can wipe them). A missing save never blocks play.
- Download budget for v0.1: `.pck` at or below 5 MB. The engine `.wasm` is about 39.5 MB raw, about 10 MB gzipped, and cannot shrink without a custom build, so assets are the only lever. One asset pack. 2D textures lossless or WebP; no VRAM-compressed textures.

## Scope rules

- Work only on tickets in `docs/TASKS.md`, one ticket per session. If a ticket needs something outside itself, stop and add a line under "Questions" in `TASKS.md` instead of building it.
- Locked, do not propose alternatives: Godot 4.7, GDScript, GitHub Pages, static hosting, Patreon / Ko-fi member codes, single-threaded Compatibility web export.
- Not in v0.1: accounts, servers, leaderboards, ads, analytics beyond a page counter, the other fake-ad layers, custom 3D models, localisation.
- Placeholder shapes until the Week 3 art ticket.
- Never write absolute local paths (/Users/...) into committed files; use repo-relative paths.

## Definition of done

1. `tests/run_tests.gd` exits 0, with a new or updated test for any `core/` change.
2. The web export builds.
3. No new warnings in files you touched.
4. The ticket in `docs/TASKS.md` is ticked with one line on what changed.
5. One small commit, imperative subject line.

## Code style

- Typed GDScript (`var x: int`, `-> void`). `snake_case` functions and variables, `PascalCase` classes, `##` doc comment on every public function.
- Files stay under 400 lines; split by responsibility.
- No autoload for game rules. At most one autoload in `game/` for cross-scene session state.

## Layout

```
core/    rules, state, solver, generator, daily seed      (headless, tested)
game/    scenes and scripts that draw and take input      (no rules here)
tests/   run_tests.gd, the headless runner
tools/   daily_tool.gd, preview / bake upcoming dailies
data/    baked daily raids (JSON), member-code hashes
docs/    RULES.md, TASKS.md
```
