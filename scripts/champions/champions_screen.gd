extends Control
## Pantalla de la Copa de Campeones con pestanas: inicio, clasificacion, partidos y eliminatorias.

const Look := preload("res://scripts/champions/champions_ui.gd")
const Select := preload("res://scripts/team_select.gd")
const Setup := preload("res://scripts/champions/champions_setup.gd")
const Squad := preload("res://scripts/champions/champions_squad.gd")
const Start := preload("res://scripts/champions/champions_start.gd")
const TABS := ["INICIO", "CALENDARIO", "CLASIFICACIÓN", "ESTADÍSTICAS", "ALINEACIÓN", "ELIMINATORIAS"]

var _root: VBoxContainer
var _content: Control
var _tab: int = 0
var _tab_buttons: Array[Button] = []
var _main_button: Button
var _setup: Control = null   # elegir club y armar bombos
var _modal: Control = null   # confirmacion, resultados o calendario del sorteo
var _day: int = 0            # jornada que se mira en el calendario

func _ready() -> void:
	add_child(Select.UI.full_rect(Setup.NightSky.new()))
	var margin := MarginContainer.new()
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 32)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	add_child(Select.UI.full_rect(margin))
	_root = VBoxContainer.new()
	_root.add_theme_constant_override("separation", 10)
	margin.add_child(_root)
	SoundFX.play_music("08SELECT")
	_build()

func _input(event: InputEvent) -> void:
	if _setup != null or event.is_echo() or not event.is_pressed():
		return
	if _modal != null:
		if event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			_close_modal()
		return
	var step := 0
	if event is InputEventKey:
		match (event as InputEventKey).keycode:
			KEY_Q: step = -1
			KEY_E: step = 1
	elif event is InputEventJoypadButton:
		match (event as InputEventJoypadButton).button_index:
			JOY_BUTTON_LEFT_SHOULDER: step = -1
			JOY_BUTTON_RIGHT_SHOULDER: step = 1
	if step != 0:
		get_viewport().set_input_as_handled()
		_open_tab(posmod(_tab + step, TABS.size()))

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_to_menu()

func _to_menu() -> void:
	var cup: Object = GameData.champions
	if _setup == null and cup.active() and cup.unsaved and _modal == null:
		_options()
		return
	_leave()

func _leave() -> void:
	GameData.champions.in_session = false
	Engine.set_meta("skip_title", true)
	GameData.cup_active = false
	GameData.cup_id = ""
	GameData.agg = [0, 0]
	GameData.return_scene = "res://scenes/main_menu.tscn"
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

# ---------- Estructura ----------

func _build() -> void:
	for c in _root.get_children():
		_root.remove_child(c)
		c.queue_free()
	if _setup != null:
		_setup.queue_free()
		_setup = null
	_root.get_parent().visible = true
	var cup: Object = GameData.champions
	if not cup.in_session:
		_root.get_parent().visible = false
		var start := Start.new()
		_setup = start
		start.load_game.connect(func():
			cup.in_session = true
			_tab = 0
			_build())
		start.new_game.connect(func():
			cup.data = {}
			cup.in_session = true
			_build())
		start.back.connect(_to_menu)
		add_child(Select.UI.full_rect(start))
		return
	if not cup.active():
		_build_picker(cup)
		return
	_build_header(cup)
	_content = Control.new()
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root.add_child(_content)
	_build_actions(cup)
	_day = cup.data["round"]
	_open_tab(_tab, false)
	_main_button.grab_focus.call_deferred()
	if cup.fresh >= 0:
		_show_results(cup)

func _build_picker(cup: Object) -> void:
	_root.get_parent().visible = false
	_setup = Setup.new()
	_setup.cancelled.connect(_to_menu)
	_setup.finished.connect(func(user: int, pots: Array):
		cup.start(user, pots)
		_tab = 0
		_build()
		_show_draw(cup))
	add_child(_setup)

func _build_header(cup: Object) -> void:
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	_root.add_child(head)
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", -8)
	titles.add_child(Look.text("COPA DE CAMPEONES", 42, Look.WHITE, Look.F_ITALIC))
	titles.add_child(Look.text(cup.stage_name(), 22, Look.CYAN, Look.F_MEDIUM))
	head.add_child(titles)
	var space := Control.new()
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(space)
	head.add_child(Look.crest(cup.data["user"], 72))
	head.add_child(Look.text(cup.name_of(cup.data["user"]).to_upper(), 30, Look.WHITE, Look.F_ITALIC))

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	_root.add_child(tabs)
	tabs.add_child(Look.text("Q ‹ ", 20, Look.SOFT))
	_tab_buttons = []
	for i in range(TABS.size()):
		var b := Button.new()
		b.text = TABS[i]
		b.custom_minimum_size = Vector2(160, 40)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_override("font", Look.F_BOLD)
		b.add_theme_font_size_override("font_size", 23)
		b.pressed.connect(_open_tab.bind(i))
		tabs.add_child(b)
		_tab_buttons.append(b)
	tabs.add_child(Look.text(" › E", 20, Look.SOFT))

