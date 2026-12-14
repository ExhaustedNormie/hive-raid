# Hive-Raid ruleset v1.0

Source of truth for the game rules. Code lives in `core/raid_rules.gd`; if this file and the code disagree, fix one of them in the same commit as a test.

## The raid

- A raid is a directed graph of nodes ("rooms"). Each room has a kind, a value and a layout cell `(column, tier)`. Rules never read the layout.
- The Marine starts on the entry room with **Power 10**.
- The player taps any room on the **frontier**: an unentered room one step from somewhere the Marine can already stand. The Marine walks there through cleared rooms and enters it.
- Entering a room always resolves it. An unentered room blocks the way past it.
- The raid ends when the Marine enters the boss room (win or death), dies, or is stranded.

## Room kinds

| Kind | Value | On entering |
| --- | --- | --- |
| `EMPTY` | none | Nothing. |
| `ENEMY` | N | Power > N: Power += N. Otherwise the Marine dies. |
| `BOSS` | B | Power > B: Power += B and the raid is cleared. Otherwise the Marine dies. |
| `KEY` | key id | Holds the key from now on. |
| `DOOR` | key id | Cannot be tapped until the key with the same id is held. Then nothing. |
| `TRAP_SUB` | X | Power -= X. |
| `TRAP_HALF` | none | Power = floor(Power / 2). |
| `CRATE_ADD` | X | Power += X. |
| `CRATE_MUL` | M | Power *= M (M is 2 in v0.1). |
| `ARMOR` | none | +1 armor charge. |

## Rulings on points the brief left open

1. **A tie is a loss.** Power must be strictly greater than an alien or the boss.
2. **Boss biomass counts.** Final Power = Power on arrival + B. The share percentage uses that final Power.
3. **Traps can kill.** If a trap would leave Power at 0 or below (halving 1, or X >= Power), the Marine dies.
4. **Armor is a stack of charges.** The next trap of either type spends one charge: a `-X` trap takes floor(X / 2) instead, a halving trap does nothing. A trap triggers once.
5. **Doors are rooms, not edges.** A key is not consumed; each key id has exactly one door.
6. **Fatal taps are legal.** The numbers are on screen; walking into a stronger alien is the player's choice. The UI may not block it.
7. **Stranded is lost.** If nothing can be tapped and the boss is not dead, the raid is lost.
8. **One-way edges are supported** by state and solver (a drop you cannot climb back up). The v0.1 generator only emits two-way edges.
9. **Score:** `floor(final_power * 100 / MaxScore)`, in integer math. A lost raid scores 0.

## MaxScore

`RaidSolver.solve(level).max_score` is the highest final Power any order of moves can reach. It is exact, not a heuristic: tests compare it with exhaustive search on small towers.

## Daily raid

- The day changes at 00:00 UTC. Daily Raid #1 is 2027-01-16.
- Seed for a date is the integer `YYYYMMDD`. `RaidGenerator.generate(seed)` is deterministic for a given `GEN_VERSION`.
- Player-facing rule for v0.1: the first run of the day is the score that is shared. Retries are free and unranked. (Presentation rule; lives in `game/`.)

## Generator profile (v0.1 daily, GEN_VERSION 1)

- Tower: 3 columns x 5 tiers, minus 0 to 2 rooms (13 to 15 rooms), a spanning tree plus 0 to 2 extra walkways. Vertical links are stairs.
- Boss on the highest dead end. Entry on the bottom tier.
- Contents: 2 traps (one of each type) on through-rooms, one `x2`, one or two `+X`, a door and key on 60% of raids, armor on 50%, aliens everywhere else (at least 4).
- Numbers are sized along a random full-clear route, so a route that enters every room and never dies always exists.
- Boss value is 40 to 60% of the best possible Power on arrival.
- Quality gate (`RaidGenerator.is_shippable`): MaxScore between 100 and 99,999; the first tap offers at least two rooms and at least one safe one; the "obvious" player (grab pickups, weakest alien first, boss as soon as nothing safer is left, traps only when forced) survives but scores 92% or less.
