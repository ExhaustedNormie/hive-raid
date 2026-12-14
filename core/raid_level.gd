class_name RaidLevel
extends RefCounted
## One Hive-Raid, as pure data: a directed graph of nodes.
##
## Build it with add_node() / add_edge(), then call seal() once. After that the
## level is read-only by convention: RaidState and RaidSolver never write to it.
## Nothing in here touches the scene tree, the clock, files or the global RNG.

enum Kind {
	EMPTY,      ## Walkway. Nothing happens.
	ENEMY,      ## value = N. Power > N: absorb (+N). Otherwise the Marine dies.
	BOSS,       ## value = B. Power > B: absorb (+B) and the Raid is cleared.
	KEY,        ## value = key id. Lets the Marine enter the DOOR with the same id.
	DOOR,       ## value = key id. Cannot be entered until the matching KEY is taken.
	TRAP_SUB,   ## value = X. Power -= X. Armor halves X (rounded down).
	TRAP_HALF,  ## Power = floor(Power / 2). Armor negates it.
	CRATE_ADD,  ## value = X. Power += X.
	CRATE_MUL,  ## value = M. Power *= M.
	ARMOR,      ## +1 armor charge. Each charge softens the next trap, then is spent.
}

const FORMAT_VERSION := 1
const MAX_NODES := 24  ## RaidSolver packs the visited set into a bitmask.
const DEFAULT_START_POWER := 10

# --- Identity / metadata -----------------------------------------------------
var level_seed: int = 0
var gen_version: int = 0
var gen_attempt: int = 0
var is_fallback: bool = false
var max_score: int = 0  ## Cached by the generator / bake tool. RaidSolver is the authority.

# --- Definition --------------------------------------------------------------
var start_power: int = DEFAULT_START_POWER
var entry: int = 0
var kinds: PackedInt32Array = PackedInt32Array()
var values: PackedInt32Array = PackedInt32Array()
var cells: Array[Vector2i] = []  ## Layout hint only: (column, tier). Rules never read it.
var out_mask: PackedInt64Array = PackedInt64Array()  ## out_mask[a] bit b set = edge a -> b.

# --- Derived by seal() -------------------------------------------------------
var boss: int = -1
var requires: PackedInt64Array = PackedInt64Array()  ## Nodes that must be resolved before entering.
var is_symmetric: bool = true  ## True when every edge is two-way (position stops mattering).


func node_count() -> int:
	return kinds.size()


func add_node(kind: int, value: int = 0, cell: Vector2i = Vector2i.ZERO) -> int:
	kinds.append(kind)
	values.append(value)
	cells.append(cell)
	out_mask.append(0)
	return kinds.size() - 1


func add_edge(a: int, b: int, two_way: bool = true) -> void:
	out_mask[a] |= 1 << b
	if two_way:
		out_mask[b] |= 1 << a


func has_edge(a: int, b: int) -> bool:
	return ((out_mask[a] >> b) & 1) == 1


