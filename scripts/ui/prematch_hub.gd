extends VBoxContainer
## Menu previo al partido estilo FIFA: dos pestañas (Ajustes del partido / Gestion del equipo).

signal back_pressed
signal kickoff_pressed

const UI := preload("res://scripts/ui/fifa_ui.gd")
const MatchRules := preload("res://scripts/match_manager.gd")

const STADIUM_LABELS := {
	"GRDM_C": "National Stadium", "GRDM_D": "Euro Arena", "GRDM_E": "South Dome",
	"GRDM_F": "Olympic Park", "GRDM_FN": "Night Cup Arena", "GRDM_G": "Classic Ground",
	"GRDM_H": "World Bowl", "GRDM_I": "Training Pitch", "GRDM_J": "Grand Finale",
}
const TAB_NAMES := ["AJUSTES DEL PARTIDO", "GESTIÓN DEL EQUIPO"]
const CONDITIONS := ["Muy mala", "Mala", "Normal", "Buena", "Óptima"]

## Los asigna team_select.gd (misma formula de medias que el selector de equipos)
var ovr_of: Callable
var stars_of: Callable

var _tab := 0
var _tab_buttons: Array[Button] = []
var _pages: Array[Control] = []
var _rows: Array[Array] = [[], []]
var _banner: Array[Dictionary] = []
var _kickoff_btn: Button
var _back_btn: Button
var _subs_btn: Button
var _reset_btn: Button
var _pitch: LineupPitch
var _pitch_title: Label
var _list_box: VBoxContainer
var _bench_tab_btn: Button
var _rival_tab_btn: Button
var _msg: Label
var _show_rival := false
var _edit := 0          # equipo que se esta gestionando
var _sel_slot := -1     # titular marcado (puesto en la cancha)
var _sel_bench := -1    # suplente marcado (indice del plantel)
var _stadium_vp: SubViewport
var _stadium_cam: Camera3D
var _stadium_name: Label
var _stadium_info: Label
var _stadium_key := ""
var _stadium_node: Node3D
var _env: Environment
var _time := 0.0

func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 10)
	_build_banner()
	_build_tabs()
	_pages = [_build_match_page(), _build_team_page()]
	for p in _pages:
		add_child(p)
	_build_bottom_bar()
	visibility_changed.connect(_on_visibility)

## Se llama cada vez que se entra en esta pantalla.
func open() -> void:
	visible = true
	_edit = 1 if GameData.human_side == 1 else 0
	_clear_selection()
	_show_tab(0, false)
	_refresh()
	_kickoff_btn.grab_focus.call_deferred()

# ---------- Construccion ----------

func _build_banner() -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UI.box(UI.PANEL, Color(1, 1, 1, 0.08), 1, 10, 10))
	add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	card.add_child(row)
	for side in range(2):
		var flag := UI.picture(null, Vector2(80, 50))
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 0)
		var name_l := UI.label("", 26, UI.TEXT, 1.2, 0.18)
		var sub := UI.label("", 13, UI.CYAN, 0.8)
		var stars := UI.HalfStars.new()
		stars.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if side == 0 else Control.SIZE_SHRINK_END
		if side == 1:
			name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		info.add_child(name_l)
		info.add_child(sub)
		if side == 0:
			row.add_child(flag)
			row.add_child(info)
			row.add_child(stars)
			var vs := UI.label("VS", 30, UI.ACCENT, 1.4, 0.25)
			vs.custom_minimum_size = Vector2(70, 0)
			vs.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			row.add_child(vs)
		else:
			row.add_child(stars)
			row.add_child(info)
			row.add_child(flag)
		_banner.append({"flag": flag, "name": name_l, "sub": sub, "stars": stars})

func _build_tabs() -> void:
	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 6)
	add_child(bar)
	bar.add_child(UI.label("Q / LB   ", 14, UI.MUTED, 0.8))
	for i in range(2):
		var b := Button.new()
		b.text = TAB_NAMES[i]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(340, 40)
		b.add_theme_font_override("font", UI.font(1.0, 0.18))
		b.add_theme_font_size_override("font_size", 18)
		b.pressed.connect(_show_tab.bind(i))
		bar.add_child(b)
		_tab_buttons.append(b)
	bar.add_child(UI.label("   E / RB", 14, UI.MUTED, 0.8))