func _paint_tabs() -> void:
	for i in range(_tab_buttons.size()):
		var on := i == _tab
		var b := _tab_buttons[i]
		var normal := Look.box(Look.WHITE if on else Color(1, 1, 1, 0.07), Look.PINK, 0, 4, 4)
		normal.border_width_bottom = 5 if on else 0
		var focus := Look.box(Color.TRANSPARENT, Look.LIME, 3, 4, 4)
		b.add_theme_stylebox_override("normal", normal)
		b.add_theme_stylebox_override("hover", normal)
		b.add_theme_stylebox_override("pressed", normal)
		b.add_theme_stylebox_override("focus", focus)
		for k in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(k, Look.DARK if on else Look.WHITE)

func _open_tab(index: int, sound: bool = true) -> void:
	_tab = index
	_paint_tabs()
	for c in _content.get_children():
		_content.remove_child(c)
		c.queue_free()
	var cup: Object = GameData.champions
	var page: Control
	match index:
		0: page = _page_home(cup)
		1: page = _page_calendar(cup)
		2: page = _page_table(cup)
		3: page = _page_stats(cup)
		4: page = Squad.new()
		_: page = _page_knockout(cup)
	_content.add_child(Select.UI.full_rect(page))
	if sound:
		SoundFX.play_sfx("kick")

func _build_actions(cup: Object) -> void:
	var data: Dictionary = cup.data
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	_root.add_child(buttons)
	buttons.add_child(Look.button("VOLVER", _to_menu, 160))
	buttons.add_child(Look.button("OPCIONES", _options, 180))
	var space := Control.new()
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(space)
	var fixture: Dictionary = cup.fixture()
	if not fixture.is_empty():
		buttons.add_child(Look.button("SIMULAR", _simulate, 190))
		_main_button = Look.button("JUGAR PARTIDO  ›", _play.bind(fixture), 300, true)
		buttons.add_child(_main_button)
	elif data["stage"] != "done":
		_main_button = Look.button("SIMULAR FECHA  ›", _simulate, 300, true)
		buttons.add_child(_main_button)
	else:
		_main_button = buttons.get_child(1)
		_main_button.text = "OPCIONES"

# ---------- Inicio ----------

func _page_home(cup: Object) -> Control:
	if cup.data["stage"] == "done":
		return _page_champion(cup)
	var page := HBoxContainer.new()
	page.add_theme_constant_override("separation", 14)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.9
	left.add_theme_constant_override("separation", 10)
	page.add_child(left)
	left.add_child(_match_hero(cup))
	left.add_child(_campaign(cup))
	var right := _mini_table(cup)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(right)
	Look.fade_in(left, minf(0.0, 0.12))
	Look.fade_in(right, minf(0.08, 0.12))
	return page

## Tarjeta grande del proximo partido.
func _match_hero(cup: Object) -> Control:
	var card := Look.panel(Look.PANEL, Look.CYAN, 14)
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(v)
	var fixture: Dictionary = cup.fixture()
	if fixture.is_empty():
		var alive: bool = cup.user_alive()
		v.add_child(Look.text("PASAS DIRECTO A OCTAVOS" if alive else "ELIMINADO", 52, Look.LIME if alive else Look.PINK, Look.F_ITALIC, HORIZONTAL_ALIGNMENT_CENTER))
		v.add_child(Look.text("Simula la fecha para continuar" if alive else "Puedes simular hasta la final o empezar otra copa", 22, Look.SOFT, Look.F_MEDIUM, HORIZONTAL_ALIGNMENT_CENTER))
		return card
	v.add_child(Look.text("PRÓXIMO PARTIDO", 22, Look.CYAN, Look.F_BOLD, HORIZONTAL_ALIGNMENT_CENTER))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	for side in range(2):
		var tid: int = fixture["home"] if side == 0 else fixture["away"]
		var col := VBoxContainer.new()
		col.custom_minimum_size = Vector2(260, 0)
		col.add_child(Look.crest(tid, 200))
		col.add_child(Look.text(cup.name_of(tid).to_upper(), 32, Look.LIME if tid == cup.data["user"] else Look.WHITE, Look.F_ITALIC, HORIZONTAL_ALIGNMENT_CENTER))
		var stars := Select.UI.HalfStars.new()
		stars.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		stars.value = Select._stars_for(Select._team_rating(tid))
		col.add_child(stars)
		col.add_child(Look.text("LOCAL" if side == 0 else "VISITA", 18, Look.SOFT, Look.F_MEDIUM, HORIZONTAL_ALIGNMENT_CENTER))
		if side == 1:
			var vs := Look.text("VS", 66, Look.WHITE, Look.F_ITALIC, HORIZONTAL_ALIGNMENT_CENTER)
			vs.custom_minimum_size = Vector2(120, 0)
			row.add_child(vs)
		row.add_child(col)
		Look.fade_in(col, minf(0.1, 0.12))
	if cup.data["stage"] not in ["league", "F"] and cup.data["leg"] == 2:
		v.add_child(Look.text("GLOBAL  %d - %d" % [fixture["agg_home"], fixture["agg_away"]], 26, Look.LIME, Look.F_BOLD, HORIZONTAL_ALIGNMENT_CENTER))
	return card

