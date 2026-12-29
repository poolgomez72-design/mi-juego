extends Control
## Menu de pausa / medio tiempo / final.
## Portada con marcador y tarjetas; cada opcion abre su propia ventana (ESC / B vuelve).

signal primary_pressed
signal camera_requested(mode: int)
signal rematch_requested
signal main_menu_requested
signal substitution_requested(starter_slot: int, bench_idx: int)

const UI := preload("res://scripts/ui/fifa_ui.gd")
const Hub := preload("res://scripts/ui/prematch_hub.gd")
const Ratings := preload("res://scripts/team_select.gd")
const SIZE := Vector2(1160, 640)
const PITCH_CARD := Vector2(88, 96)
const BENCH_CARD := Vector2(106, 122)
const MAX_SUBS := 5
const WARN := Color("ffb020")
const DANGER := Color("ff4d6d")
const POS_NAMES := {"GK": "POR", "DF": "DEF", "MF": "MED", "FW": "DEL"}
const POS_COLORS := {"GK": Color("ffb020"), "DF": Color("19e6ff"), "MF": Color("c6ff1a"), "FW": Color("ff4d6d")}

var players: Array[Player] = []

var _home: Control          # portada
var _window: Control        # ventana abierta (null = portada)
var _window_id := ""
var _last_card: Button
var _title := ""
var _primary_text := ""
var _kind := "pause"
# estado de la ventana de cambios
var _out_slot := -1
var _in_idx := -1
var _pitch: PitchView
var _bench_box: GridContainer
var _bench_title: Label
var _compare: Label
var _last_sub := ""
var _counter: Label

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.02, 0.06, 0.82)
	add_child(UI.full_rect(dim))
	visible = false

# ---------------------------------------------------------------- apertura
## primary: texto del boton principal ("" = no hay). kind: "pause", "break" o "end".
func open(title: String, primary: String, kind: String) -> void:
	_title = title
	_primary_text = primary.replace("\n", " ")
	_kind = kind
	_close_window(false)
	_build_home()
	visible = true

func is_window_open() -> bool:
	return visible and _window != null

func _process(_delta: float) -> void:
	# Se procesa despues del partido, asi ESC cierra la ventana sin reanudar.
	if is_window_open() and (Input.is_action_just_pressed("ui_cancel") or Input.is_action_just_pressed("pause")):
		_close_window(true)

## El que juega contra la CPU ve su equipo; con dos jugadores, el local.
func _side() -> int:
	return 1 if (GameData.human_side == 1 and not GameData.is_two_player) else 0

func _team_id(side: int) -> int:
	return GameData.home_team_id if side == 0 else GameData.away_team_id

func _team_name(side: int) -> String:
	return str(GameData.get_team(_team_id(side)).get("team_name", "?")).to_upper()

func _can_substitute() -> bool:
	return _kind != "end" and not GameData.is_ai_vs_ai and MatchState.subs_used[_side()] < MAX_SUBS and not players.is_empty()

# ---------------------------------------------------------------- portada
func _build_home() -> void:
	if _home != null:
		remove_child(_home)
		_home.queue_free()
	_home = _screen()
	var stadium := str(Hub.STADIUM_LABELS.get(GameData.selected_stadium, GameData.selected_stadium))
	_panel(_home, Rect2(0, 0, SIZE.x, 188), UI.PANEL, Color(1, 1, 1, 0.08))
	_text(_home, Rect2(0, 14, SIZE.x, 24), "%s   •   %s" % [stadium.to_upper(), _title], 16, UI.ACCENT)
	_add_scoreboard(_home, 44)

	var primary := _card(Rect2(0, 204, 420, 436), _primary_text if _primary_text != "" else "PARTIDO TERMINADO", "Volver a la cancha" if _kind == "pause" else "", "resume", true)
	primary.disabled = _primary_text == ""
	primary.focus_mode = Control.FOCUS_NONE if primary.disabled else Control.FOCUS_ALL
	primary.pressed.connect(func(): primary_pressed.emit())

	var subs := _card(Rect2(436, 204, 354, 210), "CAMBIOS", "%d de %d usados" % [MatchState.subs_used[_side()], MAX_SUBS], "subs")
	subs.disabled = not _can_substitute()
	subs.focus_mode = Control.FOCUS_NONE if subs.disabled else Control.FOCUS_ALL
	subs.pressed.connect(func(): _open_window("subs", subs))
	var stats := _card(Rect2(806, 204, 354, 210), "ESTADÍSTICAS", "Posesión, tiros y pases", "stats")
	stats.pressed.connect(func(): _open_window("stats", stats))
	var camera := _card(Rect2(436, 430, 354, 210), "CÁMARA", "Elegir la vista", "camera")
	camera.pressed.connect(func(): _open_window("camera", camera))
	var again := _card(Rect2(806, 430, 169, 210), "REINICIAR", "", "restart")
	again.pressed.connect(func(): _open_window("restart", again))
	var leave := _card(Rect2(991, 430, 169, 210), "SALIR", "", "exit")
	leave.pressed.connect(func(): _open_window("exit", leave))

	(stats if primary.disabled else primary).grab_focus.call_deferred()

