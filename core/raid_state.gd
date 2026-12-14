class_name RaidState
extends RefCounted
## One run through a RaidLevel: where the Marine is, what has been resolved,
## and what the player may tap next. All outcomes come from RaidRules.
##
## The presentation layer talks to this class only:
##   legal_moves()  -> which nodes to highlight
##   preview(node)  -> what a tap would do (RaidRules.DEAD if it kills)
##   path_to(node)  -> nodes to walk through for the move animation
##   move_to(node)  -> commit the tap

enum Status { ACTIVE, WON, LOST }

var level: RaidLevel
var pos: int
var power: int
var armor: int = 0
var resolved: int = 0  ## Bitmask of nodes already entered (the entry counts).
var status: int = Status.ACTIVE
var history: PackedInt32Array = PackedInt32Array()  ## Nodes in the order they were entered.


func _init(p_level: RaidLevel) -> void:
	level = p_level
	pos = level.entry
	power = level.start_power
	resolved = 1 << level.entry


func clone() -> RaidState:
	var copy := RaidState.new(level)
	copy.pos = pos
	copy.power = power
	copy.armor = armor
	copy.resolved = resolved
	copy.status = status
	copy.history = history.duplicate()
	return copy


func is_resolved(node: int) -> bool:
	return ((resolved >> node) & 1) == 1


func has_key(key_id: int) -> bool:
	for i in level.node_count():
		if level.kinds[i] == RaidLevel.Kind.KEY and level.values[i] == key_id:
			return is_resolved(i)
	return false


## Unresolved nodes next to somewhere the Marine can stand, locked doors included.
func frontier_mask() -> int:
	var reach := RaidRules.reachable_mask(level, pos, resolved)
	return RaidRules.frontier_mask(level, reach, resolved)


func can_enter(node: int) -> bool:
	if status != Status.ACTIVE or node < 0 or node >= level.node_count():
		return false
	if ((frontier_mask() >> node) & 1) == 0:
		return false
	return RaidRules.is_unlocked(level, node, resolved)


## Every node the player may tap right now. Lethal taps are legal: the numbers
## are on screen and walking into a stronger alien is the player's call.
func legal_moves() -> PackedInt32Array:
	var out := PackedInt32Array()
	if status != Status.ACTIVE:
		return out
	var frontier := frontier_mask()
	var node := 0
	while frontier != 0:
		if frontier & 1 and RaidRules.is_unlocked(level, node, resolved):
			out.append(node)
		frontier >>= 1
		node += 1
	return out


## Power the Marine would have after entering `node`, or RaidRules.DEAD.
func preview(node: int) -> int:
	return RaidRules.power_after(level.kinds[node], level.values[node], power, armor)


## Walk route from the current position to a frontier node, both ends included.
## Empty if the node cannot be reached. For animation only.
func path_to(node: int) -> PackedInt32Array:
	var prev := PackedInt32Array()
	prev.resize(level.node_count())
	prev.fill(-1)
	var queue: Array[int] = [pos]
	var seen := 1 << pos
	var head := 0
	while head < queue.size():
		var cur := queue[head]
		head += 1
		for nxt in level.neighbors(cur):
			if (seen >> nxt) & 1:
				continue
			if nxt != node and not is_resolved(nxt):
				continue
			seen |= 1 << nxt
			prev[nxt] = cur
			if nxt == node:
				var path: Array[int] = [node]
				while path[-1] != pos:
					path.append(prev[path[-1]])
				path.reverse()
				return PackedInt32Array(path)
			queue.append(nxt)
	return PackedInt32Array()


## Enters `node` and applies its effect. Returns false if the tap is not legal.
func move_to(node: int) -> bool:
	if not can_enter(node):
		return false
	var kind := level.kinds[node]
	var result := RaidRules.power_after(kind, level.values[node], power, armor)
	armor = RaidRules.armor_after(kind, armor)
	resolved |= 1 << node
	pos = node
	history.append(node)
	if result == RaidRules.DEAD:
		power = 0
		status = Status.LOST
	elif kind == RaidLevel.Kind.BOSS:
		power = result
		status = Status.WON
	else:
		power = result
		if legal_moves().is_empty():
			status = Status.LOST  # Stranded: nothing left that can be entered.
	return true


## Share-screen percentage against the solver's MaxScore. 0 unless the raid was won.
func score_percent(best_score: int) -> int:
	if status != Status.WON:
		return 0
	return RaidRules.score_percent(power, best_score)
