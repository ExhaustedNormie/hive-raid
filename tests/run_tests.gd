extends SceneTree
## Headless test runner for res://core. No scene, no window, no addons.
##
##   godot --headless --path . --script tests/run_tests.gd
##
## Exit code 0 = all green, 1 = at least one failure. Run it before every commit.

const Kind := RaidLevel.Kind
const DEAD := RaidRules.DEAD

## Launch-day raid snapshot. If this test fails you changed generator output:
## either revert, or bump RaidGenerator.GEN_VERSION and re-record on purpose
## (every archived daily changes with it).
const GOLDEN_SEED := 20270116
const GOLDEN_MAX_SCORE := 228
const GOLDEN_SHA256 := "510f2e52b665f57c0ffe12523ae6835838543ba169c35a6246ad945f97532b77"

var _checks := 0
var _failures := 0
var _section := ""


func _init() -> void:
	var started := Time.get_ticks_msec()
	_run("rules", _test_rules)
	_run("state", _test_state)
	_run("solver: known answers", _test_solver_known)
	_run("solver: one-way edges", _test_solver_one_way)
	_run("solver vs brute force", _test_solver_vs_brute_force)
	_run("generator", _test_generator)
	_run("golden seed", _test_golden)
	_run("daily raid", _test_daily)
	print("\n%d checks, %d failed, %d ms" % [_checks, _failures, Time.get_ticks_msec() - started])
	quit(1 if _failures > 0 else 0)


# --- Tiny harness ------------------------------------------------------------

func _run(title: String, body: Callable) -> void:
	_section = title
	var before := _failures
	var started := Time.get_ticks_msec()
	# A script error aborts the test function and returns null instead of true.
	# Without this check a crashed test would look like a pass.
	var finished: Variant = body.call()
	if finished != true:
		_failures += 1
		printerr("  FAIL [%s] aborted by a script error" % title)
	var verdict := "ok" if _failures == before else "FAILED"
	print("%-28s %s  (%d ms)" % [title, verdict, Time.get_ticks_msec() - started])


func _check(passed: bool, what: String) -> void:
	_checks += 1
	if not passed:
		_failures += 1
		printerr("  FAIL [%s] %s" % [_section, what])


func _eq(actual: Variant, expected: Variant, what: String) -> void:
	_check(actual == expected, "%s: expected %s, got %s" % [what, expected, actual])


# --- Rules -------------------------------------------------------------------

func _test_rules() -> bool:
	_eq(RaidRules.power_after(Kind.ENEMY, 9, 10, 0), 19, "kill and absorb a weaker alien")
	_eq(RaidRules.power_after(Kind.ENEMY, 10, 10, 0), DEAD, "a tie kills the Marine")
	_eq(RaidRules.power_after(Kind.ENEMY, 11, 10, 0), DEAD, "a stronger alien kills the Marine")
	_eq(RaidRules.power_after(Kind.BOSS, 30, 31, 0), 61, "boss biomass counts")
	_eq(RaidRules.power_after(Kind.BOSS, 31, 31, 0), DEAD, "boss tie is a loss")
	_eq(RaidRules.power_after(Kind.CRATE_ADD, 5, 10, 0), 15, "+X crate")
	_eq(RaidRules.power_after(Kind.CRATE_MUL, 2, 10, 0), 20, "x2 stim")
	_eq(RaidRules.power_after(Kind.TRAP_SUB, 4, 10, 0), 6, "-X trap")
	_eq(RaidRules.power_after(Kind.TRAP_SUB, 5, 10, 1), 8, "armor halves -X, rounded down")
	_eq(RaidRules.power_after(Kind.TRAP_SUB, 10, 10, 0), DEAD, "a trap that drains to zero kills")
	_eq(RaidRules.power_after(Kind.TRAP_SUB, 10, 10, 1), 5, "armor saves the Marine from that trap")
	_eq(RaidRules.power_after(Kind.TRAP_HALF, 2, 11, 0), 5, "halving rounds down")
	_eq(RaidRules.power_after(Kind.TRAP_HALF, 2, 1, 0), DEAD, "halving 1 kills")
	_eq(RaidRules.power_after(Kind.TRAP_HALF, 2, 11, 1), 11, "armor negates the halving trap")
	_eq(RaidRules.power_after(Kind.KEY, 1, 10, 0), 10, "keys do not change Power")
	_eq(RaidRules.armor_after(Kind.ARMOR, 0), 1, "armor pickup adds a charge")
	_eq(RaidRules.armor_after(Kind.TRAP_HALF, 1), 0, "a trap spends a charge")
	_eq(RaidRules.armor_after(Kind.TRAP_SUB, 0), 0, "no charge to spend")
	_eq(RaidRules.armor_after(Kind.ENEMY, 1), 1, "fights do not spend armor")
	_eq(RaidRules.score_percent(94, 100), 94, "percent")
	_eq(RaidRules.score_percent(72, 84), 85, "percent floors")
	_eq(RaidRules.score_percent(47, 50), 94, "percent has no float drift")
	_eq(RaidRules.score_percent(84, 84), 100, "optimal is 100")
	_eq(RaidRules.score_percent(0, 84), 0, "a dead Marine scores 0")
	return true


