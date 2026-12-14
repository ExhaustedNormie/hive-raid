class_name RaidGenerator
extends RefCounted
## Seeded raid generator. Same seed + same GEN_VERSION = same raid, on every
## device. Every candidate is checked by RaidSolver before it is returned, so a
## generated raid always has at least one winning route and a known MaxScore.
##
## Pipeline per attempt:
##   1. grow a random tower (tree over a cols x tiers grid, plus a few loops)
##   2. put the boss on the highest dead end
##   3. hand out roles: door + key, traps, crates, armor; the rest are aliens
##   4. walk a random "designer route" through every node and size each number
##      against the Power the Marine has at that moment (so a full clear exists)
##   5. solve; size the boss against the best possible pre-boss Power
##   6. quality gate (is_shippable): reject raids where obvious play is already
##      optimal, or dies, or the numbers are degenerate; then try the next attempt
##
## Determinism rules: integer RNG calls only (randi_range), never the global
## RNG, never Array.shuffle() / pick_random(), never floats.
## Changing anything that alters output for an existing seed = bump GEN_VERSION.

const GEN_VERSION := 1
const MAX_ATTEMPTS := 500

# --- v0.1 daily profile (tune here, then bump GEN_VERSION) -------------------
const COLS := 3
const TIERS := 5
const MAX_MISSING_CELLS := 2   ## Tower has cols*tiers minus 0..2 rooms.
const MAX_LOOPS := 2           ## Extra walkways beyond the spanning tree.
const DOOR_CHANCE_PCT := 60
const ARMOR_CHANCE_PCT := 50
const MIN_ENEMIES := 4
const ENEMY_PCT_MIN := 30      ## Alien value as % of designer-route Power on arrival.
const ENEMY_PCT_MAX := 85
const BOSS_PCT_MIN := 40       ## Boss value as % of the best possible pre-boss Power.
const BOSS_PCT_MAX := 60
const GREEDY_PCT_MAX := 92     ## Reject if the obvious player scores above this.
const OBVIOUS_PLAY_MUST_WIN := true  ## Reject raids that kill a cautious, unplanned run.
const SCORE_FLOOR := 100       ## Reject tiny-number raids (a wall of 1s and 2s is dull).
const SCORE_CAP := 99_999      ## Keeps the HUD to five digits.


## The raid for `level_seed`. Never returns null: if every attempt is rejected
## (tests assert this does not happen) it returns the hand-made fallback raid.
static func generate(level_seed: int, cols: int = COLS, tiers: int = TIERS) -> RaidLevel:
	for attempt in MAX_ATTEMPTS:
		var level := candidate(level_seed, attempt, cols, tiers)
		if level != null and is_shippable(level):
			return level
	return fallback_level(level_seed)


## One raw attempt, before the quality gate: a well-formed, solvable raid with
## the boss sized and max_score set, or null if this attempt did not work out.
static func candidate(level_seed: int, attempt: int, cols: int = COLS, tiers: int = TIERS) -> RaidLevel:
	var rng := RandomNumberGenerator.new()
	rng.seed = _sub_seed(level_seed, attempt)
	var level := _build(rng, cols, tiers)
	if level == null or not level.validate().is_empty():
		return null
	level.level_seed = level_seed
	level.gen_version = GEN_VERSION
	level.gen_attempt = attempt
	# Boss value 0 = "any Power beats it", so this solve returns the best
	# possible Power on arrival at the boss.
	level.values[level.boss] = 0
	var open_run := RaidSolver.solve(level)
	if not open_run.solvable:
		return null
	var best_arrival := open_run.max_score
	@warning_ignore("integer_division")
	var boss_value := maxi(1, best_arrival * rng.randi_range(BOSS_PCT_MIN, BOSS_PCT_MAX) / 100)
	level.values[level.boss] = boss_value
	level.max_score = best_arrival + boss_value
	return level