func _build_match_page() -> Control:
	var page := HBoxContainer.new()
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 16)

	var list := VBoxContainer.new()
	list.custom_minimum_size = Vector2(500, 0)
	list.add_theme_constant_override("separation", 6)
	page.add_child(list)
	var halves := [60.0, 120.0, 180.0]
	_add_row(0, list, "Duración por tiempo", ["1 minuto", "2 minutos", "3 minutos"],
		func(): return maxi(0, halves.find(GameData.half_duration_seconds)),
		func(i): GameData.half_duration_seconds = halves[i])
	_add_row(0, list, "Dificultad", ["Fácil", "Normal", "Difícil"],
		func(): return GameData.ai_difficulty,
		func(i): GameData.ai_difficulty = i)
	var stadiums: Array = []
	for s in GameData.STADIUM_NAMES:
		stadiums.append(STADIUM_LABELS.get(s, s))
	_add_row(0, list, "Estadio", stadiums,
		func(): return maxi(0, GameData.STADIUM_NAMES.find(GameData.selected_stadium)),
		func(i): GameData.selected_stadium = GameData.STADIUM_NAMES[i])
	_add_row(0, list, "Horario", ["Día", "Noche"],
		func(): return int(GameData.stadium_is_night),
		func(i): GameData.stadium_is_night = (i == 1))
	_add_row(0, list, "Clima", ["Despejado", "Lluvia"],
		func(): return int(GameData.stadium_is_rain),
		func(i): GameData.stadium_is_rain = (i == 1))

	# Vista previa 3D del estadio elegido
	var preview := PanelContainer.new()
	preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview.add_theme_stylebox_override("panel", UI.box(UI.PANEL, UI.CYAN, 2, 10, 4))
	page.add_child(preview)
	var holder := SubViewportContainer.new()
	holder.stretch = true
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.add_child(holder)
	_stadium_vp = SubViewport.new()
	_stadium_vp.own_world_3d = true
	_stadium_vp.msaa_3d = Viewport.MSAA_2X
	holder.add_child(_stadium_vp)
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color.WHITE
	_env.ambient_light_energy = 0.65
	var we := WorldEnvironment.new()
	we.environment = _env
	_stadium_vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 30, 0)
	_stadium_vp.add_child(sun)
	_stadium_cam = Camera3D.new()
	_stadium_cam.fov = 55.0
	_stadium_cam.far = 400.0
	_stadium_vp.add_child(_stadium_cam)

	var overlay := VBoxContainer.new()
	overlay.alignment = BoxContainer.ALIGNMENT_END
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.add_child(overlay)
	var tag := PanelContainer.new()
	tag.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	tag.add_theme_stylebox_override("panel", UI.box(Color(0.03, 0.05, 0.12, 0.85), UI.ACCENT, 0, 6, 10))
	overlay.add_child(tag)
	var texts := VBoxContainer.new()
	texts.add_theme_constant_override("separation", 0)
	tag.add_child(texts)
	_stadium_name = UI.label("", 24, UI.TEXT, 1.2, 0.18)
	texts.add_child(_stadium_name)
	_stadium_info = UI.label("", 14, UI.ACCENT, 0.8)
	texts.add_child(_stadium_info)
	return page

