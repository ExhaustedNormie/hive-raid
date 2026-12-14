extends SceneTree
## Preview (and optionally bake) upcoming Daily Raids from the terminal.
##
##   godot --headless --path . --script tools/daily_tool.gd -- --from=2027-01-16 --days=30
##   godot --headless --path . --script tools/daily_tool.gd -- --from=2027-01-16 --days=7 --verbose
##   godot --headless --path . --script tools/daily_tool.gd -- --from=2027-01-16 --days=60 --bake
##
## --verbose  print each tower, its optimal route and the obvious-play score
## --bake     also write data/daily/<date>.json (level + MaxScore) for the game
##            to load, so a later generator change cannot alter a published day


func _init() -> void:
	var from_date := "2027-01-16"
	var days := 14
	var verbose := false
	var bake := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--from="):
			from_date = arg.trim_prefix("--from=")
		elif arg.begins_with("--days="):
			days = int(arg.trim_prefix("--days="))
		elif arg == "--verbose":
			verbose = true
		elif arg == "--bake":
			bake = true

	if bake:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://data/daily"))
	var first_day := DailyRaid.day_index(from_date)
	var buckets := [0, 0, 0, 0, 0]  # obvious-play %: died, <60, 60-74, 75-84, 85+
	var lowest := 1 << 62
	var highest := 0
	print("date        raid   nodes  max   obvious  tries  optimal route")
	for offset in days:
		var date := DailyRaid.date_from_unix((first_day + offset) * DailyRaid.SECONDS_PER_DAY)
		var level := RaidGenerator.generate(DailyRaid.seed_for_date(date))
		var result := RaidSolver.solve(level)
		var obvious := RaidRules.score_percent(RaidSolver.greedy_score(level), result.max_score)
		lowest = mini(lowest, result.max_score)
		highest = maxi(highest, result.max_score)
		if obvious == 0:
			buckets[0] += 1
		elif obvious < 60:
			buckets[1] += 1
		elif obvious < 75:
			buckets[2] += 1
		elif obvious < 85:
			buckets[3] += 1
		else:
			buckets[4] += 1
		var steps := PackedStringArray()
		for node in result.route:
			steps.append(level.label(node))
		print("%s  #%-4d  %-5d  %-5d %3d%%     %-5d  %s%s" % [
			date, DailyRaid.raid_number(date), level.node_count(), result.max_score, obvious,
			level.gen_attempt + 1, " > ".join(steps), "  [FALLBACK]" if level.is_fallback else ""])
		if verbose:
			print(level.describe() + "\n")
		if bake:
			var file := FileAccess.open("res://data/daily/%s.json" % date, FileAccess.WRITE)
			file.store_string(JSON.stringify(level.to_dict(), "\t") + "\n")
			file.close()
	print("\n%d raids. MaxScore %d..%d. Obvious play: died %d, <60%% %d, 60-74%% %d, 75-84%% %d, 85%%+ %d" % [
		days, lowest, highest, buckets[0], buckets[1], buckets[2], buckets[3], buckets[4]])
	if bake:
		print("Baked to res://data/daily/")
	quit()