## Partidos ya jugados por el usuario en la liga: [rival, goles a favor, goles en contra, local].
func _my_games(cup: Object) -> Array:
	var user: int = cup.data["user"]
	var games := []
	for day in cup.data["rounds"]:
		for m in day:
			if user in [m[0], m[1]]:
				var home: bool = m[0] == user
				games.append([m[1] if home else m[0], m[2] if home else m[3], m[3] if home else m[2], home])
	return games

## Camino de las 8 jornadas.
func _campaign(cup: Object) -> Control:
	var card := Look.panel(Look.PANEL, Color.TRANSPARENT, 10)
	var v := VBoxContainer.new()
	card.add_child(v)
	v.add_child(Look.text("TU CAMINO EN LA FASE LIGA", 20, Look.SOFT))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	v.add_child(row)
	var games := _my_games(cup)
	for i in range(games.size()):
		var g: Array = games[i]
		var played: bool = g[1] >= 0
		var next: bool = cup.data["stage"] == "league" and i == cup.data["round"]
		var color := Look.ROW
		if played:
			color = Color("12864a") if g[1] > g[2] else (Color("6b7190") if g[1] == g[2] else Color("b3203f"))
		var cell := PanelContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_stylebox_override("panel", Look.box(color, Look.LIME, 3 if next else 0, 6, 4))
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		col.add_child(Look.text("J%d %s" % [i + 1, "L" if g[3] else "V"], 15, Look.WHITE, Look.F_MEDIUM, HORIZONTAL_ALIGNMENT_CENTER))
		col.add_child(Look.crest(g[0], 56))
		col.add_child(Look.text("%d-%d" % [g[1], g[2]] if played else "–", 22, Look.WHITE, Look.F_HEAVY, HORIZONTAL_ALIGNMENT_CENTER))
		cell.add_child(col)
		row.add_child(cell)
	return card

func _zone(i: int) -> Color:
	return Look.CYAN if i < 8 else (Color("ffa13d") if i < 24 else Color("ff4d6a"))

func _table_header() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	row.add_child(_cell("#", 40, Look.SOFT, 16))
	row.add_child(Look.name_label("     CLUB", 16, Look.SOFT))
	for h in ["PJ", "G", "E", "P", "DG", "PTS"]:
		row.add_child(_cell(h, 42 if h == "PTS" else 34, Look.SOFT, 16))
	return row

func _cell(value: String, width: float, color: Color, size: int) -> Label:
	var l := Look.text(value, size, color, Look.F_BOLD, HORIZONTAL_ALIGNMENT_CENTER)
	l.custom_minimum_size = Vector2(width, 0)
	return l

func _table_row(cup: Object, rows: Array, i: int, height: float) -> Control:
	var r: Dictionary = rows[i]
	var mine: bool = r["id"] == cup.data["user"]
	var color := Look.DARK if mine else Look.WHITE
	var small := height < 28   # tabla completa: letra mas chica para que entren 18 filas
	var holder := PanelContainer.new()
	holder.custom_minimum_size = Vector2(0, height)
	var style := Look.box(Look.LIME if mine else (Look.ROW if i % 2 == 0 else Color(0.10, 0.13, 0.20, 0.8)), _zone(i), 0, 3, 0)
	style.border_width_left = 6
	style.content_margin_left = 6
	holder.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	holder.add_child(row)
	row.add_child(_cell(str(i + 1), 34, color, 17 if small else 20))
	row.add_child(Look.crest(r["id"], 28 if small else 26))
	row.add_child(Look.name_label("  " + cup.name_of(r["id"]).to_upper(), 16 if small else 19, color))
	var dg: int = r["gf"] - r["gc"]
	for value in [r["pj"], r["g"], r["e"], r["p"]]:
		row.add_child(_cell(str(value), 34, color, 16 if small else 18))
	row.add_child(_cell("%+d" % dg if dg != 0 else "0", 34, color, 16 if small else 18))
	row.add_child(_cell(str(r["pts"]), 42, color, 18 if small else 23))
	return holder