func _add_scoreboard(parent: Control, y: float) -> void:
	for i in 2:
		var left := i == 0
		var flag := UI.picture(GameData.get_team_flag_texture(_team_id(i)), Vector2.ZERO)
		_place(parent, flag, Rect2(36 if left else SIZE.x - 156, y + 20, 120, 88))
		var name_label := _text(parent, Rect2(176 if left else 694, y + 36, 290, 56), _team_name(i), 32, UI.TEXT)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if left else HORIZONTAL_ALIGNMENT_LEFT
		var bar := ColorRect.new()
		bar.color = GameData.get_team_primary_color(_team_id(i))
		_place(parent, bar, Rect2(346 if left else 694, y + 96, 120, 5))
	_panel(parent, Rect2(486, y + 30, 188, 76), UI.DARK, UI.ACCENT)
	_text(parent, Rect2(486, y + 30, 188, 76), "%d  -  %d" % [MatchState.home_score, MatchState.away_score], 46, UI.TEXT)
	_text(parent, Rect2(486, y + 110, 188, 24), "MINUTO %d" % MatchState.get_display_minutes(), 18, UI.MUTED)

# ---------------------------------------------------------------- ventanas
func _open_window(id: String, from: Button) -> void:
	_last_card = from
	_window_id = id
	_home.visible = false
	_window = _screen()
	var titles := {"subs": "CAMBIOS", "stats": "ESTADÍSTICAS DEL PARTIDO", "camera": "CÁMARA", "restart": "REINICIAR PARTIDO", "exit": "SALIR DEL PARTIDO"}
	_panel(_window, Rect2(Vector2.ZERO, SIZE), Color("0b1128"), Color(1, 1, 1, 0.10))
	var accent := ColorRect.new()
	accent.color = UI.ACCENT
	_place(_window, accent, Rect2(24, 22, 6, 34))
	_text(_window, Rect2(44, 18, 700, 42), titles[id], 28, UI.TEXT).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var back := UI.button("‹  VOLVER", 16)
	_place(_window, back, Rect2(SIZE.x - 164, 18, 140, 42))
	back.pressed.connect(func(): _close_window(true))
	match id:
		"subs": _build_subs()
		"stats": _build_stats()
		"camera": _build_camera()
		"restart": _build_question("¿Reiniciar el partido?", "Se pierde el marcador actual.", "SÍ, REINICIAR", func(): rematch_requested.emit())
		"exit": _build_question("¿Salir del partido?", "El partido no se guarda.", "SÍ, SALIR", func(): main_menu_requested.emit())
	_window.modulate.a = 0.0
	_window.create_tween().tween_property(_window, "modulate:a", 1.0, 0.15)
	if id == "stats":
		back.grab_focus.call_deferred()

func _close_window(refocus: bool) -> void:
	if _window == null:
		return
	remove_child(_window)
	_window.queue_free()
	_window = null
	_window_id = ""
	if refocus:
		_build_home_keeping_focus()

## Reconstruye la portada (contador de cambios al dia) y vuelve a la misma tarjeta.
func _build_home_keeping_focus() -> void:
	var pos := _last_card.position if is_instance_valid(_last_card) else Vector2.ZERO
	_build_home()
	for c in _home.get_children():
		if c is Card and c.position == pos and not (c as Card).disabled:
			(c as Card).grab_focus.call_deferred()