func _build_team_page() -> Control:
	var page := HBoxContainer.new()
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 12)

	var list := VBoxContainer.new()
	list.custom_minimum_size = Vector2(340, 0)
	list.add_theme_constant_override("separation", 6)
	page.add_child(list)
	_add_row(1, list, "Editar equipo", ["Local", "Visita"],
		func(): return _edit,
		func(i):
			_edit = i
			_clear_selection())
	_add_row(1, list, "Formación", GameData.FORMATIONS,
		func(): return maxi(0, GameData.FORMATIONS.find(GameData.resolve_formation(_side()))),
		func(i):
			if _side() == 1:
				GameData.away_formation = GameData.FORMATIONS[i]
				GameData.away_formation_manual = true
			else:
				GameData.home_formation = GameData.FORMATIONS[i]
				GameData.home_formation_manual = true)
	_add_row(1, list, "Mentalidad", ["Defensiva", "Normal", "Ofensiva"],
		func(): return GameData.away_tactic_level if _side() == 1 else GameData.home_tactic_level,
		func(i):
			if _side() == 1:
				GameData.away_tactic_level = i
			else:
				GameData.home_tactic_level = i)
	_add_row(1, list, "Fuera de juego", ["Normal", "Trampa"],
		func(): return int(GameData.away_offside_trap if _side() == 1 else GameData.home_offside_trap),
		func(i):
			if _side() == 1:
				GameData.away_offside_trap = (i == 1)
			else:
				GameData.home_offside_trap = (i == 1))
	_add_row(1, list, "Estado local", CONDITIONS,
		func(): return GameData.team_condition[0],
		func(i): GameData.team_condition[0] = i)
	_add_row(1, list, "Estado visita", CONDITIONS,
		func(): return GameData.team_condition[1],
		func(i): GameData.team_condition[1] = i)

	_subs_btn = UI.button("HACER CAMBIOS  ›", 16)
	_subs_btn.custom_minimum_size = Vector2(0, 46)
	_subs_btn.pressed.connect(func():
		_show_rival = false
		_refresh()
		_pitch.focus_slot(10))
	list.add_child(_subs_btn)

	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 4)
	page.add_child(mid)
	_pitch_title = UI.label("", 17, UI.ACCENT, 1.0, 0.18)
	mid.add_child(_pitch_title)
	_msg = UI.label("", 13, UI.MUTED, 0.4)
	_msg.clip_text = true
	_pitch = LineupPitch.new()
	_pitch.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_pitch.clip_contents = true
	mid.add_child(_pitch)
	mid.add_child(_msg)

	_pitch.picked.connect(_pick_slot)
	_pitch.laid_out.connect(_wire, CONNECT_DEFERRED)

	var side_panel := PanelContainer.new()
	side_panel.custom_minimum_size = Vector2(270, 0)
	side_panel.add_theme_stylebox_override("panel", UI.box(UI.PANEL, Color(1, 1, 1, 0.08), 1, 10, 8))
	page.add_child(side_panel)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 2)
	side_panel.add_child(rv)
	var tabs := HBoxContainer.new()
	rv.add_child(tabs)
	_bench_tab_btn = UI.button("SUPLENTES", 13)
	_rival_tab_btn = UI.button("RIVAL", 13)
	for b: Button in [_bench_tab_btn, _rival_tab_btn]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(b)
	_bench_tab_btn.pressed.connect(func():
		_show_rival = false
		_refresh())
	_rival_tab_btn.pressed.connect(func():
		_show_rival = true
		_clear_selection()
		_refresh())
	_list_box = VBoxContainer.new()
	_list_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 1)
	rv.add_child(_list_box)
	var reset := UI.button("ALINEACIÓN ORIGINAL", 13)
	_reset_btn = reset
	reset.pressed.connect(func():
		GameData.custom_lineups.erase(_tid(_edit))
		_clear_selection()
		_say("Se restauró la alineación original")
		_refresh())
	rv.add_child(reset)
	return page

# ---------- Cambios de jugadores ----------

func _say(text: String) -> void:
	_msg.text = text

func _clear_selection() -> void:
	_sel_slot = -1
	_sel_bench = -1
	if _msg != null:
		_say("Baja a HACER CAMBIOS y pulsa ENTER. Elige titular y luego suplente")

func _pick_slot(slot: int) -> void:
	if _sel_bench >= 0:
		_swap_with_bench(slot, _sel_bench)
	elif _sel_slot == slot:
		_clear_selection()
	elif _sel_slot >= 0:
		_swap_positions(_sel_slot, slot)
	else:
		_sel_slot = slot
		_say("Ve con las flechas al suplente (derecha) y pulsa ENTER  (ESC cancela)")
	SoundFX.play_sfx("kick")
	_refresh()

func _pick_bench(idx: int) -> void:
	if _sel_slot >= 0:
		_swap_with_bench(_sel_slot, idx)
	elif _sel_bench == idx:
		_clear_selection()
	else:
		_sel_bench = idx
		_say("Ahora elige al titular que sale  (ESC cancela)")
	SoundFX.play_sfx("kick")
	_refresh()
	if _sel_bench >= 0:
		_pitch.focus_slot(0)

func _ids() -> Array[int]:
	return MatchRules.lineup_for(_tid(_edit), GameData.resolve_formation(_edit))