func _mini_table(cup: Object) -> Control:
	var card := Look.panel(Look.PANEL, Look.PINK, 10)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	card.add_child(v)
	var rows: Array = cup.table()
	var mine := 0
	for i in range(rows.size()):
		if rows[i]["id"] == cup.data["user"]:
			mine = i
	v.add_child(Look.text("TU POSICIÓN  %dº" % (mine + 1), 30, Look.WHITE, Look.F_ITALIC))
	v.add_child(_table_header())
	var first := clampi(mine - 5, 0, maxi(0, rows.size() - 11))
	for i in range(first, mini(rows.size(), first + 11)):
		v.add_child(_table_row(cup, rows, i, 31))
	return card

func _page_champion(cup: Object) -> Control:
	var card := Look.panel(Look.PANEL, Color("f5c84c"), 16)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(v)
	var champion: int = cup.data["champion"]
	var art := Look.Celebration.new()
	art.custom_minimum_size = Vector2(0, 220)
	art.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(art)
	v.add_child(Look.text("¡CAMPEÓN!" if champion == cup.data["user"] else "CAMPEÓN DE LA COPA", 56, Look.LIME, Look.F_ITALIC, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(Look.crest(champion, 130))
	v.add_child(Look.text(cup.name_of(champion).to_upper(), 40, Look.WHITE, Look.F_HEAVY, HORIZONTAL_ALIGNMENT_CENTER))
	return card

# ---------- Clasificacion (los 36 a la vista) ----------

func _page_table(cup: Object) -> Control:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 4)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 16)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(columns)
	var rows: Array = cup.table()
	for half in range(2):
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 1)
		columns.add_child(v)
		v.add_child(_table_header())
		for i in range(half * 18, half * 18 + 18):
			var row := _table_row(cup, rows, i, 22)
			row.size_flags_vertical = Control.SIZE_EXPAND_FILL
			v.add_child(row)
			Look.fade_in(row, minf((i % 18) * 0.018 + half * 0.06, 0.12))
	var legend := HBoxContainer.new()
	legend.alignment = BoxContainer.ALIGNMENT_CENTER
	legend.add_theme_constant_override("separation", 28)
	for item in [[0, "1-8  OCTAVOS"], [8, "9-24  PLAY-OFF"], [24, "25-36  ELIMINADOS"]]:
		legend.add_child(Look.text("■ " + item[1], 18, _zone(item[0])))
	page.add_child(legend)
	return page

# ---------- Partidos de la jornada ----------

func _match_card(cup: Object, home: int, away: int, score: String, detail: String = "") -> Control:
	var mine: bool = cup.data["user"] in [home, away]
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", Look.box(Color(0.17, 0.23, 0.34, 0.95) if mine else Look.ROW, Look.LIME, 3 if mine else 0, 6, 5))
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	card.add_child(v)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	v.add_child(row)
	row.add_child(Look.name_label(cup.name_of(home).to_upper(), 17, Look.WHITE, HORIZONTAL_ALIGNMENT_RIGHT))
	row.add_child(Look.crest(home, 32))
	var mid := PanelContainer.new()
	mid.custom_minimum_size = Vector2(56, 0)
	mid.add_theme_stylebox_override("panel", Look.box(Look.WHITE, Color.TRANSPARENT, 0, 3, 0))
	mid.add_child(Look.text(score, 22, Look.DARK, Look.F_HEAVY, HORIZONTAL_ALIGNMENT_CENTER))
	row.add_child(mid)
	row.add_child(Look.crest(away, 32))
	row.add_child(Look.name_label(cup.name_of(away).to_upper(), 17))
	if detail != "":
		v.add_child(Look.text(detail, 16, Look.CYAN, Look.F_MEDIUM, HORIZONTAL_ALIGNMENT_CENTER))
	return card

func _round_name(cup: Object, entry: Dictionary) -> String:
	if entry["stage"] == "league":
		return "JORNADA %d" % entry["n"]
	if entry["stage"] == "F":
		return "FINAL"
	return "%s · %s" % [cup.STAGE_NAMES[entry["stage"]], "IDA" if entry["n"] == 1 else "VUELTA"]