## The quality gate for a daily raid. Expects a level from candidate().
static func is_shippable(level: RaidLevel) -> bool:
	if level.max_score < SCORE_FLOOR or level.max_score > SCORE_CAP:
		return false
	# The first tap must be a choice: two or more rooms open, and at least one
	# of them is neither a trap nor certain death.
	var opening := RaidState.new(level)
	var first_taps := opening.legal_moves()
	var safe_taps := 0
	for node in first_taps:
		var kind := level.kinds[node]
		if kind != RaidLevel.Kind.TRAP_SUB and kind != RaidLevel.Kind.TRAP_HALF \
				and opening.preview(node) != RaidRules.DEAD:
			safe_taps += 1
	if first_taps.size() < 2 or safe_taps == 0:
		return false
	# Obvious play must leave Power on the table (a real decision exists)...
	var obvious := RaidSolver.greedy_score(level)
	if RaidRules.score_percent(obvious, level.max_score) > GREEDY_PCT_MAX:
		return false
	# ...and, on the daily profile, must not be a death sentence either.
	return obvious > 0 or not OBVIOUS_PLAY_MUST_WIN


## Small hand-made raid with a known answer (MaxScore 84, obvious play 72).
## Also the fixture the unit tests reason about by hand.
static func fallback_level(level_seed: int = 0) -> RaidLevel:
	var level := RaidLevel.new()
	level.level_seed = level_seed
	level.gen_version = GEN_VERSION
	level.is_fallback = true
	level.entry = level.add_node(RaidLevel.Kind.EMPTY, 0, Vector2i(1, 0))
	var crate := level.add_node(RaidLevel.Kind.CRATE_ADD, 5, Vector2i(0, 0))
	var stim := level.add_node(RaidLevel.Kind.CRATE_MUL, 2, Vector2i(2, 0))
	var alien := level.add_node(RaidLevel.Kind.ENEMY, 12, Vector2i(1, 1))
	var boss := level.add_node(RaidLevel.Kind.BOSS, 30, Vector2i(1, 2))
	level.add_edge(level.entry, crate)
	level.add_edge(level.entry, stim)
	level.add_edge(level.entry, alien)
	level.add_edge(alien, boss)
	level.seal()
	level.max_score = 84
	return level


# --- Steps -------------------------------------------------------------------

## Independent, well-mixed RNG stream per (seed, attempt). Godot's RNG does not
## avalanche on similar seeds, so hash first.
static func _sub_seed(level_seed: int, attempt: int) -> int:
	var text := "hive-raid|gen%d|%d|%d" % [GEN_VERSION, level_seed, attempt]
	return text.sha256_buffer().decode_s64(0) & 0x7FFFFFFFFFFFFFFF