func _store(ids: Array[int]) -> void:
	GameData.custom_lineups[_tid(_edit)] = {"formation": GameData.resolve_formation(_edit), "ids": ids}

func _is_gk(idx: int) -> bool:
	return str(GameData.get_player_record(_tid(_edit), idx).get("pos_group", "")) == "GK"

func _player_name(idx: int) -> String:
	return _short_name(str(GameData.get_player_record(_tid(_edit), idx).get("name", "")))

func _swap_with_bench(slot: int, idx: int) -> void:
	var ids := _ids()
	var out := ids[slot]
	_clear_selection()
	if _is_gk(out) != _is_gk(idx):
		_say("El portero solo se cambia por otro portero")
		return
	ids[slot] = idx
	_store(ids)
	_say("Entra %s, sale %s" % [_player_name(idx), _player_name(out)])

func _swap_positions(a: int, b: int) -> void:
	var ids := _ids()
	_clear_selection()
	if _is_gk(ids[a]) != _is_gk(ids[b]):
		_say("El portero no puede cambiar de puesto con un jugador de campo")
		return
	var tmp := ids[a]
	ids[a] = ids[b]
	ids[b] = tmp
	_store(ids)
	_say("%s y %s cambiaron de puesto" % [_player_name(ids[a]), _player_name(ids[b])])

func _list_row(text: String, ovr: int, marked: bool, on_press: Callable) -> Control:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 25)
	b.add_theme_stylebox_override("normal", UI.box(UI.ACCENT if marked else Color(1, 1, 1, 0.04), Color.TRANSPARENT, 0, 3, 0))
	b.add_theme_stylebox_override("hover", UI.box(UI.ACCENT if marked else UI.PANEL_LIGHT, UI.CYAN, 1, 3, 0))
	b.add_theme_stylebox_override("focus", UI.box(Color.TRANSPARENT, UI.CYAN, 2, 3, 0))
	b.add_theme_stylebox_override("pressed", UI.box(UI.ACCENT, UI.CYAN, 2, 3, 0))
	if on_press.is_valid():
		b.pressed.connect(on_press, CONNECT_DEFERRED)
	else:
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(line)
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.offset_left = 6
	line.offset_right = -6
	var col := UI.DARK if marked else UI.TEXT
	var who := UI.label(text, 14, col, 0.3)
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.clip_text = true
	who.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_child(who)
	var num := UI.label(str(ovr), 14, UI.DARK if marked else UI.ACCENT, 1.0)
	num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_child(num)
	return b

func _refresh_list() -> void:
	# Recordar que fila tenia el foco (mando / teclado)
	var focused := -1
	var owner_now := get_viewport().gui_get_focus_owner()
	if owner_now != null and owner_now.get_parent() == _list_box:
		focused = owner_now.get_index()
	for c in _list_box.get_children():
		_list_box.remove_child(c)
		c.queue_free()
	var rival := 1 - _edit
	var rival_unknown := rival == 1 and GameData.game_mode in ["cup", "world_cup"] and not GameData.cup_active
	if _show_rival:
		var title := "RIVAL POR SORTEAR" if rival_unknown else str(GameData.get_team(_tid(rival)).get("team_name", ""))
		_list_box.add_child(UI.label(title, 14, UI.CYAN, 1.0))
		for p in ([] if rival_unknown else _lineup(rival)):
			_list_box.add_child(_list_row("%2d  %s  %s" % [p["num"], p["pos"], p["name"]], p["ovr"], false, Callable()))
		return
	var starters := _ids()
	var roster: Array = GameData.get_team(_tid(_edit)).get("players", [])
	for i in range(roster.size()):
		if i in starters:
			continue
		var r: Dictionary = roster[i]
		var text := "%2d  %s  %s" % [int(r.get("shirt_number", i + 1)), str(r.get("position", "")), _short_name(str(r.get("name", "")))]
		_list_box.add_child(_list_row(text, int(ovr_of.call(r)), i == _sel_bench, _pick_bench.bind(i)))
	if focused >= 0 and focused < _list_box.get_child_count():
		(_list_box.get_child(focused) as Control).grab_focus.call_deferred()