## Fila del calendario propio: fecha, rival, condicion y resultado.
func _fixture_row(cup: Object, title: String, rival: int, home: bool, score: String, color: Color, next: bool) -> Control:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", Look.box(Look.ROW, Look.LIME, 3 if next else 0, 6, 5))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)
	var when := Look.text(title, 15, Look.CYAN, Look.F_BOLD)
	when.custom_minimum_size = Vector2(74, 0)
	row.add_child(when)
	row.add_child(Look.crest(rival, 34))
	row.add_child(Look.name_label(cup.name_of(rival).to_upper(), 17))
	row.add_child(Look.text("L" if home else "V", 16, Look.SOFT))
	var badge := PanelContainer.new()
	badge.custom_minimum_size = Vector2(52, 0)
	badge.add_theme_stylebox_override("panel", Look.box(color, Color.TRANSPARENT, 0, 4, 1))
	badge.add_child(Look.text(score, 19, Look.WHITE, Look.F_HEAVY, HORIZONTAL_ALIGNMENT_CENTER))
	row.add_child(badge)
	return card

func _result_color(mine: int, other: int) -> Color:
	return Color("12864a") if mine > other else (Color("6b7190") if mine == other else Color("b3203f"))

## Izquierda: tus partidos. Derecha: todos los de la jornada elegida.
func _page_calendar(cup: Object) -> Control:
	var user: int = cup.data["user"]
	var page := HBoxContainer.new()
	page.add_theme_constant_override("separation", 14)

	var mine := Look.panel(Look.PANEL, Look.LIME, 8)
	mine.custom_minimum_size = Vector2(350, 0)
	page.add_child(mine)
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 4)
	mine.add_child(mv)
	mv.add_child(Look.text("TU CALENDARIO", 22, Look.WHITE, Look.F_ITALIC))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	mv.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 3)
	scroll.add_child(list)
	var games := _my_games(cup)
	for i in range(games.size()):
		var g: Array = games[i]
		var played: bool = g[1] >= 0
		list.add_child(_fixture_row(cup, "J%d" % (i + 1), g[0], g[3], "%d-%d" % [g[1], g[2]] if played else "–",
			_result_color(g[1], g[2]) if played else Look.DARK, cup.data["stage"] == "league" and i == cup.data["round"]))
	for entry: Dictionary in cup.data.get("log", []):
		if entry["stage"] == "league" or not user in [entry["home"], entry["away"]]:
			continue
		var home: bool = entry["home"] == user
		var own: int = entry["goals"][0 if home else 1]
		var other: int = entry["goals"][1 if home else 0]
		var short: String = {"PO": "PLAY-OFF", "R16": "8VOS", "QF": "4TOS", "SF": "SEMI", "F": "FINAL"}[entry["stage"]]
		list.add_child(_fixture_row(cup, short, entry["away"] if home else entry["home"], home,
			"%d-%d" % [own, other], _result_color(own, other), false))
	var fixture: Dictionary = cup.fixture()
	if not fixture.is_empty() and cup.data["stage"] != "league":
		var at_home: bool = fixture["home"] == user
		list.add_child(_fixture_row(cup, "SIGUE", fixture["away"] if at_home else fixture["home"], at_home, "–", Look.DARK, true))

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 4)
	page.add_child(right)
	var picker := HBoxContainer.new()
	picker.alignment = BoxContainer.ALIGNMENT_CENTER
	picker.add_theme_constant_override("separation", 14)
	right.add_child(picker)
	var matches: Array = cup.data["rounds"][_day]
	var done: bool = matches[0][2] >= 0
	for dir in [-1, 0, 1]:
		if dir == 0:
			var title := Look.text("JORNADA %d  ·  %s" % [_day + 1, "RESULTADOS" if done else "POR JUGAR"], 26, Look.WHITE, Look.F_ITALIC, HORIZONTAL_ALIGNMENT_CENTER)
			title.custom_minimum_size = Vector2(360, 0)
			picker.add_child(title)
			continue
		var arrow := Look.button("◀" if dir < 0 else "▶", func():
			_day = posmod(_day + dir, cup.data["rounds"].size())
			_open_tab(1)
			var again := _content.get_child(0).find_child("day%d" % dir, true, false) as Control
			if again != null:
				again.grab_focus.call_deferred(), 64)
		arrow.name = "day%d" % dir
		arrow.custom_minimum_size = Vector2(64, 36)
		picker.add_child(arrow)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 3)
	right.add_child(grid)
	for i in range(matches.size()):
		var m: Array = matches[i]
		var card := _match_card(cup, m[0], m[1], "%d - %d" % [m[2], m[3]] if m[2] >= 0 else "VS")
		grid.add_child(card)
		Look.fade_in(card, minf(i * 0.015, 0.12))
	return page

