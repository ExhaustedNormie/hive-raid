class_name RaidRules
extends RefCounted
## Ruleset v1.0: what happens when the Marine enters a node.
##
## This is the single source of truth. RaidState (the game) and RaidSolver (the
## oracle) both call these functions, so they cannot drift apart.
## Integer math only: no floats, no clock, no RNG, no scene tree.

const DEAD := -1


## Power after entering a node, or DEAD if the Marine does not survive it.
static func power_after(kind: int, value: int, power: int, armor: int) -> int:
	match kind:
		RaidLevel.Kind.ENEMY, RaidLevel.Kind.BOSS:
			# Strictly greater wins. A tie kills the Marine.
			return power + value if power > value else DEAD
		RaidLevel.Kind.CRATE_ADD:
			return power + value
		RaidLevel.Kind.CRATE_MUL:
			return power * value
		RaidLevel.Kind.TRAP_SUB:
			var penalty := value >> 1 if armor > 0 else value
			return power - penalty if power > penalty else DEAD
		RaidLevel.Kind.TRAP_HALF:
			if armor > 0:
				return power
			return power >> 1 if power > 1 else DEAD
	return power  # EMPTY, KEY, DOOR, ARMOR


## Armor charges after entering a node. Any trap spends one charge.
static func armor_after(kind: int, armor: int) -> int:
	match kind:
		RaidLevel.Kind.ARMOR:
			return armor + 1
		RaidLevel.Kind.TRAP_SUB, RaidLevel.Kind.TRAP_HALF:
			return armor - 1 if armor > 0 else 0
	return armor


## Resolved nodes the Marine can walk to from `pos` without entering anything new.
static func reachable_mask(level: RaidLevel, pos: int, resolved: int) -> int:
	if level.is_symmetric:
		return resolved  # Two-way edges: every cleared node stays reachable.
	var reach := 1 << pos
	var todo := reach
	while todo != 0:
		var grown := 0
		var bits := todo
		var i := 0
		while bits != 0:
			if bits & 1:
				grown |= level.out_mask[i]
			bits >>= 1
			i += 1
		todo = grown & resolved & ~reach
		reach |= todo
	return reach


## Unresolved nodes one step away from the reachable set.
static func frontier_mask(level: RaidLevel, reach: int, resolved: int) -> int:
	var out := 0
	var bits := reach
	var i := 0
	while bits != 0:
		if bits & 1:
			out |= level.out_mask[i]
		bits >>= 1
		i += 1
	return out & ~resolved


## False only for a DOOR whose KEY has not been picked up yet.
static func is_unlocked(level: RaidLevel, node: int, resolved: int) -> bool:
	var need := level.requires[node]
	return (resolved & need) == need


## The share metric: floor(player / max * 100), as exact integer math.
static func score_percent(player_score: int, best_score: int) -> int:
	if player_score <= 0 or best_score <= 0:
		return 0
	@warning_ignore("integer_division")
	return mini(100, player_score * 100 / best_score)