# ---------------------------------------------------------------- cambios
func _build_subs() -> void:
	_out_slot = -1
	_in_idx = -1
	_last_sub = ""
	var side := _side()
	_counter = _text(_window, Rect2(700, 26, 280, 28), "", 16, UI.MUTED)
	_counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_text(_window, Rect2(24, 68, 736, 22), "TOCA UN TITULAR Y LUEGO UN SUPLENTE   •   %s  %s" % [_team_name(side), GameData.resolve_formation(side)], 15, UI.ACCENT).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT

	_pitch = PitchView.new()
	_pitch.side = side
	_pitch.players = players
	_pitch.picked.connect(func(slot: int):
		_out_slot = slot
		_refresh_subs()
		var first := _bench_box.get_child(0) if _bench_box.get_child_count() > 0 else null
		if _in_idx >= 0:
			_apply_sub.call_deferred()
		elif first != null:
			(first as Control).grab_focus()
	)
	_place(_window, _pitch, Rect2(24, 94, 736, 470))

	_panel(_window, Rect2(776, 68, 360, 496), Color("17306b"), Color(1, 1, 1, 0.12))
	_bench_title = _text(_window, Rect2(776, 72, 360, 34), "", 20, UI.TEXT)

	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_place(_window, scroll, Rect2(786, 110, 346, 446))
	_bench_box = GridContainer.new()
	_bench_box.columns = 3
	_bench_box.add_theme_constant_override("h_separation", 7)
	_bench_box.add_theme_constant_override("v_separation", 12)
	scroll.add_child(_bench_box)

	_panel(_window, Rect2(24, 572, SIZE.x - 48, 56), UI.PANEL_LIGHT, Color(1, 1, 1, 0.10))
	_compare = _text(_window, Rect2(44, 572, SIZE.x - 88, 56), "", 18, UI.TEXT)
	_compare.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_fill_bench()
	_refresh_subs()
	_pitch.focus_first.call_deferred()

func _roster() -> Array:
	return GameData.get_team(_team_id(_side())).get("players", [])

func _fill_bench() -> void:
	for c in _bench_box.get_children():
		_bench_box.remove_child(c)
		c.queue_free()
	var side := _side()
	var on_pitch: Array = []
	for p in players:
		if p.team_side == side:
			on_pitch.append(p.roster_slot)
	var roster := _roster()
	for idx in range(roster.size()):
		if idx in on_pitch or idx in MatchState.subbed_out[side]:
			continue
		var card := CardButton.new()
		card.record = roster[idx]
		card.roster_idx = idx
		card.team_id = _team_id(side)
		card.side = _side()
		card.number = int(roster[idx].get("shirt_number", idx + 1))
		card.size = BENCH_CARD
		card.custom_minimum_size = BENCH_CARD
		card.pressed.connect(func():
			_in_idx = idx
			_refresh_subs()
			if _out_slot >= 0:
				_apply_sub.call_deferred()
			else:
				_pitch.focus_first()
		)
		_bench_box.add_child(card)
	_bench_title.text = "SUPLENTES (%d)" % _bench_box.get_child_count()

func _starter(slot: int) -> Player:
	for p in players:
		if p.team_side == _side() and p.slot_index == slot:
			return p
	return null

func _refresh_subs() -> void:
	var used: int = MatchState.subs_used[_side()]
	_counter.text = "CAMBIOS  %d / %d" % [used, MAX_SUBS]
	_pitch.selected = _out_slot
	_pitch.refresh()
	for c in _bench_box.get_children():
		(c as CardButton).chosen = (c as CardButton).roster_idx == _in_idx
		(c as CardButton).queue_redraw()
	var text := "Toca un titular y un suplente: el cambio se hace al instante."
	var color := UI.TEXT
	if _out_slot >= 0:
		var out := _starter(_out_slot)
		text = "SALE: %d %s   ›   ahora toca al suplente que entra" % [out.shirt_number, out.player_name]
	elif _in_idx >= 0:
		var rec: Dictionary = _roster()[_in_idx]
		text = "ENTRA: %d %s   ›   ahora toca al titular que sale" % [int(rec.get("shirt_number", _in_idx + 1)), str(rec.get("name", ""))]
	elif _last_sub != "":
		text = _last_sub
		color = UI.ACCENT
	_compare.text = text
	_compare.add_theme_color_override("font_color", color)