# ---------- Estadisticas ----------

func _stat_row(cup: Object, place: int, tid: int, title: String, subtitle: String, value: String) -> Control:
	var card := PanelContainer.new()
	var mine: bool = tid == cup.data["user"]
	card.add_theme_stylebox_override("panel", Look.box(Look.ROW, Look.LIME, 2 if mine else 0, 4, 2))
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)
	var num := Look.text(str(place), 20, Color("f5c84c") if place == 1 else Look.SOFT, Look.F_HEAVY, HORIZONTAL_ALIGNMENT_CENTER)
	num.custom_minimum_size = Vector2(26, 0)
	row.add_child(num)
	row.add_child(Look.crest(tid, 34))
	var names := Look.name_label(title if subtitle == "" else "%s  ·  %s" % [title, subtitle], 17)
	row.add_child(names)
	var total := Look.text(value, 24, Look.LIME, Look.F_HEAVY, HORIZONTAL_ALIGNMENT_RIGHT)
	total.custom_minimum_size = Vector2(36, 0)
	row.add_child(total)
	return card

func _stat_panel(title: String, color: Color) -> Array:
	var panel := Look.panel(Look.PANEL, color, 8)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	panel.add_child(v)
	v.add_child(Look.text(title, 22, Look.WHITE, Look.F_ITALIC))
	return [panel, v]

func _page_stats(cup: Object) -> Control:
	var page := HBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	for column in [1, 2]:
		var box := _stat_panel("GOLEADORES" if column == 1 else "ASISTENCIAS", Look.CYAN if column == 1 else Look.PINK)
		page.add_child(box[0])
		var rows: Array = cup.leaders(column)
		if rows.is_empty():
			box[1].add_child(Look.text("Juega o simula la primera jornada", 19, Look.SOFT, Look.F_MEDIUM))
		for i in range(10):
			if i >= rows.size():
				var gap := Control.new()
				gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
				box[1].add_child(gap)
				continue
			var r: Array = rows[i]
			var player := str(GameData.get_player_record(r[0], r[1]).get("name", "?")).to_upper()
			var line := _stat_row(cup, i + 1, r[0], player, cup.name_of(r[0]), str(r[2]))
			box[1].add_child(line)
			Look.fade_in(line, minf(i * 0.03, 0.12))

	var teams := VBoxContainer.new()
	teams.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	teams.add_theme_constant_override("separation", 8)
	page.add_child(teams)
	var stats: Array = cup.team_stats()
	for spec in [["MEJOR ATAQUE (GOLES)", "gf"], ["MEJOR DEFENSA (RECIBIDOS)", "gc"], ["VALLAS INVICTAS", "clean"]]:
		var box := _stat_panel(spec[0], Look.LIME)
		teams.add_child(box[0])
		var key: String = spec[1]
		var sorted := stats.duplicate()
		sorted.sort_custom(func(a, b):
			if a[key] != b[key]:
				return a[key] < b[key] if key == "gc" else a[key] > b[key]
			return a["gf"] - a["gc"] > b["gf"] - b["gc"])
		for i in range(mini(3, sorted.size())):
			box[1].add_child(_stat_row(cup, i + 1, sorted[i]["id"], cup.name_of(sorted[i]["id"]).to_upper(), "", str(sorted[i][key])))
	return page

# ---------- Eliminatorias ----------

## Marcador global de un cruce, en el orden "a" - "b".
func _tie_card(cup: Object, tie: Dictionary) -> Control:
	var score := "VS"
	var parts: Array[String] = []
	var total := [0, 0]
	if not tie["g1"].is_empty():
		total = [tie["g1"][0], tie["g1"][1]]
		parts.append("IDA %d-%d" % [tie["g1"][0], tie["g1"][1]])
		score = "%d - %d" % total
	if not tie["g2"].is_empty():
		# En la vuelta (y la final) el local es "b"
		total = [total[0] + tie["g2"][1], total[1] + tie["g2"][0]]
		if not tie["g1"].is_empty():
			parts.append("VUELTA %d-%d" % [tie["g2"][1], tie["g2"][0]])
		score = "%d - %d" % total
	if tie["pens"][0] + tie["pens"][1] > 0:
		parts.append("PENALES %d-%d" % [tie["pens"][1], tie["pens"][0]])
	if tie["winner"] >= 0:
		parts.append("PASA " + cup.name_of(tie["winner"]).to_upper())
	return _match_card(cup, tie["a"], tie["b"], score, "  ·  ".join(parts))