# --- State -------------------------------------------------------------------

func _test_state() -> bool:
	# Fallback raid: entry 0; +5 crate 1; x2 stim 2; alien(12) 3; boss(30) 4 behind the alien.
	var level := RaidGenerator.fallback_level()
	_eq(level.validate().size(), 0, "fallback raid is well-formed")
	var state := RaidState.new(level)
	_eq(Array(state.legal_moves()), [1, 2, 3], "opening moves")
	_check(not state.move_to(4), "boss is not reachable past a living alien")
	_check(state.move_to(1), "take the crate")
	_eq(state.power, 15, "power after crate")
	_check(state.move_to(3), "kill the alien")
	_eq(state.power, 27, "power after alien")
	_eq(Array(state.path_to(2)), [3, 0, 2], "walk back through cleared rooms")
	_check(state.move_to(2), "take the stim last")
	_eq(state.power, 54, "power after stim")
	_check(state.move_to(4), "fight the boss")
	_eq(state.status, RaidState.Status.WON, "raid cleared")
	_eq(state.power, 84, "final power")
	_eq(state.score_percent(84), 100, "optimal run scores 100")
	_eq(Array(state.history), [1, 3, 2, 4], "history records the order")
	_check(not state.move_to(2), "no moves after the raid ends")

	# Walking into a stronger alien is legal and fatal.
	var rush := RaidState.new(level)
	_eq(rush.preview(3), DEAD, "preview warns that the alien (12) beats 10 Power")
	_check(rush.move_to(3), "the fatal tap is still a legal move")
	_eq(rush.status, RaidState.Status.LOST, "10 Power into a 12 alien is death")
	_eq(rush.power, 0, "a dead Marine has no Power")
	_eq(rush.score_percent(84), 0, "a lost raid scores 0")

	# Winning with a worse order scores below 100.
	var sloppy := RaidSolver.replay(level, PackedInt32Array([2, 1, 3, 4]))
	_eq(sloppy.status, RaidState.Status.WON, "stim-first still wins")
	_eq(sloppy.power, 67, "stim-first final power")
	_eq(sloppy.score_percent(84), 79, "stim-first share score")

	# Door + key.
	var vault := RaidLevel.new()
	vault.entry = vault.add_node(Kind.EMPTY)
	var door := vault.add_node(Kind.DOOR, 1)
	var core := vault.add_node(Kind.BOSS, 5)
	var key := vault.add_node(Kind.KEY, 1)
	vault.add_edge(vault.entry, door)
	vault.add_edge(door, core)
	vault.add_edge(vault.entry, key)
	vault.seal()
	_eq(vault.validate().size(), 0, "door raid is well-formed")
	var heist := RaidState.new(vault)
	_eq(Array(heist.legal_moves()), [key], "a locked door cannot be tapped")
	_check(not heist.has_key(1), "no key yet")
	heist.move_to(key)
	_check(heist.has_key(1), "key picked up")
	_eq(Array(heist.legal_moves()), [door], "door opens with the key")
	heist.move_to(door)
	heist.move_to(core)
	_eq(heist.status, RaidState.Status.WON, "door raid cleared")
	_eq(heist.power, 15, "door raid final power")

	# A one-way drop into a dead end strands the Marine.
	var pit := RaidLevel.new()
	pit.entry = pit.add_node(Kind.EMPTY)
	var hole := pit.add_node(Kind.EMPTY)
	var far := pit.add_node(Kind.BOSS, 1)
	pit.add_edge(pit.entry, hole, false)
	pit.add_edge(pit.entry, far)
	pit.seal()
	var fall := RaidState.new(pit)
	fall.move_to(hole)
	_eq(fall.status, RaidState.Status.LOST, "stranded counts as a lost raid")
	return true


# --- Solver ------------------------------------------------------------------