## Se llama en cuanto hay un titular y un suplente elegidos: no hay boton de confirmar.
func _apply_sub() -> void:
	var out := _starter(_out_slot)
	if out == null or _in_idx < 0 or MatchState.subs_used[_side()] >= MAX_SUBS:
		return
	var rec: Dictionary = _roster()[_in_idx]
	# sin confirmacion no hay vuelta atras: no se permite cruzar arquero con jugador de campo
	if (str(rec.get("pos_group", "")) == "GK") != (out.role == Player.Role.GK):
		_out_slot = -1
		_in_idx = -1
		_refresh_subs()
		_compare.text = "El arquero solo se cambia por otro arquero."
		_compare.add_theme_color_override("font_color", WARN)
		_pitch.focus_first()
		return
	var slot := _out_slot
	var message := "CAMBIO HECHO:  sale %s, entra %s" % [out.player_name, str(rec.get("name", ""))]
	substitution_requested.emit(slot, _in_idx)
	_last_sub = message
	_out_slot = -1
	_in_idx = -1
	if MatchState.subs_used[_side()] >= MAX_SUBS:
		_close_window(true)
		return
	_fill_bench()
	_pitch.rebuild()
	_refresh_subs()
	_pitch.show_incoming(slot)

# ---------------------------------------------------------------- estadisticas / camara / preguntas
func _build_stats() -> void:
	_add_scoreboard(_window, 62)
	var colors := [GameData.get_team_primary_color(GameData.home_team_id), GameData.get_team_primary_color(GameData.away_team_id)]
	var diff := absf(colors[0].r - colors[1].r) + absf(colors[0].g - colors[1].g) + absf(colors[0].b - colors[1].b)
	if diff < 0.45:
		colors[1] = UI.CYAN if colors[0].get_luminance() > 0.5 else Color.WHITE
	var rows := [
		["Posesión %", MatchState.get_possession_percent(0), MatchState.get_possession_percent(1)],
		["Tiros", MatchState.shots[0], MatchState.shots[1]],
		["Tiros al arco", MatchState.shots_on_target[0], MatchState.shots_on_target[1]],
		["Pases completados", MatchState.passes_completed[0], MatchState.passes_completed[1]],
		["Atajadas", MatchState.gk_saves[0], MatchState.gk_saves[1]],
	]
	for i in rows.size():
		var bar := StatBar.new()
		bar.title = rows[i][0]
		bar.home = rows[i][1]
		bar.away = rows[i][2]
		bar.home_color = colors[0]
		bar.away_color = colors[1]
		_place(_window, bar, Rect2(180, 246 + i * 74, 800, 48))

func _build_camera() -> void:
	var cam := get_viewport().get_camera_3d() as BroadcastCamera
	var current: int = cam.mode if cam != null else 0
	var options := [["TRANSMISIÓN", "Vista lateral amplia, como en la tele", "cam0"], ["CERCANA", "Más cerca de la pelota", "cam1"], ["AÉREA", "Desde arriba, para ver los espacios", "cam2"]]
	for i in 3:
		var card := _card(Rect2(40 + i * 367, 160, 346, 340), options[i][0], options[i][1], options[i][2], false, _window)
		card.active = i == current
		card.pressed.connect(func():
			camera_requested.emit(i)
			_close_window(true)
		)
		if i == current:
			card.grab_focus.call_deferred()
	_text(_window, Rect2(0, 540, SIZE.x, 30), "La vista actual está marcada en verde", 16, UI.MUTED)

func _build_question(question: String, detail: String, yes_text: String, action: Callable) -> void:
	_text(_window, Rect2(0, 200, SIZE.x, 50), question, 38, UI.TEXT)
	_text(_window, Rect2(0, 260, SIZE.x, 30), detail, 18, UI.MUTED)
	var no := UI.button("NO, VOLVER", 20)
	_place(_window, no, Rect2(300, 350, 260, 64))
	no.pressed.connect(func(): _close_window(true))
	var yes := UI.button(yes_text, 20)
	yes.add_theme_stylebox_override("normal", UI.box(Color(DANGER, 0.25), DANGER, 2, 8, 10))
	_place(_window, yes, Rect2(600, 350, 260, 64))
	yes.pressed.connect(action)
	no.grab_focus.call_deferred()