func _page_knockout(cup: Object) -> Control:
	var data: Dictionary = cup.data
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 6)
	if data["stage"] == "league":
		var art := Look.Celebration.new()
		art.confetti = false
		art.size_flags_vertical = Control.SIZE_EXPAND_FILL
		page.add_child(art)
		page.add_child(Look.text("EL CAMINO A LA FINAL", 44, Look.WHITE, Look.F_ITALIC, HORIZONTAL_ALIGNMENT_CENTER))
		page.add_child(Look.text("Los cruces aparecen al terminar las 8 jornadas", 24, Look.SOFT, Look.F_MEDIUM, HORIZONTAL_ALIGNMENT_CENTER))
		return page
	var rounds: Array = data["history"].duplicate()
	if data["stage"] != "done":
		rounds.append({"stage": data["stage"], "ties": data["ties"]})
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	page.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	rounds.reverse()   # la ronda mas reciente arriba
	for entry: Dictionary in rounds:
		list.add_child(Look.text(cup.STAGE_NAMES[entry["stage"]], 26, Look.CYAN))
		var grid := GridContainer.new()
		grid.columns = 1 if entry["ties"].size() == 1 else 2
		grid.add_theme_constant_override("h_separation", 12)
		grid.add_theme_constant_override("v_separation", 5)
		list.add_child(grid)
		for i in range(entry["ties"].size()):
			var card := _tie_card(cup, entry["ties"][i])
			card.custom_minimum_size = Vector2(0, 54)
			grid.add_child(card)
			Look.fade_in(card, minf(i * 0.03, 0.12))
	return page

# ---------- Acciones ----------