static func _build(rng: RandomNumberGenerator, cols: int, tiers: int) -> RaidLevel:
	var level := RaidLevel.new()
	var total := cols * tiers
	var target := total - rng.randi_range(0, mini(MAX_MISSING_CELLS, total - 4))
	var node_at := PackedInt32Array()  # grid cell -> node id, -1 while empty
	node_at.resize(total)
	node_at.fill(-1)

	# 1. Random tree over the grid, grown from the entry (randomised Prim).
	var entry_cell := rng.randi_range(0, cols - 1)
	level.entry = level.add_node(RaidLevel.Kind.EMPTY, 0, Vector2i(entry_cell, 0))
	node_at[entry_cell] = level.entry
	var open: Array[Vector2i] = []  # (cell in the tree, neighbouring cell)
	for other in _grid_neighbours(entry_cell, cols, tiers):
		open.append(Vector2i(entry_cell, other))
	while level.node_count() < target and not open.is_empty():
		var pick := rng.randi_range(0, open.size() - 1)
		var link := open[pick]
		open[pick] = open[-1]
		open.pop_back()
		if node_at[link.y] != -1:
			continue
		@warning_ignore("integer_division")
		var cell := Vector2i(link.y % cols, link.y / cols)
		var id := level.add_node(RaidLevel.Kind.ENEMY, 0, cell)
		node_at[link.y] = id
		level.add_edge(node_at[link.x], id)
		for other in _grid_neighbours(link.y, cols, tiers):
			open.append(Vector2i(link.y, other))

	# 2. Boss on the highest dead end, so nothing can sit behind it.
	var boss := -1
	for i in level.node_count():
		if i == level.entry or _popcount(level.out_mask[i]) != 1:
			continue
		if boss == -1 or level.cells[i].y >= level.cells[boss].y:
			boss = i
	if boss == -1:
		return null
	level.kinds[boss] = RaidLevel.Kind.BOSS

	# 3. A few extra walkways / stairs so the tower is not a pure tree.
	var spare: Array[Vector2i] = []
	for cell in total:
		var a := node_at[cell]
		if a == -1 or a == boss:
			continue
		for other in _grid_neighbours(cell, cols, tiers):
			var b := node_at[other]
			if other > cell and b != -1 and b != boss and not level.has_edge(a, b):
				spare.append(Vector2i(a, b))
	shuffle(spare, rng)
	var loops := rng.randi_range(0, MAX_LOOPS)
	for i in mini(loops, spare.size()):
		level.add_edge(spare[i].x, spare[i].y)

	if not _assign_roles(level, boss, rng):
		return null
	level.seal()
	if not _assign_values(level, rng):
		return null
	return level


static func _assign_roles(level: RaidLevel, boss: int, rng: RandomNumberGenerator) -> bool:
	var free: Array[int] = []
	for i in level.node_count():
		if i != level.entry and i != boss:
			free.append(i)
	shuffle(free, rng)
	var slots := free.size()
	var used := 0  # bitmask of nodes that already have a special role

	# Roll everything up front so RNG consumption does not depend on the layout.
	var door_roll := rng.randi_range(0, 99)
	var armor_roll := rng.randi_range(0, 99)
	var second_crate_roll := rng.randi_range(0, 1)
	var trap_order_roll := rng.randi_range(0, 1)

	# Bulkhead + keycard. The door must really block something, and the key
	# must be reachable without passing it.
	if slots >= 9 and door_roll < DOOR_CHANCE_PCT:
		var everything := (1 << level.node_count()) - 1
		for door in free:
			var reach := _reach_without(level, door)
			var behind := everything & ~reach & ~(1 << door)
			if behind == 0 or _popcount(reach) < 4:
				continue
			var key := -1
			for candidate in free:
				if candidate != door and ((reach >> candidate) & 1) == 1:
					key = candidate
					break
			if key == -1:
				continue
			level.kinds[door] = RaidLevel.Kind.DOOR
			level.values[door] = 1
			level.kinds[key] = RaidLevel.Kind.KEY
			level.values[key] = 1
			used |= (1 << door) | (1 << key)
			break

	# Traps go on through-rooms only: a trap on a dead end is never stepped on.
	var trap_kinds: Array[int] = [RaidLevel.Kind.TRAP_HALF, RaidLevel.Kind.TRAP_SUB]
	if trap_order_roll == 1:
		trap_kinds.reverse()
	var traps_wanted := 2 if slots >= 9 else 1
	var traps := 0
	for node in free:
		if traps == traps_wanted:
			break
		if ((used >> node) & 1) == 1 or _popcount(level.out_mask[node]) < 2:
			continue
		level.kinds[node] = trap_kinds[traps]
		level.values[node] = 2 if trap_kinds[traps] == RaidLevel.Kind.TRAP_HALF else 0
		used |= 1 << node
		traps += 1
	if traps == 0:
		return false

	# Pickups. The x2 stim is first in line so it is always placed.
	var pickups: Array[int] = [RaidLevel.Kind.CRATE_MUL, RaidLevel.Kind.CRATE_ADD]
	if slots >= 12 and second_crate_roll == 1:
		pickups.append(RaidLevel.Kind.CRATE_ADD)
	if slots >= 7 and armor_roll < ARMOR_CHANCE_PCT:
		pickups.append(RaidLevel.Kind.ARMOR)
	var next_pickup := 0
	for node in free:
		if next_pickup == pickups.size():
			break
		if ((used >> node) & 1) == 1:
			continue
		level.kinds[node] = pickups[next_pickup]
		level.values[node] = 2 if pickups[next_pickup] == RaidLevel.Kind.CRATE_MUL else 0
		used |= 1 << node
		next_pickup += 1
	if next_pickup == 0:
		return false

	# Everything left is an alien.
	@warning_ignore("integer_division")
	var min_enemies := mini(MIN_ENEMIES, slots / 2)
	return slots - _popcount(used) >= min_enemies