# ---------------------------------------------------------------- construccion
func _screen() -> Control:
	var c := Control.new()
	add_child(c)
	c.set_anchors_preset(Control.PRESET_CENTER)
	c.offset_left = -SIZE.x * 0.5
	c.offset_right = SIZE.x * 0.5
	c.offset_top = -SIZE.y * 0.5
	c.offset_bottom = SIZE.y * 0.5
	return c

func _place(parent: Control, c: Control, r: Rect2) -> void:
	parent.add_child(c)
	c.position = r.position
	c.size = r.size

func _panel(parent: Control, r: Rect2, color: Color, border: Color) -> void:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", UI.box(color, border, 1, 12, 0))
	_place(parent, p, r)

func _text(parent: Control, r: Rect2, text: String, size_px: int, color: Color) -> Label:
	var l := UI.label(text, size_px, color, 0.5)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	_place(parent, l, r)
	return l

func _card(r: Rect2, title: String, subtitle: String, icon: String, primary: bool = false, parent: Control = null) -> Card:
	var card := Card.new()
	card.title = title
	card.subtitle = subtitle
	card.icon_kind = icon
	card.primary = primary
	_place(parent if parent != null else _home, card, r)
	return card


## Tarjeta grande con icono, titulo y descripcion.
class Card extends Button:
	var title := ""
	var subtitle := ""
	var icon_kind := ""
	var primary := false
	var active := false

	func _ready() -> void:
		var normal := UI.box(UI.PANEL_LIGHT, Color(1, 1, 1, 0.10), 1, 14, 0)
		if primary:
			normal = UI.box(Color("17306b"), UI.CYAN, 1, 14, 0)
		add_theme_stylebox_override("normal", normal)
		add_theme_stylebox_override("disabled", UI.box(Color(UI.PANEL_LIGHT, 0.4), Color.TRANSPARENT, 0, 14, 0))
		for k in ["hover", "pressed"]:
			add_theme_stylebox_override(k, UI.box(Color("24397a"), Color.TRANSPARENT, 0, 14, 0))
		add_theme_stylebox_override("focus", UI.box(Color.TRANSPARENT, UI.ACCENT, 4, 14, 0))
		mouse_entered.connect(func():
			if not disabled:
				grab_focus()
		)
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	func _draw() -> void:
		var alpha := 0.35 if disabled else 1.0
		var f := UI.font(0.8)
		var px := 24 if size.x < 200 else (38 if primary else 28)
		var base := size.y - (52.0 if subtitle != "" else 26.0)
		var width := size.x - 36
		draw_string(f, Vector2(20, base), title, HORIZONTAL_ALIGNMENT_LEFT, width, px, Color(UI.TEXT, alpha))
		if subtitle != "":
			draw_string(UI.font(0.3), Vector2(20, size.y - 22), subtitle, HORIZONTAL_ALIGNMENT_LEFT, width, 16, Color(UI.MUTED, alpha))
		if active:
			draw_rect(Rect2(20, 18, 64, 8), UI.ACCENT)
		var tint := Color(UI.ACCENT if (has_focus() or active) else UI.CYAN, alpha)
		var scale_f := 1.9 if primary or size.y > 300 else 1.0
		var center := Vector2(size.x * 0.5, (size.y - 80.0) * 0.5 + 10.0)
		draw_set_transform(center, 0.0, Vector2(scale_f, scale_f))
		_draw_icon(tint)
		draw_set_transform(Vector2.ZERO)

	func _draw_icon(col: Color) -> void:
		match icon_kind:
			"resume":
				draw_arc(Vector2.ZERO, 44.0, 0, TAU, 48, col, 5.0, true)
				draw_colored_polygon(PackedVector2Array([Vector2(-13, -22), Vector2(24, 0), Vector2(-13, 22)]), col)
			"subs":
				for s in [-1.0, 1.0]:
					var y: float = s * 14.0
					draw_line(Vector2(-28, y), Vector2(28, y), col, 7.0, true)
					draw_colored_polygon(PackedVector2Array([Vector2(-42 * s, y), Vector2(-24 * s, y - 14), Vector2(-24 * s, y + 14)]), col)
			"stats":
				for i in 3:
					var h: float = [30.0, 58.0, 44.0][i]
					draw_rect(Rect2(-32 + i * 24, 30 - h, 17, h), col)
			"camera":
				draw_rect(Rect2(-36, -20, 50, 40), col)
				draw_colored_polygon(PackedVector2Array([Vector2(14, 0), Vector2(40, -20), Vector2(40, 20)]), col)
			"restart":
				draw_arc(Vector2.ZERO, 28.0, -PI * 0.1, PI * 1.55, 40, col, 8.0, true)
				draw_colored_polygon(PackedVector2Array([Vector2(2, -42), Vector2(24, -28), Vector2(2, -14)]), col)
			"exit":
				draw_polyline(PackedVector2Array([Vector2(2, -30), Vector2(-30, -30), Vector2(-30, 30), Vector2(2, 30)]), col, 7.0, true)
				draw_line(Vector2(-10, 0), Vector2(22, 0), col, 7.0, true)
				draw_colored_polygon(PackedVector2Array([Vector2(36, 0), Vector2(18, -15), Vector2(18, 15)]), col)
			"cam0", "cam1", "cam2":
				# cancha vista segun cada camara
				var top: float = {"cam0": 38.0, "cam1": 26.0, "cam2": 52.0}[icon_kind]
				var h: float = {"cam0": 24.0, "cam1": 30.0, "cam2": 40.0}[icon_kind]
				var bottom := 68.0 if icon_kind == "cam1" else 56.0
				var q := PackedVector2Array([Vector2(-top, -h), Vector2(top, -h), Vector2(bottom, h), Vector2(-bottom, h)])
				draw_colored_polygon(q, Color("2f7d32"))
				q.append(q[0])
				draw_polyline(q, col, 2.5, true)
				draw_line(Vector2(0, -h), Vector2(0, h), Color(1, 1, 1, 0.6), 1.5, true)
				draw_circle(Vector2.ZERO, 9.0 if icon_kind == "cam1" else 5.0, Color.WHITE)