## Ventana propia sobre un fondo oscurecido. Devuelve la columna donde poner el contenido.
func _open_modal(width: float, height: float, accent: Color) -> VBoxContainer:
	_close_modal()
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0.05, 0.86)
	add_child(Select.UI.full_rect(shade))
	_modal = shade
	var center := CenterContainer.new()
	shade.add_child(Select.UI.full_rect(center))
	var panel := Look.panel(Color(0.08, 0.11, 0.17, 1.0), accent, 22)
	panel.custom_minimum_size = Vector2(width, height)
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	shade.modulate.a = 0.0
	shade.create_tween().tween_property(shade, "modulate:a", 1.0, 0.2)
	(func():
		panel.pivot_offset = panel.size * 0.5
		panel.scale = Vector2(0.98, 0.98)
		panel.create_tween().tween_property(panel, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	).call_deferred()
	return v

func _close_modal() -> void:
	if _modal == null:
		return
	remove_child(_modal)
	_modal.queue_free()
	_modal = null
	if _main_button != null and is_instance_valid(_main_button):
		_main_button.grab_focus.call_deferred()

func _modal_continue(v: VBoxContainer) -> void:
	var ok := Look.button("CONTINUAR  ›", _close_modal, 300, true)
	ok.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(ok)
	ok.grab_focus.call_deferred()
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		ok.set_focus_neighbor(side, NodePath("."))

func _confirm_new() -> void:
	var v := _open_modal(620, 0, Look.PINK)
	v.add_child(Look.text("¿EMPEZAR UNA COPA NUEVA?", 44, Look.WHITE, Look.F_ITALIC, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(Look.text("Al sortear y guardar, reemplazará tu partida actual.", 22, Look.SOFT, Look.F_MEDIUM, HORIZONTAL_ALIGNMENT_CENTER))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	v.add_child(row)
	var no := Look.button("CANCELAR", _close_modal, 260)
	var yes := Look.button("SÍ, EMPEZAR OTRA", func():
		_main_button = null
		_close_modal()
		GameData.champions.data = {}
		_tab = 0
		_build(), 260, true)
	row.add_child(no)
	row.add_child(yes)
	for pair in [[no, yes], [yes, no]]:
		var b: Button = pair[0]
		(func():
			for side in [SIDE_LEFT, SIDE_RIGHT]:
				b.set_focus_neighbor(side, b.get_path_to(pair[1]))
			for side in [SIDE_TOP, SIDE_BOTTOM]:
				b.set_focus_neighbor(side, NodePath("."))
		).call_deferred()
	no.grab_focus.call_deferred()

## Guardar, autoguardado, empezar otra o salir.
func _options(message: String = "") -> void:
	var cup: Object = GameData.champions
	var v := _open_modal(520, 0, Look.GOLD)
	v.add_child(Look.text("OPCIONES", 36, Look.WHITE, Look.F_HEAVY, HORIZONTAL_ALIGNMENT_CENTER))
	if message == "" and cup.unsaved:
		message = "Tienes avances sin guardar"
	v.add_child(Look.text(message, 20, Look.SOFT, Look.F_MEDIUM, HORIZONTAL_ALIGNMENT_CENTER))
	var save := Look.button("GUARDAR PARTIDA", func():
		_options("Partida guardada" if cup.save_now() else "No se pudo guardar"), 480, true)
	v.add_child(save)
	v.add_child(Look.button("AUTOGUARDADO: " + ("SÍ" if cup.autosave() else "NO"), func():
		cup.set_autosave(not cup.autosave())
		_options(), 480))
	v.add_child(Look.button("NUEVA COPA", _confirm_new, 480))
	v.add_child(Look.button("SALIR AL MENÚ" + (" SIN GUARDAR" if cup.unsaved else ""), _leave, 480))
	v.add_child(Look.button("CERRAR", _close_modal, 480))
	save.grab_focus.call_deferred()

## Despues del sorteo: tus 8 rivales.
func _show_draw(cup: Object) -> void:
	var v := _open_modal(760, 0, Look.CYAN)
	v.add_child(Look.text("SORTEO COMPLETADO · TUS 8 PARTIDOS", 36, Look.WHITE, Look.F_ITALIC, HORIZONTAL_ALIGNMENT_CENTER))
	var games := _my_games(cup)
	for i in range(games.size()):
		var line := _fixture_row(cup, "JORNADA %d" % (i + 1), games[i][0], games[i][3], "VS", Look.DARK, i == 0)
		v.add_child(line)
		Look.fade_in(line, minf(0.15 + i * 0.12, 0.12))
	_modal_continue(v)

## Resultados de la fecha que se acaba de jugar.
func _show_results(cup: Object) -> void:
	var entries: Array = cup.data["log"].slice(cup.fresh)
	cup.fresh = -1
	if entries.is_empty():
		return
	var user: int = cup.data["user"]
	var v := _open_modal(1180, 640, Look.LIME)
	v.add_child(Look.text("RESULTADOS · " + _round_name(cup, entries[0]), 36, Look.WHITE, Look.F_ITALIC, HORIZONTAL_ALIGNMENT_CENTER))
	var others := []
	for entry: Dictionary in entries:
		if not user in [entry["home"], entry["away"]]:
			others.append(entry)
			continue
		var card := _match_card(cup, entry["home"], entry["away"], "%d - %d" % [entry["goals"][0], entry["goals"][1]])
		card.size_flags_vertical = Control.SIZE_FILL
		v.add_child(card)
		var scorers := HBoxContainer.new()
		scorers.add_theme_constant_override("separation", 60)
		v.add_child(scorers)
		for side in range(2):
			var names: Array[String] = []
			for e: Array in entry["events"]:
				if e[0] == side:
					var tid: int = entry["home"] if side == 0 else entry["away"]
					var who := "Autogol" if e[1] < 0 else str(GameData.get_player_record(tid, e[1]).get("name", "?"))
					names.append("%s %d'" % [who, maxi(1, e[3])])
			var l := Look.text(",  ".join(names), 18, Look.CYAN, Look.F_MEDIUM, HORIZONTAL_ALIGNMENT_RIGHT if side == 0 else HORIZONTAL_ALIGNMENT_LEFT)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			scorers.add_child(l)
		if entry["pens"][0] + entry["pens"][1] > 0:
			v.add_child(Look.text("PENALES %d - %d" % [entry["pens"][0], entry["pens"][1]], 20, Look.LIME, Look.F_BOLD, HORIZONTAL_ALIGNMENT_CENTER))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 3)
	v.add_child(grid)
	for i in range(others.size()):
		var card := _match_card(cup, others[i]["home"], others[i]["away"], "%d - %d" % [others[i]["goals"][0], others[i]["goals"][1]])
		card.size_flags_vertical = Control.SIZE_FILL
		grid.add_child(card)
		Look.fade_in(card, minf(0.2 + i * 0.04, 0.12))
	_modal_continue(v)

func _simulate() -> void:
	GameData.champions.advance()
	SoundFX.play_sfx("whistle")
	_build()

func _play(fixture: Dictionary) -> void:
	GameData.setup_champions_match(fixture)
	get_tree().change_scene_to_file("res://scenes/team_select.tscn")