func _build_bottom_bar() -> void:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 14)
	add_child(bar)
	var back := UI.button("‹  VOLVER", 20)
	back.custom_minimum_size = Vector2(180, 50)
	back.pressed.connect(func(): back_pressed.emit())
	bar.add_child(back)
	_back_btn = back
	var hint := UI.label("↑ ↓ ← → moverte y cambiar   ·   ENTER elegir   ·   Q / E pestaña   ·   ESC volver", 14, UI.MUTED)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(hint)
	_kickoff_btn = UI.button("¡SAQUE INICIAL!", 24, true)
	_kickoff_btn.custom_minimum_size = Vector2(300, 50)
	_kickoff_btn.pressed.connect(func(): kickoff_pressed.emit())
	bar.add_child(_kickoff_btn)

## Fila estilo FIFA: nombre a la izquierda, ‹ valor › a la derecha; la fila activa se ilumina.
func _add_row(tab: int, parent: Control, text: String, items: Array, getter: Callable, setter: Callable) -> void:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 52)
	var normal := UI.box(UI.PANEL, Color(1, 1, 1, 0.07), 1, 4, 0)
	var active := UI.box(UI.ACCENT, UI.ACCENT, 0, 4, 0)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", UI.box(UI.PANEL_LIGHT, UI.CYAN, 1, 4, 0))
	btn.add_theme_stylebox_override("pressed", active)
	btn.add_theme_stylebox_override("focus", active)
	parent.add_child(btn)

	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(line)
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.offset_left = 14
	line.offset_right = -8
	var name_l := UI.label(text, 16, UI.TEXT, 0.8)
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_child(name_l)
	var arrows: Array[Button] = []
	var value := UI.label("", 16, UI.TEXT, 1.0)
	value.custom_minimum_size = Vector2(150 if tab == 0 else 100, 0)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var row := {"btn": btn, "name": name_l, "value": value, "arrows": arrows, "items": items, "get": getter, "set": setter}
	for dir in [-1, 1]:
		var a := Button.new()
		a.text = "‹" if dir < 0 else "›"
		a.flat = true
		a.focus_mode = Control.FOCUS_NONE
		a.custom_minimum_size = Vector2(32, 0)
		a.add_theme_font_size_override("font_size", 28)
		a.pressed.connect(func():
			btn.grab_focus()
			_step(row, dir))
		arrows.append(a)
	line.add_child(arrows[0])
	line.add_child(value)
	line.add_child(arrows[1])

	btn.gui_input.connect(func(event: InputEvent):
		for dir in [-1, 1]:
			if event.is_action_pressed("ui_left" if dir < 0 else "ui_right", true):
				btn.accept_event()
				_step(row, dir))
	btn.focus_entered.connect(_paint_row.bind(row, true))
	btn.focus_exited.connect(_paint_row.bind(row, false))
	_paint_row(row, false)
	_rows[tab].append(row)

func _paint_row(row: Dictionary, focused: bool) -> void:
	var col := UI.DARK if focused else UI.TEXT
	(row["name"] as Label).add_theme_color_override("font_color", col)
	(row["value"] as Label).add_theme_color_override("font_color", col)
	for a: Button in row["arrows"]:
		for k in ["font_color", "font_hover_color", "font_pressed_color"]:
			a.add_theme_color_override(k, col)

func _step(row: Dictionary, dir: int) -> void:
	var n: int = (row["items"] as Array).size()
	(row["set"] as Callable).call(posmod(int((row["get"] as Callable).call()) + dir, n))
	SoundFX.play_sfx("kick")
	_refresh()

# ---------- Actualizacion ----------

func _side() -> int:
	return _edit

func _tid(side: int) -> int:
	return GameData.home_team_id if side == 0 else GameData.away_team_id

func _short_name(full: String) -> String:
	var parts := full.strip_edges().split(" ", false)
	return full if parts.is_empty() else parts[parts.size() - 1]

