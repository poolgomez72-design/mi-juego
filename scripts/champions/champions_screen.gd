extends Control
## Pantalla de la Copa de Campeones: elegir club, tabla, cruces y proximo partido.

const UI := preload("res://scripts/ui/fifa_ui.gd")
const BG_DIR := "res://assets/textures/ui_and_bg/BACKGROUNDS/"

var _root: VBoxContainer
var _show_table: bool = false

func _ready() -> void:
	UI.add_background(self, BG_DIR + "we3_bg_stadium_night.png")
	var margin := MarginContainer.new()
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	add_child(UI.full_rect(margin))
	_root = VBoxContainer.new()
	_root.add_theme_constant_override("separation", 10)
	margin.add_child(_root)
	SoundFX.play_music("08SELECT")
	_build()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_to_menu()

func _to_menu() -> void:
	Engine.set_meta("skip_title", true)
	GameData.cup_active = false
	GameData.cup_id = ""
	GameData.agg = [0, 0]
	GameData.return_scene = "res://scenes/main_menu.tscn"
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

func _clear() -> void:
	for c in _root.get_children():
		_root.remove_child(c)
		c.queue_free()

func _button(text: String, on_press: Callable, primary: bool = false, width: float = 220) -> Button:
	var b := UI.button(text, 18, primary)
	b.custom_minimum_size = Vector2(width, 44)
	b.pressed.connect(on_press)
	return b

func _scroll(into: Control) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	into.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 2)
	scroll.add_child(list)
	return list

func _build() -> void:
	_clear()
	var cup: Object = GameData.champions
	_root.add_child(UI.label("COPA DE CAMPEONES", 32, UI.TEXT, 1.2, 0.2))
	if cup.active():
		_build_hub(cup)
	else:
		_build_picker(cup)

# ---------- Elegir club ----------

func _build_picker(cup: Object) -> void:
	var clubs: Array = cup.eligible()
	_root.add_child(UI.label("Elige tu club · clubes europeos de primera división: %d" % clubs.size(), 16, UI.MUTED))
	var list := _scroll(_root)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_child(grid)
	var first: Button = null
	for tid: int in clubs:
		var b := _button("%s  (%s)" % [cup.name_of(tid), cup.country_of(tid)], func():
			if cup.start(tid):
				_build(), false, 0)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		b.disabled = clubs.size() < cup.SIZE
		grid.add_child(b)
		if first == null:
			first = b
	if clubs.size() < cup.SIZE:
		_root.add_child(UI.label("Faltan clubes: se necesitan %d. Agrégalos en el editor." % cup.SIZE, 18, UI.ACCENT))
	var back := _button("VOLVER", _to_menu)
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_root.add_child(back)
	if first != null and not first.disabled:
		first.grab_focus.call_deferred()
	else:
		back.grab_focus.call_deferred()

# ---------- Copa en curso ----------

func _build_hub(cup: Object) -> void:
	var data: Dictionary = cup.data
	var user: int = data["user"]
	_root.add_child(UI.label("%s   ·   %s" % [cup.stage_name(), cup.name_of(user)], 18, UI.ACCENT, 1.0))

	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 24)
	_root.add_child(row)
	var left := _scroll(row)
	var right := _scroll(row)

	var league: bool = data["stage"] == "league"
	if league or _show_table:
		_fill_table(cup, left)
	else:
		_fill_ties(cup, left)

	if data["stage"] == "done":
		right.add_child(UI.label("¡CAMPEÓN!", 30, UI.ACCENT, 1.2))
		right.add_child(UI.label(cup.name_of(data["champion"]), 26, UI.TEXT, 1.0))
	elif league:
		right.add_child(UI.label("PARTIDOS DE LA JORNADA", 16, UI.CYAN, 1.0))
		for m in data["rounds"][data["round"]]:
			var mine: bool = user in [m[0], m[1]]
			right.add_child(UI.label("%s  -  %s" % [cup.name_of(m[0]), cup.name_of(m[1])], 14, UI.ACCENT if mine else UI.TEXT))
	else:
		_fill_history(cup, right)

	var fixture: Dictionary = cup.fixture()
	if not fixture.is_empty():
		var text := "TU PARTIDO:  %s  vs  %s" % [cup.name_of(fixture["home"]), cup.name_of(fixture["away"])]
		if data["stage"] not in ["league", "F"] and data["leg"] == 2:
			text += "   (global %d - %d)" % [fixture["agg_home"], fixture["agg_away"]]
		_root.add_child(UI.label(text, 20, UI.TEXT, 1.0))
	elif data["stage"] != "done":
		_root.add_child(UI.label("Pasas directo a octavos." if cup.user_alive() else "Estás eliminado. Puedes simular hasta la final.", 18, UI.TEXT))

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	_root.add_child(buttons)
	buttons.add_child(_button("VOLVER", _to_menu, false, 150))
	buttons.add_child(_button("NUEVA COPA", _confirm_new, false, 170))
	if not league:
		buttons.add_child(_button("VER CRUCES" if _show_table else "VER TABLA", func():
			_show_table = not _show_table
			_build(), false, 170))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(spacer)
	var main: Button = null
	if not fixture.is_empty():
		buttons.add_child(_button("SIMULAR", _simulate, false, 170))
		main = _button("JUGAR  ›", _play.bind(fixture), true)
	elif data["stage"] != "done":
		main = _button("SIMULAR FECHA  ›", _simulate, true)
	if main != null:
		buttons.add_child(main)
		main.grab_focus.call_deferred()
	else:
		(buttons.get_child(0) as Button).grab_focus.call_deferred()