func _test_solver_known() -> bool:
	var level := RaidGenerator.fallback_level()
	var result := RaidSolver.solve(level)
	_check(result.solvable, "fallback raid is solvable")
	_eq(result.max_score, 84, "MaxScore: crate, alien, stim last, boss")
	_eq(Array(result.route), [1, 3, 2, 4], "optimal route")
	_eq(RaidSolver.replay(level, result.route).power, 84, "route replays to MaxScore")
	_eq(RaidSolver.greedy_score(level), 72, "obvious play takes the stim too early")
	_eq(level.max_score, 84, "cached max_score matches")

	# Unsolvable: the boss is stronger than anything the Marine can become.
	var wall := RaidLevel.new()
	wall.entry = wall.add_node(Kind.EMPTY)
	var titan := wall.add_node(Kind.BOSS, 999)
	wall.add_edge(wall.entry, titan)
	wall.seal()
	var hopeless := RaidSolver.solve(wall)
	_check(not hopeless.solvable, "unbeatable boss is reported unsolvable")
	_eq(hopeless.max_score, 0, "unsolvable MaxScore is 0")
	return true


func _test_solver_one_way() -> bool:
	# entry <-> crate(+7); entry -> alien(5) is a one-way drop; alien <-> boss(12).
	# Dropping first forfeits the crate: 10+5+12 = 27. Crate first: 10+7+5+12 = 34.
	var level := RaidLevel.new()
	level.entry = level.add_node(Kind.EMPTY)
	var crate := level.add_node(Kind.CRATE_ADD, 7)
	var alien := level.add_node(Kind.ENEMY, 5)
	var boss := level.add_node(Kind.BOSS, 12)
	level.add_edge(level.entry, crate)
	level.add_edge(level.entry, alien, false)
	level.add_edge(alien, boss)
	level.seal()
	_check(not level.is_symmetric, "one-way edge is detected")
	var result := RaidSolver.solve(level)
	_eq(result.max_score, 34, "solver respects the point of no return")
	_eq(Array(result.route), [crate, alien, boss], "crate before the drop")
	_eq(_brute_force(RaidState.new(level)), 34, "brute force agrees")
	var dropped := RaidState.new(level)
	dropped.move_to(alien)
	_eq(Array(dropped.legal_moves()), [boss], "no way back up after the drop")
	return true


func _test_solver_vs_brute_force() -> bool:
	# Exhaustive search through the real RaidState on small towers. Uses raw
	# candidates (no quality gate) so harsh and odd raids are covered too, plus
	# a one-way variant of each so the position-tracking path is exercised.
	var compared := 0
	for seed_value in range(1, 61):
		var level := _first_candidate(seed_value, 3, 3)
		_eq(RaidSolver.solve(level).max_score, _brute_force(RaidState.new(level)),
				"seed %d (3x3)" % seed_value)
		var edges := level.edge_list()
		var cut := edges[seed_value % edges.size()]
		level.out_mask[cut.y] &= ~(1 << cut.x)  # keep a -> b, drop b -> a
		level.seal()
		_eq(RaidSolver.solve(level).max_score, _brute_force(RaidState.new(level)),
				"seed %d (3x3, one-way %d>%d)" % [seed_value, cut.x, cut.y])
		# Same tower again with a door, its key and an armor dropped on random
		# rooms (sometimes unwinnable on purpose: both sides must then say 0).
		var mutant := _first_candidate(seed_value, 3, 3)
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		var rooms: Array[int] = []
		for i in mutant.node_count():
			if i != mutant.entry and i != mutant.boss:
				rooms.append(i)
		RaidGenerator.shuffle(rooms, rng)
		mutant.kinds[rooms[0]] = Kind.KEY
		mutant.values[rooms[0]] = 1
		mutant.kinds[rooms[1]] = Kind.DOOR
		mutant.values[rooms[1]] = 1
		mutant.kinds[rooms[2]] = Kind.ARMOR
		mutant.seal()
		_eq(RaidSolver.solve(mutant).max_score, _brute_force(RaidState.new(mutant)),
				"seed %d (3x3 + door, key, armor)" % seed_value)
		compared += 3
	for seed_value in range(1, 9):
		var level := _first_candidate(seed_value, 2, 5)
		_eq(RaidSolver.solve(level).max_score, _brute_force(RaidState.new(level)),
				"seed %d (2x5)" % seed_value)
		compared += 1
	for seed_value in range(1, 4):
		var level := _first_candidate(seed_value, 3, 4)
		_eq(RaidSolver.solve(level).max_score, _brute_force(RaidState.new(level)),
				"seed %d (3x4)" % seed_value)
		compared += 1
	print("  compared %d raids against exhaustive search" % compared)
	return true


func _first_candidate(seed_value: int, cols: int, tiers: int) -> RaidLevel:
	for attempt in 50:
		var level := RaidGenerator.candidate(seed_value, attempt, cols, tiers)
		if level != null:
			return level
	return RaidGenerator.fallback_level(seed_value)


