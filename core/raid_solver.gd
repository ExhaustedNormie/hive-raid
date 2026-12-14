class_name RaidSolver
extends RefCounted
## Exact solver: finds the Theoretical Max Final Power (MaxScore) and one route
## that reaches it. Deterministic; uses RaidRules for every outcome.
##
## Why it is exact and fast:
##   * Every rule is monotone in Power: more Power never hurts later. So of two
##     runs that have entered the same set of nodes, hold the same armor and
##     stand in the same place, only the one with more Power can matter.
##   * Each move enters exactly one new node, so states can be processed in
##     layers by "number of nodes entered". When a layer is expanded, every
##     state in it already holds its best possible Power.
## State key = visited bitmask | armor charges | position (position only when the
## level has one-way edges). A 15-node raid is a few thousand states.

const ARMOR_BITS := 3
const ARMOR_CAP := (1 << ARMOR_BITS) - 1


class Result extends RefCounted:
	var solvable: bool = false
	var max_score: int = 0  ## Best final Power (boss biomass included). 0 if unsolvable.
	var route: PackedInt32Array = PackedInt32Array()  ## Node ids in order, boss last.
	var states: int = 0  ## States expanded, for profiling.


static func solve(level: RaidLevel) -> Result:
	var res := Result.new()
	var n := level.node_count()
	var all_mask := (1 << n) - 1
	var pos_shift := n + ARMOR_BITS
	var track_pos := not level.is_symmetric
	var kinds := level.kinds
	var values := level.values

	var best: Dictionary = {}       # state key -> highest Power seen
	var came_from: Dictionary = {}  # state key -> previous state key
	var via: Dictionary = {}        # state key -> node entered to get here
	var start_key := 1 << level.entry
	if track_pos:
		start_key |= level.entry << pos_shift
	best[start_key] = level.start_power
	var layer: Array[int] = [start_key]
	var win_key := -1

	while not layer.is_empty():
		var next_layer: Array[int] = []
		for key: int in layer:
			res.states += 1
			var power: int = best[key]
			var mask := key & all_mask
			var armor := (key >> n) & ARMOR_CAP
			var reach := mask
			if track_pos:
				reach = RaidRules.reachable_mask(level, key >> pos_shift, mask)
			var frontier := RaidRules.frontier_mask(level, reach, mask)
			var node := 0
			while frontier != 0:
				if frontier & 1 and RaidRules.is_unlocked(level, node, mask):
					var kind := kinds[node]
					var after := RaidRules.power_after(kind, values[node], power, armor)
					if after != RaidRules.DEAD:
						if kind == RaidLevel.Kind.BOSS:
							if after > res.max_score:
								res.max_score = after
								win_key = key
						else:
							var next_key := mask | (1 << node)
							next_key |= mini(RaidRules.armor_after(kind, armor), ARMOR_CAP) << n
							if track_pos:
								next_key |= node << pos_shift
							if not best.has(next_key):
								best[next_key] = after
								came_from[next_key] = key
								via[next_key] = node
								next_layer.append(next_key)
							elif after > best[next_key]:
								best[next_key] = after
								came_from[next_key] = key
								via[next_key] = node
				frontier >>= 1
				node += 1
		layer = next_layer

	if win_key != -1:
		res.solvable = true
		var backwards: Array[int] = [level.boss]
		var key := win_key
		while came_from.has(key):
			backwards.append(via[key])
			key = came_from[key]
		backwards.reverse()
		res.route = PackedInt32Array(backwards)
	return res


## Plays a route through the real game state. Stops at the first illegal or
## fatal move. Use it to prove a solver route, or to re-score a recorded run.
static func replay(level: RaidLevel, route: PackedInt32Array) -> RaidState:
	var state := RaidState.new(level)
	for node in route:
		if not state.move_to(node):
			break
	return state


## Final Power of the "obvious" player: grab every pickup at once, fight the
## weakest alien you can beat, open doors, kill the boss as soon as nothing
## safer is left, and step on a trap only when forced. Returns 0 if that player
## dies or gets stuck. The generator uses it to reject raids with no real
## decision in them (obvious play == optimal play).
static func greedy_score(level: RaidLevel) -> int:
	var state := RaidState.new(level)
	while state.status == RaidState.Status.ACTIVE:
		var pick := -1
		var pick_rank := 1 << 62
		for node in state.legal_moves():
			var rank := _greedy_rank(state, node)
			if rank < pick_rank:
				pick_rank = rank
				pick = node
		if pick == -1:
			return 0
		state.move_to(pick)
	return state.power if state.status == RaidState.Status.WON else 0


static func _greedy_rank(state: RaidState, node: int) -> int:
	var after := state.preview(node)
	if after == RaidRules.DEAD:
		return 1 << 62  # Never walks into certain death.
	match state.level.kinds[node]:
		RaidLevel.Kind.ENEMY:
			return 1_000_000 + state.level.values[node]
		RaidLevel.Kind.DOOR:
			return 2_000_000
		RaidLevel.Kind.BOSS:
			return 3_000_000
		RaidLevel.Kind.TRAP_SUB, RaidLevel.Kind.TRAP_HALF:
			return 4_000_000 + (state.power - after)
	return node  # Pickups and walkways first, in id order.
