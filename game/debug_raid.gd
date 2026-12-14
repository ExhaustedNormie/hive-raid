extends Control
## Week 1 placeholder view: today's Daily Raid as flat shapes, playable by tap.
##
## It exists for two jobs: prove the web build on real phones, and show how
## long generate + solve takes on the device. Replace it in Week 2.
##
## Presentation only. Every rule lives in res://core: this script asks
## RaidState what is legal and what happened, then draws the answer.

const ROOM := Vector2(150, 96)
const SPACING := Vector2(200, 170)

const COLOR_BG := Color("14161c")
const COLOR_WALKWAY := Color("3a4152")
const COLOR_TEXT := Color("f2f4f8")
const COLOR_DIM := Color("8a93a6")
const COLOR_LEGAL := Color("ffffff")
const COLOR_MARINE := Color("ffd23f")
const COLOR_CLEARED := Color("252a35")
const ROOM_COLORS := {
	RaidLevel.Kind.EMPTY: Color("252a35"),
	RaidLevel.Kind.ENEMY: Color("a8362f"),
	RaidLevel.Kind.BOSS: Color("6d3aa8"),
	RaidLevel.Kind.KEY: Color("2c66a8"),
	RaidLevel.Kind.DOOR: Color("2c66a8"),
	RaidLevel.Kind.TRAP_SUB: Color("b96a22"),
	RaidLevel.Kind.TRAP_HALF: Color("b96a22"),
	RaidLevel.Kind.CRATE_ADD: Color("2b8554"),
	RaidLevel.Kind.CRATE_MUL: Color("2b8554"),
	RaidLevel.Kind.ARMOR: Color("23808a"),
}

var _level: RaidLevel
var _state: RaidState
var _best := 0
var _date := ""
var _raid_number := 0
var _build_ms := 0
var _font: Font


func _ready() -> void:
	_font = ThemeDB.fallback_font
	# The only place the clock is read. Core gets the result as plain values.
	_date = DailyRaid.date_from_unix(int(Time.get_unix_time_from_system()))
	_raid_number = DailyRaid.raid_number(_date)
	var started := Time.get_ticks_msec()
	_level = RaidGenerator.generate(DailyRaid.seed_for_date(_date))
	_best = RaidSolver.solve(_level).max_score
	_build_ms = Time.get_ticks_msec() - started
	_state = RaidState.new(_level)
	resized.connect(queue_redraw)


func _gui_input(event: InputEvent) -> void:
	# Touch arrives as mouse events (emulate_mouse_from_touch is on by default).
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_tap(event.position)


func _tap(at: Vector2) -> void:
	if _state.status != RaidState.Status.ACTIVE:
		_state = RaidState.new(_level)  # Debug convenience: tap anywhere to retry.
	else:
		for node in _state.legal_moves():
			if _room_rect(node).grow(12).has_point(at):
				_state.move_to(node)
				break
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), COLOR_BG)
	for edge in _level.edge_list():
		draw_line(_room_center(edge.x), _room_center(edge.y), COLOR_WALKWAY, 8.0)

	var legal := _state.legal_moves()
	for node in _level.node_count():
		var rect := _room_rect(node)
		var cleared := _state.is_resolved(node)
		draw_rect(rect, COLOR_CLEARED if cleared else ROOM_COLORS[_level.kinds[node]])
		if legal.has(node):
			draw_rect(rect.grow(6), COLOR_LEGAL, false, 6.0)
		if node == _state.pos:
			draw_rect(rect.grow(-8), COLOR_MARINE, false, 6.0)
		if node == _level.entry or not cleared:
			_text(_level.label(node), rect.get_center(), 34, COLOR_TEXT)

	var middle := size.x * 0.5
	_text("DAILY RAID #%d   %s UTC" % [_raid_number, _date], Vector2(middle, 70), 30, COLOR_DIM)
	_text("POWER %d      ARMOR %d" % [_state.power, _state.armor], Vector2(middle, 135), 46, COLOR_MARINE)
	match _state.status:
		RaidState.Status.WON:
			_text("RAID CLEARED: %d%% OPTIMAL POWER" % _state.score_percent(_best),
					Vector2(middle, 205), 34, COLOR_TEXT)
			_text("tap to retry", Vector2(middle, 250), 26, COLOR_DIM)
		RaidState.Status.LOST:
			_text("KIA", Vector2(middle, 205), 34, Color("ff5a4f"))
			_text("tap to retry", Vector2(middle, 250), 26, COLOR_DIM)
		_:
			_text("tap a white-outlined room", Vector2(middle, 205), 26, COLOR_DIM)
	_text("max %d   ·   generate + solve %d ms   ·   %d nodes" % [_best, _build_ms, _level.node_count()],
			Vector2(middle, size.y - 50), 22, COLOR_DIM)


func _room_center(node: int) -> Vector2:
	var cell := _level.cells[node]
	var left := size.x * 0.5 - (RaidGenerator.COLS - 1) * SPACING.x * 0.5
	return Vector2(left + cell.x * SPACING.x, size.y - 200.0 - cell.y * SPACING.y)


func _room_rect(node: int) -> Rect2:
	return Rect2(_room_center(node) - ROOM * 0.5, ROOM)


func _text(text: String, center: Vector2, font_size: int, color: Color) -> void:
	var width := 700.0
	var origin := Vector2(center.x - width * 0.5, center.y + font_size * 0.35)
	draw_string(_font, origin, text, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, color)