## Nodes that can be entered from `a`, in ascending id order.
func neighbors(a: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for b in node_count():
		if has_edge(a, b):
			out.append(b)
	return out


## Every edge once, for drawing: Vector3i(a, b, 1 if two-way else 0).
func edge_list() -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	for a in node_count():
		for b in node_count():
			if not has_edge(a, b):
				continue
			if has_edge(b, a):
				if a < b:
					out.append(Vector3i(a, b, 1))
			else:
				out.append(Vector3i(a, b, 0))
	return out


## Computes the derived fields. Call once after the last add_node / add_edge.
func seal() -> RaidLevel:
	var n := node_count()
	requires.resize(n)
	requires.fill(0)
	boss = -1
	is_symmetric = true
	for i in n:
		if kinds[i] == Kind.BOSS:
			boss = i
		elif kinds[i] == Kind.DOOR:
			for k in n:
				if kinds[k] == Kind.KEY and values[k] == values[i]:
					requires[i] |= 1 << k
		for j in n:
			if has_edge(i, j) and not has_edge(j, i):
				is_symmetric = false
	return self


## Structural problems, empty when the level is well-formed. Solvability is
## RaidSolver's job, not this function's.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	var n := node_count()
	if n < 2 or n > MAX_NODES:
		problems.append("node count %d outside 2..%d" % [n, MAX_NODES])
		return problems
	if entry < 0 or entry >= n or kinds[entry] != Kind.EMPTY:
		problems.append("entry must be an EMPTY node")
	if start_power < 1:
		problems.append("start_power must be >= 1")
	var bosses := 0
	for i in n:
		if has_edge(i, i):
			problems.append("node %d links to itself" % i)
		match kinds[i]:
			Kind.BOSS:
				bosses += 1
				if values[i] < 0:
					problems.append("boss %d has a negative value" % i)
			Kind.ENEMY, Kind.TRAP_SUB, Kind.CRATE_ADD:
				if values[i] < 1:
					problems.append("node %d needs a value >= 1" % i)
			Kind.CRATE_MUL:
				if values[i] < 2:
					problems.append("multiplier %d must be >= 2" % i)
			Kind.KEY, Kind.DOOR:
				var partner := Kind.DOOR if kinds[i] == Kind.KEY else Kind.KEY
				var matches := 0
				for j in n:
					if kinds[j] == partner and values[j] == values[i]:
						matches += 1
				if matches != 1:
					problems.append("node %d: key id %d needs exactly one partner" % [i, values[i]])
	if bosses != 1:
		problems.append("need exactly one BOSS, found %d" % bosses)
	return problems


func to_dict() -> Dictionary:
	var names := Kind.keys()
	var nodes: Array = []
	for i in node_count():
		nodes.append({
			"kind": names[kinds[i]],
			"value": values[i],
			"cell": [cells[i].x, cells[i].y],
		})
	var edges: Array = []
	var one_way: Array = []
	for e in edge_list():
		if e.z == 1:
			edges.append([e.x, e.y])
		else:
			one_way.append([e.x, e.y])
	return {
		"format": FORMAT_VERSION,
		"seed": level_seed,
		"gen_version": gen_version,
		"start_power": start_power,
		"max_score": max_score,
		"entry": entry,
		"nodes": nodes,
		"edges": edges,
		"one_way": one_way,
	}


## Inverse of to_dict(). Accepts JSON-parsed data (numbers arrive as floats).
static func from_dict(data: Dictionary) -> RaidLevel:
	var names := Kind.keys()
	var level := RaidLevel.new()
	level.level_seed = int(data.get("seed", 0))
	level.gen_version = int(data.get("gen_version", 0))
	level.start_power = int(data.get("start_power", DEFAULT_START_POWER))
	level.max_score = int(data.get("max_score", 0))
	for node: Dictionary in data.get("nodes", []):
		var cell: Array = node.get("cell", [0, 0])
		var kind := maxi(names.find(str(node.get("kind", "EMPTY"))), 0)
		level.add_node(kind, int(node.get("value", 0)), Vector2i(int(cell[0]), int(cell[1])))
	level.entry = int(data.get("entry", 0))
	for pair: Array in data.get("edges", []):
		level.add_edge(int(pair[0]), int(pair[1]), true)
	for pair: Array in data.get("one_way", []):
		level.add_edge(int(pair[0]), int(pair[1]), false)
	return level.seal()


## Short text for a node, used by debug views and logs. Not localised.
func label(node: int) -> String:
	var value := values[node]
	match kinds[node]:
		Kind.ENEMY:
			return str(value)
		Kind.BOSS:
			return "BOSS %d" % value
		Kind.KEY:
			return "KEY"
		Kind.DOOR:
			return "DOOR"
		Kind.TRAP_SUB:
			return "-%d" % value
		Kind.TRAP_HALF:
			return "÷2"
		Kind.CRATE_ADD:
			return "+%d" % value
		Kind.CRATE_MUL:
			return "×%d" % value
		Kind.ARMOR:
			return "ARMOR"
	return "START" if node == entry else "·"


## Multi-line dump for the terminal: one row per tier (top tier first), then edges.
func describe() -> String:
	var lines := PackedStringArray()
	lines.append("Raid seed=%d gen=%d nodes=%d start=%d max=%d" % [
		level_seed, gen_version, node_count(), start_power, max_score])
	var top := 0
	var width := 0
	for cell in cells:
		top = maxi(top, cell.y)
		width = maxi(width, cell.x)
	for tier in range(top, -1, -1):
		var row := "  tier %d |" % tier
		for col in width + 1:
			var text := ""
			for i in node_count():
				if cells[i] == Vector2i(col, tier):
					text = "%d:%s" % [i, label(i)]
			row += " %-12s" % text
		lines.append(row)
	var links := PackedStringArray()
	for e in edge_list():
		links.append("%d%s%d" % [e.x, "-" if e.z == 1 else ">", e.y])
	lines.append("  edges: " + " ".join(links))
	return "\n".join(lines)