func _lineup(side: int) -> Array:
	var roster: Array = GameData.get_team(_tid(side)).get("players", [])
	var template: Array = MatchRules.FORMATION_TEMPLATES.get(GameData.resolve_formation(side), MatchRules.FORMATION_TEMPLATES["4-4-2"])
	var ids: Array[int] = MatchRules.lineup_for(_tid(side), GameData.resolve_formation(side))
	var out: Array = []
	for i in range(mini(11, ids.size())):
		if ids[i] < 0 or ids[i] >= roster.size():
			continue
		var p: Dictionary = roster[ids[i]]
		out.append({
			"x": float(template[i]["x"]), "z": float(template[i]["z"]),
			"num": int(p.get("shirt_number", ids[i] + 1)), "name": _short_name(str(p.get("name", ""))),
			"pos": str(p.get("position", "")), "ovr": int(ovr_of.call(p)),
		})
	return out

func _refresh() -> void:
	for tab_rows in _rows:
		for row in tab_rows:
			(row["value"] as Label).text = str(row["items"][int((row["get"] as Callable).call())])

	for side in range(2):
		var tid := _tid(side)
		var b: Dictionary = _banner[side]
		var tname := str(GameData.get_team(tid).get("team_name", "Team"))
		var unknown := side == 1 and GameData.game_mode in ["cup", "world_cup"] and not GameData.cup_active
		(b["name"] as Label).text = "POR SORTEAR" if unknown else ("SECRET TEAM" if tname.begins_with("All Stars /") else tname.to_upper())
		(b["flag"] as TextureRect).texture = null if unknown else GameData.get_team_flag_texture(tid)
		(b["sub"] as Label).text = "VISITA" if unknown else "%s  ·  %s" % ["LOCAL" if side == 0 else "VISITA", GameData.resolve_formation(side)]
		var stars: Control = b["stars"]
		stars.value = 0.0 if unknown else float(stars_of.call(tid))
		stars.queue_redraw()

	var side := _side()
	_pitch_title.text = "%s  ·  %s  ·  %s" % ["VISITA" if side == 1 else "LOCAL", str(GameData.get_team(_tid(side)).get("team_name", "")).to_upper(), GameData.resolve_formation(side)]
	_pitch.players = _lineup(side)
	_pitch.team_color = GameData.get_team_primary_color(_tid(side))
	_pitch.selected = _sel_slot
	_pitch.layout_slots()
	_pitch.queue_redraw()
	_bench_tab_btn.modulate.a = 0.55 if _show_rival else 1.0
	_rival_tab_btn.modulate.a = 1.0 if _show_rival else 0.55
	_refresh_list()
	_wire()

	_stadium_name.text = str(STADIUM_LABELS.get(GameData.selected_stadium, GameData.selected_stadium)).to_upper()
	_stadium_info.text = "%s  ·  %s" % ["Noche" if _is_night() else "Día", "Lluvia" if GameData.stadium_is_rain else "Despejado"]
	if _tab == 0 and is_visible_in_tree():
		_load_stadium()

func _is_night() -> bool:
	return GameData.stadium_is_night or GameData.selected_stadium == "GRDM_FN"

## Usa el mismo constructor de estadios que el partido.
func _load_stadium() -> void:
	var key := "%s|%s|%s|%d|%d" % [GameData.selected_stadium, _is_night(), GameData.stadium_is_rain, GameData.home_team_id, GameData.away_team_id]
	if key == _stadium_key:
		return
	_stadium_key = key
	_free_stadium()
	_env.background_color = Color("060a18") if _is_night() else (Color("6f7f91") if GameData.stadium_is_rain else Color("7fb2e5"))
	_stadium_node = PitchBuilder.new()
	_stadium_vp.add_child(_stadium_node)

func _free_stadium() -> void:
	if _stadium_node != null:
		_stadium_vp.remove_child(_stadium_node)
		_stadium_node.queue_free()
		_stadium_node = null

func _on_visibility() -> void:
	if not is_visible_in_tree():
		_free_stadium()
		_stadium_key = ""