## Cancha con los once; cada camiseta es un boton.
class PitchView extends Control:
	signal picked(slot: int)
	var players: Array[Player] = []
	var side := 0
	var selected := -1
	var _spots: Array[CardButton] = []

	func _ready() -> void:
		resized.connect(_layout)
		rebuild()

	func rebuild() -> void:
		for old in _spots:
			remove_child(old)
			old.queue_free()
		_spots.clear()
		var form: Array = MatchManager.FORMATION_TEMPLATES.get(GameData.resolve_formation(side), MatchManager.FORMATION_TEMPLATES["4-4-2"])
		var tid := GameData.home_team_id if side == 0 else GameData.away_team_id
		var mine: Array = players.filter(func(p): return is_instance_valid(p) and p.team_side == side)
		var roster: Array = GameData.get_team(tid).get("players", [])
		# una fila por linea, asi las cartas no se tapan
		var rows := {Player.Role.GK: 0.88, Player.Role.DF: 0.625, Player.Role.MF: 0.375, Player.Role.FW: 0.12}
		# de atras hacia adelante para que los de abajo queden encima
		mine.sort_custom(func(a, b): return float(form[a.slot_index % form.size()]["x"]) > float(form[b.slot_index % form.size()]["x"]))
		for p: Player in mine:
			var slot: Dictionary = form[p.slot_index % form.size()]
			var v: float = rows[slot["role"]]
			var u := clampf(0.5 + float(slot["z"]) / 58.0, 0.09, 0.91)
			var b := CardButton.new()
			b.roster_idx = p.roster_slot
			b.team_id = tid
			b.number = p.shirt_number
			b.side = side
			b.player = p
			if p.roster_slot >= 0 and p.roster_slot < roster.size():
				b.record = roster[p.roster_slot]
			b.size = PITCH_CARD
			b.uv = Vector2(u, v)
			b.disabled = p.is_sent_off
			b.pressed.connect(func(): picked.emit(p.slot_index))
			add_child(b)
			_spots.append(b)
		_layout()

	# La cancha recibe su tamaño despues de entrar al arbol: recolocar al cambiar.
	func _layout() -> void:
		for b in _spots:
			b.position = _at(b.uv.x, b.uv.y) - PITCH_CARD * 0.5
		queue_redraw()

	func refresh() -> void:
		for b in _spots:
			b.chosen = b.player.slot_index == selected
			b.queue_redraw()

	## Marca la carta que acaba de entrar.
	func show_incoming(slot: int) -> void:
		for b in _spots:
			if b.player.slot_index == slot:
				b.grab_focus()
				b.pivot_offset = b.size * 0.5
				b.scale = Vector2(1.35, 1.35)
				b.create_tween().tween_property(b, "scale", Vector2.ONE, 0.3)

	func focus_first() -> void:
		for b in _spots:
			if not b.disabled:
				b.grab_focus()
				return

	## u = de banda a banda (0..1), v = profundidad (0 = arco rival, 1 = arco propio)
	func _at(u: float, v: float) -> Vector2:
		var half := lerpf(size.x * 0.42, size.x * 0.50, v)
		return Vector2(size.x * 0.5 + (u - 0.5) * 2.0 * half, lerpf(8.0, size.y - 8.0, v))

	func _quad(u0: float, v0: float, u1: float, v1: float) -> PackedVector2Array:
		return PackedVector2Array([_at(u0, v0), _at(u1, v0), _at(u1, v1), _at(u0, v1)])

	func _draw() -> void:
		for i in 8:
			draw_colored_polygon(_quad(0, i / 8.0, 1, (i + 1) / 8.0), Color("1f6b35") if i % 2 == 0 else Color("24783c"))
		var line := Color(1, 1, 1, 0.45)
		for r in [[0.0, 0.0, 1.0, 1.0], [0.22, 0.0, 0.78, 0.16], [0.22, 0.84, 0.78, 1.0], [0.37, 0.93, 0.63, 1.0]]:
			var q := _quad(r[0], r[1], r[2], r[3])
			q.append(q[0])
			draw_polyline(q, line, 1.5, true)
		draw_line(_at(0, 0.5), _at(1, 0.5), line, 1.5, true)
		draw_arc(_at(0.5, 0.5), 46.0, 0, TAU, 48, line, 1.5, true)