## Walks a random order through every non-boss node (a full clear that never
## dies) and sizes each number against the Marine's Power on arrival.
static func _assign_values(level: RaidLevel, rng: RandomNumberGenerator) -> bool:
	var n := level.node_count()
	var resolved := 1 << level.entry
	var power := level.start_power
	var armor := 0
	for step in n - 2:
		var frontier := RaidRules.frontier_mask(level, resolved, resolved)
		var options := PackedInt32Array()
		for node in n:
			if ((frontier >> node) & 1) == 1 and node != level.boss \
					and RaidRules.is_unlocked(level, node, resolved):
				options.append(node)
		if options.is_empty():
			return false
		var pick := options[rng.randi_range(0, options.size() - 1)]
		var kind := level.kinds[pick]
		@warning_ignore("integer_division")
		match kind:
			RaidLevel.Kind.ENEMY:
				var low := maxi(1, power * ENEMY_PCT_MIN / 100)
				var high := maxi(low, mini(power - 1, power * ENEMY_PCT_MAX / 100))
				level.values[pick] = rng.randi_range(low, high)
			RaidLevel.Kind.CRATE_ADD:
				level.values[pick] = rng.randi_range(maxi(2, power * 20 / 100), maxi(4, power * 50 / 100))
			RaidLevel.Kind.TRAP_SUB:
				var bite := rng.randi_range(maxi(2, power * 20 / 100), maxi(3, power * 45 / 100))
				level.values[pick] = clampi(bite, 1, maxi(1, power - 1))
		power = RaidRules.power_after(kind, level.values[pick], power, armor)
		armor = RaidRules.armor_after(kind, armor)
		if power == RaidRules.DEAD:
			return false
		resolved |= 1 << pick
	return true


# --- Helpers -----------------------------------------------------------------

## Grid cells next to `cell`: left, right, below, above. Vertical = stairs.
static func _grid_neighbours(cell: int, cols: int, tiers: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	var col := cell % cols
	if col > 0:
		out.append(cell - 1)
	if col < cols - 1:
		out.append(cell + 1)
	if cell - cols >= 0:
		out.append(cell - cols)
	if cell + cols < cols * tiers:
		out.append(cell + cols)
	return out


## Nodes reachable from the entry if `blocked` could never be entered.
static func _reach_without(level: RaidLevel, blocked: int) -> int:
	var reach := 1 << level.entry
	var todo := reach
	while todo != 0:
		var grown := 0
		for i in level.node_count():
			if ((todo >> i) & 1) == 1:
				grown |= level.out_mask[i]
		todo = grown & ~reach & ~(1 << blocked)
		reach |= todo
	return reach


static func _popcount(bits: int) -> int:
	var count := 0
	while bits != 0:
		bits &= bits - 1
		count += 1
	return count


## Fisher-Yates with the supplied RNG (Array.shuffle() uses the global RNG).
static func shuffle(items: Array, rng: RandomNumberGenerator) -> void:
	for i in range(items.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var held: Variant = items[i]
		items[i] = items[j]
		items[j] = held