## Conecta las flechas del teclado entre todas las zonas de la pantalla.
func _wire() -> void:
	if not is_inside_tree():
		return
	var rows: Array[Control] = []
	for row in _rows[_tab]:
		var b: Button = row["btn"]
		if b.visible:
			rows.append(b)
	if _tab == 1:
		rows.append(_subs_btn)
	var spot := _pitch.spot(10) if _tab == 1 else null
	for i in range(rows.size()):
		var right: Control = _pitch.spot(0) if rows[i] == _subs_btn else null
		UI.link(rows[i], rows[i - 1] if i > 0 else null, rows[i + 1] if i + 1 < rows.size() else _kickoff_btn, null, right)
	var last: Control = rows[rows.size() - 1]
	UI.link(_back_btn, last, null, null, _kickoff_btn)
	UI.link(_kickoff_btn, _reset_btn if _tab == 1 else last, null, _back_btn, null)
	if _tab != 1:
		return

	var listed: Array[Control] = []
	for c in _list_box.get_children():
		if c is Button and (c as Button).focus_mode != Control.FOCUS_NONE:
			listed.append(c)
	var first: Control = listed[0] if not listed.is_empty() else _reset_btn
	UI.link(_bench_tab_btn, null, first, spot, _rival_tab_btn)
	UI.link(_rival_tab_btn, null, first, _bench_tab_btn, null)
	for i in range(listed.size()):
		UI.link(listed[i], listed[i - 1] if i > 0 else _bench_tab_btn, listed[i + 1] if i + 1 < listed.size() else _reset_btn, spot, null)
	UI.link(_reset_btn, listed[listed.size() - 1] if not listed.is_empty() else _bench_tab_btn, _kickoff_btn, spot, null)
	_pitch.wire(_subs_btn, first)

## True si el foco esta en la cancha o en el panel de suplentes.
func _in_subs_zone() -> bool:
	var f := get_viewport().gui_get_focus_owner()
	return f != null and (f.get_parent() == _pitch or f.get_parent() == _list_box or f in [_bench_tab_btn, _rival_tab_btn, _reset_btn])

func _show_tab(tab: int, focus_first: bool = true) -> void:
	_tab = tab
	(_rows[1][0]["btn"] as Button).visible = GameData.is_two_player or GameData.is_ai_vs_ai
	for i in range(2):
		_pages[i].visible = i == tab
		var b := _tab_buttons[i]
		var style := UI.box(Color.WHITE if i == tab else UI.PANEL, UI.ACCENT, 0, 2, 8)
		if i == tab:
			style.border_width_bottom = 5
		for k in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(k, style)
		for k in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(k, UI.DARK if i == tab else UI.MUTED)
	if focus_first:
		_refresh()
	_wire()
	if focus_first:
		(_rows[tab][0 if (tab == 0 or (_rows[1][0]["btn"] as Button).visible) else 1]["btn"] as Button).grab_focus.call_deferred()

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or event.is_echo() or not event.is_pressed():
		return
	if event.is_action_pressed("ui_cancel") and (_sel_slot >= 0 or _sel_bench >= 0):
		get_viewport().set_input_as_handled()
		_clear_selection()
		_refresh()
		return
	if event.is_action_pressed("ui_cancel") and _tab == 1 and _in_subs_zone():
		get_viewport().set_input_as_handled()
		_subs_btn.grab_focus()
		return
	var tab := -1
	if event is InputEventKey:
		match (event as InputEventKey).keycode:
			KEY_Q: tab = 0
			KEY_E: tab = 1
	elif event is InputEventJoypadButton:
		match (event as InputEventJoypadButton).button_index:
			JOY_BUTTON_LEFT_SHOULDER: tab = 0
			JOY_BUTTON_RIGHT_SHOULDER: tab = 1
	if tab >= 0 and tab != _tab:
		get_viewport().set_input_as_handled()
		SoundFX.play_sfx("kick")
		_show_tab(tab)

func _process(delta: float) -> void:
	if _stadium_node == null or not is_visible_in_tree():
		return
	_time += delta
	var ang := sin(_time * 0.12) * 0.7
	_stadium_cam.position = Vector3(sin(ang) * 58.0, 27.0, cos(ang) * 58.0)
	_stadium_cam.look_at(Vector3(0.0, 0.0, -8.0))