## Carta de jugador (titular o suplente): puesto, bandera, energia, retrato, nombre y media.
## El retrato es el modelo 3D del jugador, encuadrado de los hombros hacia arriba.
class CardButton extends Button:
	var player: Player          # solo en la cancha
	var record: Dictionary
	var roster_idx := -1
	var team_id := 0
	var number := 0
	var side := 0
	var uv := Vector2.ZERO
	var _portrait: SubViewport
	var chosen := false

	func _ready() -> void:
		for k in ["normal", "disabled", "pressed", "hover", "focus"]:
			add_theme_stylebox_override(k, StyleBoxEmpty.new())
		mouse_entered.connect(func():
			if not disabled:
				grab_focus()
		)
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)
		_build_portrait()

	func _build_portrait() -> void:
		var is_gk := str(record.get("pos_group", "")) == "GK"
		var model := Player.portrait_model(side, team_id, roster_idx, Player.Role.GK if is_gk else Player.Role.MF, number)
		if model == null:
			return
		_portrait = SubViewport.new()
		_portrait.size = Vector2i(192, 192)
		_portrait.own_world_3d = true
		_portrait.transparent_bg = true
		_portrait.msaa_3d = Viewport.MSAA_4X
		add_child(_portrait)
		_portrait.add_child(model)
		var anim := model.find_children("*", "AnimationPlayer", true, false)
		if not anim.is_empty() and (anim[0] as AnimationPlayer).has_animation("we3/idle"):
			(anim[0] as AnimationPlayer).play("we3/idle")
			(anim[0] as AnimationPlayer).seek(0.0, true)
			(anim[0] as AnimationPlayer).pause()
		var head := model.find_child("00_Head", true, false) as Node3D
		var meshes: Array = [head] if head is MeshInstance3D else head.find_children("*", "MeshInstance3D", true, false)
		var mesh := meshes[0] as MeshInstance3D
		var box: AABB = mesh.global_transform * mesh.get_aabb()
		var cam := Camera3D.new()
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = box.size.y * 2.1
		_portrait.add_child(cam)
		# un poco por debajo de la cabeza para que entren los hombros; el modelo mira hacia -Z
		var target := box.get_center() - Vector3(0, box.size.y * 0.38, 0)
		cam.look_at_from_position(target + Vector3(0.35, 0.05, -2.0), target, Vector3.UP)
		cam.current = true
		_portrait.render_target_update_mode = SubViewport.UPDATE_ONCE

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var group := str(record.get("pos_group", ""))
		var rating: int = Ratings._player_ovr(record)
		var base := Color("161a24") if rating >= 83 else (Color("b9762f") if rating >= 72 else Color("6d7789"))
		var sent_off := player != null and player.is_sent_off
		var f := UI.font(0.8)
		draw_style_box(UI.box(base, Color(1, 1, 1, 0.25), 1, 6, 0), Rect2(Vector2.ZERO, size))
		draw_colored_polygon(PackedVector2Array([Vector2(w * 0.45, 2), Vector2(w * 0.80, 2), Vector2(w * 0.45, h - 26), Vector2(w * 0.12, h - 26)]), Color(1, 1, 1, 0.07))

		# retrato 3D
		var side_px := minf(w - 14.0, h - 30.0)
		var r := Rect2((w - side_px) * 0.5 + 5, h - 23 - side_px, side_px, side_px)
		if _portrait != null:
			draw_texture_rect(_portrait.get_texture(), r, false, Color(0.5, 0.5, 0.5) if sent_off else Color.WHITE)

		# puesto y bandera
		draw_style_box(UI.box(POS_COLORS.get(group, UI.MUTED), Color.TRANSPARENT, 0, 4, 0), Rect2(3, 3, 29, 14))
		draw_string(f, Vector2(3, 14), str(POS_NAMES.get(group, group)), HORIZONTAL_ALIGNMENT_CENTER, 29, 10, UI.DARK)
		var flag := GameData.get_team_flag_texture(team_id)
		if flag != null:
			draw_texture_rect(flag, Rect2(w - 23, 3, 20, 14), false)

		# energia (los suplentes estan al 100%)
		var stam := 1.0 if player == null else clampf(player.stamina / 100.0, 0.0, 1.0)
		var bar := Rect2(4, 21, 5, h - 46)
		draw_rect(bar, Color(0, 0, 0, 0.55))
		draw_rect(Rect2(bar.position.x, bar.end.y - bar.size.y * stam, bar.size.x, bar.size.y * stam), Color("35d04f") if stam > 0.5 else (Color("facc15") if stam > 0.22 else Color("e11d48")))
		if player != null and (player.yellow_cards > 0 or sent_off):
			draw_rect(Rect2(w - 11, 21, 7, 10), Color("e11d48") if sent_off else Color("facc15"))

		# nombre y media
		draw_rect(Rect2(1, h - 22, w - 2, 20), Color(0, 0, 0, 0.55))
		var player_name := player.player_name if player != null else str(record.get("name", ""))
		draw_string(f, Vector2(4, h - 8), "%d %s" % [number, player_name], HORIZONTAL_ALIGNMENT_LEFT, w - 27, 10, Color.WHITE)
		var center := Vector2(w - 12, h - 12)
		draw_circle(center, 11.0, Color("22b455") if rating >= 83 else Color("1597c9"), true, -1.0, true)
		draw_arc(center, 11.0, 0, TAU, 28, Color.WHITE, 1.5, true)
		draw_string(f, center + Vector2(-11, 4), str(rating), HORIZONTAL_ALIGNMENT_CENTER, 22, 11, Color.WHITE)

		if chosen or has_focus():
			draw_style_box(UI.box(Color.TRANSPARENT, UI.ACCENT if chosen else Color.WHITE, 4, 8, 0), Rect2(Vector2(-2, -2), size + Vector2(4, 4)))


## Fila de estadistica: valor local, nombre, valor visita y barra repartida.
class StatBar extends Control:
	var title := ""
	var home := 0
	var away := 0
	var home_color := Color.WHITE
	var away_color := Color.CYAN

	func _draw() -> void:
		var f := UI.font(0.6)
		var w := size.x
		draw_string(f, Vector2(0, 24), str(home), HORIZONTAL_ALIGNMENT_LEFT, -1, 28, UI.TEXT)
		draw_string(f, Vector2(0, 24), str(away), HORIZONTAL_ALIGNMENT_RIGHT, w, 28, UI.TEXT)
		draw_string(f, Vector2(0, 22), title.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, w, 16, UI.MUTED)
		var total := home + away
		var share := 0.5 if total == 0 else float(home) / total
		draw_rect(Rect2(0, 36, w, 10), Color(1, 1, 1, 0.10))
		if total > 0:
			draw_rect(Rect2(0, 36, maxf(0.0, w * share - 2.0), 10), home_color)
			draw_rect(Rect2(w * share + 2.0, 36, maxf(0.0, w * (1.0 - share) - 2.0), 10), away_color)