func _fill_table(cup: Object, list: VBoxContainer) -> void:
	list.add_child(_table_row(["#", "EQUIPO", "PJ", "G", "E", "P", "GF", "GC", "DG", "PTS"], UI.MUTED))
	var rows: Array = cup.table()
	for i in range(rows.size()):
		var r: Dictionary = rows[i]
		# 1-8 octavos, 9-24 play-off, 25-36 eliminados
		var color: Color = UI.CYAN if i < 8 else (UI.TEXT if i < 24 else UI.MUTED)
		if r["id"] == cup.data["user"]:
			color = UI.ACCENT
		list.add_child(_table_row([str(i + 1), cup.name_of(r["id"]), str(r["pj"]), str(r["g"]), str(r["e"]), str(r["p"]),
			str(r["gf"]), str(r["gc"]), str(r["gf"] - r["gc"]), str(r["pts"])], color))
		if i == 7 or i == 23:
			list.add_child(HSeparator.new())
	list.add_child(UI.label("1-8: octavos · 9-24: play-off · 25-36: eliminados", 12, UI.MUTED))

func _table_row(cells: Array, color: Color) -> Control:
	var row := HBoxContainer.new()
	for i in range(cells.size()):
		var l := UI.label(cells[i], 14, color)
		l.custom_minimum_size = Vector2(230 if i == 1 else 34, 0)
		l.clip_text = i == 1
		row.add_child(l)
	return row

func _tie_text(cup: Object, tie: Dictionary) -> String:
	var text := "%s  vs  %s" % [cup.name_of(tie["a"]), cup.name_of(tie["b"])]
	var parts: Array[String] = []
	if not tie["g1"].is_empty():
		parts.append("ida %d-%d" % [tie["g1"][0], tie["g1"][1]])
	if not tie["g2"].is_empty():
		# En la vuelta (y la final) el local es "b": se muestra en el orden del cruce
		parts.append("%s %d-%d" % ["vuelta" if not tie["g1"].is_empty() else "resultado", tie["g2"][1], tie["g2"][0]])
	if tie["pens"][0] + tie["pens"][1] > 0:
		parts.append("penales %d-%d" % [tie["pens"][1], tie["pens"][0]])
	if not parts.is_empty():
		text += "   [%s]" % ", ".join(parts)
	if tie["winner"] >= 0:
		text += "  → " + cup.name_of(tie["winner"])
	return text

func _add_ties(cup: Object, list: VBoxContainer, stage: String, ties: Array) -> void:
	list.add_child(UI.label(cup.STAGE_NAMES[stage], 16, UI.CYAN, 1.0))
	for tie: Dictionary in ties:
		var mine: bool = cup.data["user"] in [tie["a"], tie["b"]]
		list.add_child(UI.label(_tie_text(cup, tie), 14, UI.ACCENT if mine else UI.TEXT))

func _fill_ties(cup: Object, list: VBoxContainer) -> void:
	if cup.data["stage"] != "done":
		_add_ties(cup, list, cup.data["stage"], cup.data["ties"])
	else:
		_fill_history(cup, list)

func _fill_history(cup: Object, list: VBoxContainer) -> void:
	var history: Array = cup.data["history"]
	for i in range(history.size() - 1, -1, -1):
		_add_ties(cup, list, history[i]["stage"], history[i]["ties"])

# ---------- Acciones ----------

func _confirm_new() -> void:
	var dialog := ConfirmationDialog.new()
	dialog.dialog_text = "¿Borrar la copa actual y empezar otra?"
	dialog.ok_button_text = "Sí, empezar otra"
	dialog.cancel_button_text = "Cancelar"
	dialog.confirmed.connect(func():
		GameData.champions.abandon()
		_build())
	add_child(dialog)
	dialog.popup_centered()

func _simulate() -> void:
	GameData.champions.advance()
	SoundFX.play_sfx("whistle")
	_build()

func _play(fixture: Dictionary) -> void:
	GameData.setup_champions_match(fixture)
	get_tree().change_scene_to_file("res://scenes/team_select.tscn")