## Cancha con los 11 titulares (mismas posiciones que se usan en el partido). Se ataca a la derecha.
class LineupPitch extends Control:
	signal picked(slot: int)
	signal laid_out
	var players: Array = []
	var team_color: Color = Color.CYAN
	var selected := -1
	var _spots: Array[Button] = []

	func _ready() -> void:
		resized.connect(func():
			layout_slots()
			queue_redraw()
			laid_out.emit())
		for i in range(11):
			var b := Button.new()
			b.flat = true
			b.size = Vector2(92, 56)
			for k in ["normal", "hover", "pressed", "focus"]:
				b.add_theme_stylebox_override(k, StyleBoxEmpty.new())
			b.pressed.connect(func(): picked.emit(i))
			b.focus_entered.connect(queue_redraw)
			b.focus_exited.connect(queue_redraw)
			b.mouse_entered.connect(b.grab_focus)
			add_child(b)
			_spots.append(b)

	func _spot(p: Dictionary) -> Vector2:
		return Vector2(remap(p["x"], -49.5, -3.5, size.x * 0.075, size.x * 0.90), size.y * (0.48 + p["z"] / 59.0))

	func layout_slots() -> void:
		for i in range(mini(_spots.size(), players.size())):
			_spots[i].position = _spot(players[i]) - Vector2(46, 20)

	func focus_slot(i: int) -> void:
		_spots[i].grab_focus.call_deferred()

	func spot(i: int) -> Button:
		return _spots[i]

	## Flechas entre jugadores segun su posicion en la cancha.
	## En el borde izquierdo se sale a las opciones; en el derecho, a los suplentes.
	func wire(left_exit: Control, right_exit: Control) -> void:
		for i in range(mini(_spots.size(), players.size())):
			UI.link(_spots[i],
				_nearest(i, Vector2.UP, null), _nearest(i, Vector2.DOWN, null),
				_nearest(i, Vector2.LEFT, left_exit), _nearest(i, Vector2.RIGHT, right_exit))

	func _nearest(from: int, dir: Vector2, fallback: Control) -> Control:
		var best: Control = fallback
		var best_score := INF
		var origin := _spot(players[from])
		for i in range(mini(_spots.size(), players.size())):
			if i == from:
				continue
			var d := _spot(players[i]) - origin
			var ahead := d.dot(dir)
			if ahead < 12.0:
				continue
			var score := ahead + absf(d.cross(dir)) * 1.8
			if score < best_score:
				best_score = score
				best = _spots[i]
		return best

	func _draw() -> void:
		var w := size.x
		var h := size.y
		for i in range(10):
			draw_rect(Rect2(w * i / 10.0, 0, w / 10.0 + 1.0, h), Color("14532d") if i % 2 == 0 else Color("176035"))
		var line := Color(1, 1, 1, 0.45)
		draw_rect(Rect2(6, 6, w - 12, h - 12), line, false, 2.0)
		draw_line(Vector2(w * 0.5, 6), Vector2(w * 0.5, h - 6), line, 2.0)
		draw_arc(size * 0.5, h * 0.14, 0.0, TAU, 40, line, 2.0)
		for x in [6.0, w - 6.0 - w * 0.13]:
			draw_rect(Rect2(x, h * 0.24, w * 0.13, h * 0.52), line, false, 2.0)

		var f := UI.font(0.9)
		var ink := Color("070b1c") if team_color.get_luminance() > 0.55 else Color.WHITE
		for i in range(players.size()):
			var p: Dictionary = players[i]
			var pos := _spot(p)
			if i == selected:
				draw_circle(pos, 24.0, Color("c6ff1a"))
			if i < _spots.size() and _spots[i].has_focus():
				draw_arc(pos, 23.0, 0.0, TAU, 32, Color("19e6ff"), 5.0, true)
				draw_arc(pos, 27.0, 0.0, TAU, 32, Color.WHITE, 2.0, true)
			draw_circle(pos, 17.0, Color(1, 1, 1, 0.9))
			draw_circle(pos, 14.5, Color("f5c518") if p["pos"] == "POR" else team_color)
			var num_col := Color("070b1c") if p["pos"] == "POR" else ink
			draw_string(f, pos + Vector2(-17, 5), str(p["num"]), HORIZONTAL_ALIGNMENT_CENTER, 34, 14, num_col)
			draw_rect(Rect2(pos + Vector2(-46, 18), Vector2(92, 17)), Color(0.03, 0.05, 0.12, 0.88))
			draw_string(f, pos + Vector2(-44, 31), str(p["name"]), HORIZONTAL_ALIGNMENT_CENTER, 66, 12, Color.WHITE)
			draw_string(f, pos + Vector2(22, 31), str(p["ovr"]), HORIZONTAL_ALIGNMENT_RIGHT, 22, 12, Color("c6ff1a"))