## Best final Power over every legal order of moves, 0 if no order wins.
func _brute_force(state: RaidState) -> int:
	var best := 0
	for node in state.legal_moves():
		var next := state.clone()
		next.move_to(node)
		if next.status == RaidState.Status.WON:
			best = maxi(best, next.power)
		elif next.status == RaidState.Status.ACTIVE:
			best = maxi(best, _brute_force(next))
	return best


# --- Generator ---------------------------------------------------------------

func _test_generator() -> bool:
	var first := JSON.stringify(RaidGenerator.generate(20270116).to_dict())
	var again := JSON.stringify(RaidGenerator.generate(20270116).to_dict())
	var other := JSON.stringify(RaidGenerator.generate(20270117).to_dict())
	_eq(first, again, "same seed, same raid")
	_check(first != other, "different seed, different raid")

	var fallbacks := 0
	var worst_ms := 0
	var worst_states := 0
	var total_attempts := 0
	var count := 150
	for i in count:
		var seed_value := 20270116 + i
		var started := Time.get_ticks_msec()
		var level := RaidGenerator.generate(seed_value)
		var result := RaidSolver.solve(level)
		worst_ms = maxi(worst_ms, Time.get_ticks_msec() - started)
		worst_states = maxi(worst_states, result.states)
		total_attempts += level.gen_attempt + 1
		if level.is_fallback:
			fallbacks += 1
		_eq(level.validate().size(), 0, "seed %d is well-formed" % seed_value)
		_check(level.node_count() <= RaidLevel.MAX_NODES, "seed %d fits the bitmask" % seed_value)
		_check(result.solvable, "seed %d is solvable" % seed_value)
		_eq(result.max_score, level.max_score, "seed %d cached MaxScore" % seed_value)
		_eq(RaidSolver.replay(level, result.route).power, result.max_score,
				"seed %d route replays to MaxScore" % seed_value)
		var obvious := RaidRules.score_percent(RaidSolver.greedy_score(level), result.max_score)
		_check(obvious <= RaidGenerator.GREEDY_PCT_MAX, "seed %d has a real decision" % seed_value)
	_eq(fallbacks, 0, "no seed fell back to the hand-made raid")
	print("  %d raids: %.1f attempts each, worst generate+solve %d ms, worst %d states" % [
		count, float(total_attempts) / count, worst_ms, worst_states])

	# JSON round trip (what the bake tool writes and the game will read).
	var level := RaidGenerator.generate(20270116)
	var parsed: Variant = JSON.parse_string(JSON.stringify(level.to_dict()))
	_check(parsed is Dictionary, "level JSON parses")
	var restored := RaidLevel.from_dict(parsed)
	_eq(JSON.stringify(restored.to_dict()), JSON.stringify(level.to_dict()), "round trip is lossless")
	_eq(RaidSolver.solve(restored).max_score, level.max_score, "restored raid solves the same")
	return true


func _test_golden() -> bool:
	var level := RaidGenerator.generate(GOLDEN_SEED)
	var digest := JSON.stringify(level.to_dict()).sha256_text()
	if GOLDEN_SHA256 == "":
		print("  golden not recorded yet: max_score=%d sha256=%s" % [level.max_score, digest])
		return true
	_eq(level.max_score, GOLDEN_MAX_SCORE, "launch-day MaxScore")
	_eq(digest, GOLDEN_SHA256, "launch-day raid is byte-identical")
	return true


# --- Daily raid --------------------------------------------------------------

func _test_daily() -> bool:
	var launch := 1800057600  # 2027-01-16T00:00:00Z
	_eq(DailyRaid.date_from_unix(launch), "2027-01-16", "launch instant")
	_eq(DailyRaid.date_from_unix(launch - 1), "2027-01-15", "one second earlier is still the 15th (UTC)")
	_eq(DailyRaid.raid_number("2027-01-16"), 1, "launch day is raid #1")
	_eq(DailyRaid.raid_number("2027-01-17"), 2, "next day is raid #2")
	_eq(DailyRaid.raid_number("2028-01-16"), 366, "one year in")
	_eq(DailyRaid.raid_number("2026-12-14"), -32, "pre-launch dates are zero or negative")
	_eq(DailyRaid.seed_for_date("2027-01-16"), 20270116, "date seed")
	_eq(DailyRaid.seconds_until_next(launch), 86400, "a full day at midnight")
	_eq(DailyRaid.seconds_until_next(launch + 86399), 1, "one second before rollover")
	_check(DailyRaid.share_text(1, 94, true).contains("94% Optimal Power"), "share text has the score")
	_check(DailyRaid.share_text(1, 94, true).ends_with(DailyRaid.SITE), "share text ends with the site")
	return true


