extends Control
## Selector de equipos estilo FIFA. Paso 1: equipos. Paso 2: ajustes del partido y tacticas.

const UI := preload("res://scripts/ui/fifa_ui.gd")
const Hub := preload("res://scripts/ui/prematch_hub.gd")
const BG_DIR := "res://assets/textures/ui_and_bg/BACKGROUNDS/"
# Continentes segun los team_id de la base de datos actual

var _cards: Array[Dictionary] = [{}, {}]
var _teams_page: Control
var _setup_page: Control
var _side_page: Control
var _kit_page: Control
var _kit_btn: Button
var _kit_back: Button
var _teams_back: Button
var _region_rows: Array[Control] = [null, null]
var _division_rows: Array[Control] = [null, null]
var _kit_views: Array[Dictionary] = []
var _pad1: PadIcon
var _pad2: PadIcon
var _choice: int = -1  # -1 = local, 0 = CPU vs CPU, 1 = visitante
var _p2_joined: bool = false
var _p1_tag: Label
var _p2_tag: Label
var _title: Label
var _next_btn: Button

func _ready() -> void:
	UI.add_background(self, BG_DIR + "we3_bg_stadium_night.png")
	var margin := MarginContainer.new()
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 48)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	add_child(UI.full_rect(margin))

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	margin.add_child(root)
	_title = UI.label("", 34, UI.TEXT, 1.2, 0.2)
	root.add_child(_title)

	_teams_page = _build_teams_page()
	root.add_child(_teams_page)
	_setup_page = _build_setup_page()
	root.add_child(_setup_page)

	SoundFX.play_music("08SELECT")
	_preload_models()
	_kit_page = _build_kit_page()
	root.add_child(_kit_page)
	_kit_page.visible = false
	_side_page = _build_side_page()
	root.add_child(_side_page)
	_choice = 0 if GameData.is_ai_vs_ai else (1 if GameData.human_side == 1 else -1)
	_p2_joined = GameData.is_two_player
	_refresh()
	if GameData.is_champions_match():
		_apply_sides()
		_show_kits()   # los equipos ya los fija el calendario
		_kit_back.text = "‹  COPA"
	elif GameData.game_mode == "option":
		_show_page(true)
	elif _has_side_screen():
		_show_sides()
	else:
		_set_side(-1)
		_show_page(false)

func _input(event: InputEvent) -> void:
	if event.is_echo() or not event.is_pressed():
		return
	if _side_page.visible:
		_side_input(event)
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _setup_page.visible:
			_show_kits()
		elif _kit_page.visible:
			_show_page(false)
		elif _has_side_screen():
			_show_sides()
		else:
			_back_to_menu()
		return
	if not _teams_page.visible and not _kit_page.visible:
		return
	var side := -1
	if event is InputEventKey:
		match (event as InputEventKey).keycode:
			KEY_Q: side = 0
			KEY_E: side = 1
	elif event is InputEventJoypadButton:
		match (event as InputEventJoypadButton).button_index:
			JOY_BUTTON_LEFT_SHOULDER: side = 0
			JOY_BUTTON_RIGHT_SHOULDER: side = 1
	if side >= 0:
		get_viewport().set_input_as_handled()
		var row: Control = _kit_views[side]["sleeve_row"] if _kit_page.visible else _cards[side]["team_row"]
		row.grab_focus()

# ---------- Paso 0: elegir lado ----------

func _has_side_screen() -> bool:
	# En copas el jugador siempre es local (asi avanza el torneo)
	return not GameData.game_mode in ["cup", "world_cup", "option"]

func _build_side_page() -> Control:
	var page := VBoxContainer.new()
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 10)
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(row)
	row.add_child(_side_text("LOCAL", -PI / 2))
	var lanes := VBoxContainer.new()
	lanes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lanes.alignment = BoxContainer.ALIGNMENT_CENTER
	lanes.add_theme_constant_override("separation", 60)
	row.add_child(lanes)
	row.add_child(_side_text("VISITA", PI / 2))

	for player in [1, 2]:
		var lane := Control.new()
		lane.custom_minimum_size = Vector2(0, 130)
		lanes.add_child(lane)
		var pad := PadIcon.new()
		pad.size = Vector2(240, 130)
		lane.add_child(pad)
		var tag := _centered("", 18)
		tag.position = Vector2(0, 100)
		tag.size = Vector2(240, 26)
		pad.add_child(tag)
		lane.resized.connect(_place_pads)
		if player == 1:
			_pad1 = pad
			_p1_tag = tag
		else:
			_pad2 = pad
			_p2_tag = tag
			pad.gui_input.connect(func(e: InputEvent):
				if e is InputEventMouseButton and e.pressed:
					_set_p2(not _p2_joined))
	_pad1.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			var x: float = (e as InputEventMouseButton).position.x
			_set_side(_choice + (-1 if x < 120.0 else 1)))

	var hint := _centered("← → elegir lado   ·   Jugador 2: segundo mando o teclado numérico 6 (entrar) / 4 (salir)   ·   ENTER confirmar   ·   ESC volver", 14, UI.MUTED, 0.4)
	page.add_child(hint)
	return page

func _side_input(event: InputEvent) -> void:
	if not event is InputEventMouse:
		get_viewport().set_input_as_handled()
	var pad2 := event is InputEventJoypadButton and event.device == 1
	if pad2 or (event is InputEventKey and (event as InputEventKey).keycode in [KEY_KP_4, KEY_KP_6]) or (event is InputEventJoypadMotion and event.device == 1):
		if event.is_action_pressed("p2_move_right") or (pad2 and (event as InputEventJoypadButton).button_index in [JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_A]):
			_set_p2(true)
		elif event.is_action_pressed("p2_move_left") or (pad2 and (event as InputEventJoypadButton).button_index in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_B]):
			_set_p2(false)
		return
	if event.is_action_pressed("ui_cancel"):
		_back_to_menu()
	elif event.is_action_pressed("ui_left"):
		_set_side(_choice - 1)
	elif event.is_action_pressed("ui_right"):
		_set_side(_choice + 1)
	elif event.is_action_pressed("ui_accept"):
		SoundFX.play_sfx("whistle")
		_show_page(false)

func _set_side(choice: int) -> void:
	_choice = clampi(choice, -1, 1)
	if _choice != -1:
		_p2_joined = false  # con 2 jugadores, el 1 siempre es local
	_apply_sides()
	SoundFX.play_sfx("kick")

func _set_p2(joined: bool) -> void:
	_p2_joined = joined
	if joined:
		_choice = -1
	_apply_sides()
	SoundFX.play_sfx("kick")

func _apply_sides() -> void:
	GameData.is_ai_vs_ai = _choice == 0
	GameData.is_two_player = _p2_joined
	GameData.human_side = 1 if _choice == 1 else 0
	_p1_tag.text = "CPU vs CPU" if _choice == 0 else "JUGADOR 1"
	_p2_tag.text = "JUGADOR 2" if _p2_joined else "CPU"
	_pad1.color = Color("8a91a8") if _choice == 0 else UI.ACCENT
	_pad2.color = UI.CYAN if _p2_joined else Color("565d75")
	_pad1.queue_redraw()
	_pad2.queue_redraw()
	_place_pads()
	for side in range(2):
		var who := "CPU"
		if _p2_joined:
			who = "JUGADOR %d" % (side + 1)
		elif _choice != 0 and side == GameData.human_side:
			who = "TÚ"
		(_cards[side]["who"] as Label).text = who

## Mueve cada mando a la izquierda (local), al centro o a la derecha (visita).
func _place_pads() -> void:
	if _pad1 == null or _pad2 == null:
		return
	for pair in [[_pad1, _choice], [_pad2, 1 if _p2_joined else 0]]:
		var pad: Control = pair[0]
		var lane := pad.get_parent() as Control
		pad.position.x = (lane.size.x - pad.size.x) * (0.5 + 0.38 * pair[1])

func _show_sides() -> void:
	_side_page.visible = true
	_kit_page.visible = false
	_teams_page.visible = false
	_setup_page.visible = false
	_title.text = "ELIGE TU LADO"
	get_viewport().gui_release_focus()
	_apply_sides()

# ---------- Paso 1: equipos ----------

func _build_teams_page() -> Control:
	var page := VBoxContainer.new()
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 10)

	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 28)
	page.add_child(row)
	row.add_child(_side_text("LOCAL", -PI / 2))
	row.add_child(_build_card(0))
	var vs := UI.label("VS", 54, UI.ACCENT, 1.4, 0.25)
	vs.custom_minimum_size = Vector2(150, 0)
	vs.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vs.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(vs)
	row.add_child(_build_card(1))
	row.add_child(_side_text("VISITA", PI / 2))

	var hint_text := "↑ ↓ elegir fila   ·   ← → cambiar   ·   Q / E (LB / RB) local o visita   ·   ENTER elegir equipo   ·   ESC volver"
	if GameData.game_mode in ["cup", "world_cup"]:
		hint_text = "En torneo el rival se sortea al empezar   ·   ← → cambiar   ·   ESC volver"
	var hint := UI.label(hint_text, 14, UI.MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(hint)

	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 14)
	page.add_child(btns)
	var back := UI.button("VOLVER", 20)
	back.custom_minimum_size = Vector2(180, 50)
	back.pressed.connect(func():
		if _has_side_screen():
			_show_sides()
		else:
			_back_to_menu())
	btns.add_child(back)
	_teams_back = back
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btns.add_child(spacer)
	_next_btn = UI.button("CONTINUAR  ›", 22, true)
	_next_btn.custom_minimum_size = Vector2(260, 50)
	_next_btn.pressed.connect(_show_kits)
	btns.add_child(_next_btn)
	return page

func _side_text(text: String, angle: float) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(80, 0)
	var l := UI.label(text, 62, Color(1, 1, 1, 0.55), 1.4)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size = Vector2(380, 80)
	l.pivot_offset = l.size * 0.5
	l.rotation = angle
	holder.add_child(l)
	holder.resized.connect(func(): l.position = (holder.size - l.size) * 0.5)
	return holder

## Fila enfocable con flechas: izquierda/derecha cambia el valor, ENTER o clic la confirma.
func _selector_row(height: float, on_step: Callable) -> Dictionary:
	var row := Button.new()
	row.custom_minimum_size = Vector2(0, height)
	var normal := UI.box(UI.PANEL, Color(1, 1, 1, 0.08), 1, 12, 0)
	var active := UI.box(UI.PANEL_LIGHT, UI.CYAN, 3, 12, 0)
	row.add_theme_stylebox_override("normal", normal)
	row.add_theme_stylebox_override("hover", normal)
	row.add_theme_stylebox_override("pressed", active)
	row.add_theme_stylebox_override("focus", active)
	row.gui_input.connect(func(event: InputEvent):
		for dir in [-1, 1]:
			if event.is_action_pressed("ui_left" if dir < 0 else "ui_right", true):
				row.accept_event()
				on_step.call(dir)
	)
	for dir in [-1, 1]:
		var arrow := Button.new()
		arrow.text = "◀" if dir < 0 else "▶"
		arrow.flat = true
		arrow.focus_mode = Control.FOCUS_NONE
		arrow.add_theme_font_size_override("font_size", 20)
		row.add_child(arrow)
		arrow.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE if dir < 0 else Control.PRESET_RIGHT_WIDE)
		if dir < 0:
			arrow.offset_right = 56
		else:
			arrow.offset_left = -56
		arrow.pressed.connect(func():
			row.grab_focus()
			on_step.call(dir)
		)
	var body := VBoxContainer.new()
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_theme_constant_override("separation", 8)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(body)
	body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return {"row": row, "body": body}

func _centered(text: String, size: int, color: Color = UI.TEXT, bold: float = 0.8) -> Label:
	var l := UI.label(text, size, color, bold)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

func _build_card(side: int) -> Control:
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(380, 0)
	v.add_theme_constant_override("separation", 8)

	var region := _selector_row(62, func(dir): _cycle_region(side, dir))
	v.add_child(region["row"])
	_region_rows[side] = region["row"]
	var region_name := _centered("", 20)
	region["body"].add_child(region_name)

	var team := _selector_row(0, func(dir): _cycle(side, dir))
	(team["row"] as Button).size_flags_vertical = Control.SIZE_EXPAND_FILL
	(team["row"] as Button).pressed.connect(func(): _confirm(side))
	(region["row"] as Button).pressed.connect(func(): (team["row"] as Control).grab_focus())
	v.add_child(team["row"])
	var body: VBoxContainer = team["body"]
	var who := _centered("", 15, UI.CYAN, 1.0)
	body.add_child(who)
	var team_name := _centered("", 26, UI.TEXT, 1.0)
	body.add_child(team_name)
	var flag := UI.picture(null, Vector2(220, 138))
	body.add_child(flag)
	var stars := UI.HalfStars.new()
	stars.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(stars)

	var stats := HBoxContainer.new()
	stats.alignment = BoxContainer.ALIGNMENT_CENTER
	stats.add_theme_constant_override("separation", 34)
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(stats)
	var nums: Array[Label] = []
	for stat_name in ["ATQ", "MED", "DEF"]:
		var col := VBoxContainer.new()
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(_centered(stat_name, 14, UI.MUTED))
		var num := _centered("", 30)
		col.add_child(num)
		stats.add_child(col)
		nums.append(num)
	var ready := _centered("✔ ELEGIDO", 18, UI.ACCENT, 1.0)
	ready.modulate.a = 0.0
	body.add_child(ready)

	# Cuadro de la liga, debajo del equipo: flechas para pasar de division
	var division := _selector_row(74, func(dir): _cycle_division(side, dir))
	v.add_child(division["row"])
	_division_rows[side] = division["row"]
	(division["row"] as Button).pressed.connect(func(): (team["row"] as Control).grab_focus())
	var league_name := _centered("", 20, UI.TEXT, 1.0)
	division["body"].add_child(league_name)
	var division_name := _centered("", 14, UI.MUTED)
	division["body"].add_child(division_name)

	_cards[side] = {"league_name": league_name, "division_name": division_name, "region": region_name, "team_row": team["row"], "name": team_name, "flag": flag, "stars": stars, "nums": nums, "ready": ready, "who": who}
	return v

# ---------- Uniformes: capitan en 3D ----------

## Carga en segundo plano los archivos pesados de los capitanes, para que
## la pantalla de uniformes no se congele al abrirla.
func _preload_models() -> void:
	var paths: Array[String] = [
		"res://assets/3d/players/messi_moderno/messi_moderno.glb",
		"res://assets/3d/players/messi/arm_limpio.png",
	]
	for info in PlayerAnimCache.ANIM_MAP.values():
		paths.append(info["path"])
	for path in paths:
		if ResourceLoader.exists(path) and not ResourceLoader.has_cached(path):
			ResourceLoader.load_threaded_request(path)

## Sin luces el modelo se ve como una silueta negra.
func _add_lights(vp: SubViewport) -> void:
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.78, 0.85)
	env.ambient_light_energy = 0.6
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	vp.add_child(world_env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-30.0, 25.0, 0.0)
	key.light_energy = 1.0
	vp.add_child(key)

func _build_kit_page() -> Control:
	var page := VBoxContainer.new()
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 10)
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 12)
	page.add_child(row)
	row.add_child(_side_text("LOCAL", -PI / 2))

	var views: Array[Dictionary] = []
	for side in range(2):
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var holder := SubViewportContainer.new()
		holder.stretch = true
		holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
		col.add_child(holder)
		var vp := SubViewport.new()
		vp.own_world_3d = true
		vp.transparent_bg = true
		vp.msaa_3d = Viewport.MSAA_2X
		holder.add_child(vp)
		var cam := Camera3D.new()
		cam.fov = 30.0
		cam.position = Vector3(0.0, 1.0, 4.4)
		vp.add_child(cam)
		_add_lights(vp)
		var captain := _centered("", 20, UI.TEXT, 1.0)
		col.add_child(captain)
		views.append({"col": col, "vp": vp, "captain": captain, "player": null, "key": ""})

	var kits := HBoxContainer.new()
	kits.add_theme_constant_override("separation", 24)
	for side in range(2):
		var box := VBoxContainer.new()
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		box.custom_minimum_size = Vector2(240, 0)
		var head := _centered("", 17, UI.MUTED, 1.0)
		box.add_child(head)
		var shirt := UI.Shirt.new()
		box.add_child(shirt)
		var team := _centered("", 20, UI.TEXT, 1.0)
		box.add_child(team)
		var sleeves := _selector_row(46, func(_dir): _toggle_sleeves(side))
		(sleeves["row"] as Button).pressed.connect(func(): _toggle_sleeves(side))
		var sleeve_text := _centered("", 15, UI.TEXT, 1.0)
		sleeves["body"].add_child(sleeve_text)
		box.add_child(sleeves["row"])
		views[side]["sleeve_row"] = sleeves["row"]
		views[side]["sleeve_text"] = sleeve_text
		kits.add_child(box)
		views[side]["head"] = head
		views[side]["shirt"] = shirt
		views[side]["team"] = team
	row.add_child(views[0]["col"])
	row.add_child(kits)
	row.add_child(views[1]["col"])
	row.add_child(_side_text("VISITA", PI / 2))
	_kit_views = views

	page.add_child(_centered("← → mangas cortas / largas   ·   Q / E (LB / RB) cambiar local o visita   ·   ESC volver", 14, UI.MUTED, 0.4))

	var btns := HBoxContainer.new()
	page.add_child(btns)
	var back := UI.button("‹  EQUIPOS", 20)
	_kit_back = back
	back.custom_minimum_size = Vector2(180, 50)
	back.pressed.connect(func(): _show_page(false))
	btns.add_child(back)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btns.add_child(spacer)
	_kit_btn = UI.button("CONTINUAR  ›", 22, true)
	_kit_btn.custom_minimum_size = Vector2(260, 50)
	_kit_btn.pressed.connect(func(): _show_page(true))
	btns.add_child(_kit_btn)
	return page

func _show_kits() -> void:
	_side_page.visible = false
	_teams_page.visible = false
	_setup_page.visible = false
	_kit_page.visible = true
	_title.text = "UNIFORMES"
	for side in range(2):
		var view: Dictionary = _kit_views[side]
		var tid := GameData.home_team_id if side == 0 else GameData.away_team_id
		# En copas el rival se sortea al empezar
		var unknown := side == 1 and GameData.game_mode in ["cup", "world_cup"] and not GameData.cup_active
		var shirt: Control = view["shirt"]
		shirt.main_color = Color("565d75") if unknown else GameData.get_team_primary_color(tid)
		shirt.trim_color = Color("333950") if unknown else GameData.get_team_secondary_color(tid)
		shirt.queue_redraw()
		(view["head"] as Label).text = "UNIFORME " + ("LOCAL" if side == 0 else "VISITA")
		(view["team"] as Label).text = "Por sortear" if unknown else str(GameData.get_team(tid).get("team_name", ""))
		(view["sleeve_row"] as Button).disabled = unknown
		_paint_sleeves(side)
	_wire_kits()
	_kit_btn.grab_focus.call_deferred()
	_load_captains()

## Primero se dibuja la pantalla y despues entran los capitanes, uno por cuadro.
func _load_captains() -> void:
	for side in range(2):
		await get_tree().process_frame
		if not _kit_page.visible:
			return
		var view: Dictionary = _kit_views[side]
		var tid := GameData.home_team_id if side == 0 else GameData.away_team_id
		var unknown := side == 1 and GameData.game_mode in ["cup", "world_cup"] and not GameData.cup_active
		var key := "" if unknown else "%d-%d" % [tid, _captain_index(tid)]
		if view["player"] != null and view["key"] == key:
			(view["player"] as Player).redress()
			continue
		_clear_captain(side)
		if not unknown:
			_spawn_captain(side, tid)
			view["key"] = key

func _long_sleeves(side: int) -> bool:
	return GameData.home_long_sleeves if side == 0 else GameData.away_long_sleeves

func _paint_sleeves(side: int) -> void:
	var view: Dictionary = _kit_views[side]
	(view["sleeve_text"] as Label).text = "MANGAS LARGAS" if _long_sleeves(side) else "MANGAS CORTAS"
	var shirt: Control = view["shirt"]
	shirt.long_sleeves = _long_sleeves(side)
	shirt.queue_redraw()

func _toggle_sleeves(side: int) -> void:
	if (_kit_views[side]["sleeve_row"] as Button).disabled:
		return
	if side == 0:
		GameData.home_long_sleeves = not GameData.home_long_sleeves
	else:
		GameData.away_long_sleeves = not GameData.away_long_sleeves
	_paint_sleeves(side)
	SoundFX.play_sfx("kick")
	var player: Player = _kit_views[side]["player"]
	if player != null:
		player.redress()

## Flechas en la pantalla de uniformes: mangas local, mangas visita y botones de abajo.
func _wire_kits() -> void:
	var local: Control = _kit_views[0]["sleeve_row"]
	var away: Button = _kit_views[1]["sleeve_row"]
	away.focus_mode = Control.FOCUS_NONE if away.disabled else Control.FOCUS_ALL
	var second: Control = local if away.disabled else away
	UI.link(local, null, _kit_btn if away.disabled else away, null, null)
	if not away.disabled:
		UI.link(away, local, _kit_btn, null, null)
	UI.link(_kit_back, local, null, null, _kit_btn)
	UI.link(_kit_btn, second, null, _kit_back, null)

## Flechas en la seleccion de equipos: pais o continente, equipo, liga y botones de abajo.
func _wire_teams() -> void:
	for side in range(2):
		var region: Control = _region_rows[side]
		var team: Control = _cards[side]["team_row"]
		var below: Control = _teams_back if side == 0 else _next_btn
		var division: Control = _division_rows[side]
		var last: Control = division if division.visible else team
		UI.link(region, null, team, null, null)
		UI.link(team, region, division if division.visible else below, null, null)
		UI.link(division, team, below, null, null)
		if side == 0:
			UI.link(_teams_back, last, null, null, _next_btn)
		else:
			UI.link(_next_btn, last, null, _teams_back, null)

## La base de datos no marca capitan: se usa el titular de campo con mejor media.
func _captain_index(tid: int) -> int:
	var players: Array = GameData.get_team(tid).get("players", [])
	var best := 0
	var best_ovr := -1
	for i in range(mini(11, players.size())):
		if str(players[i].get("pos_group", "")) != "GK" and _player_ovr(players[i]) > best_ovr:
			best_ovr = _player_ovr(players[i])
			best = i
	return best

## Usa el mismo modelo, texturas y animacion que el jugador tiene en el partido.
func _spawn_captain(side: int, tid: int) -> void:
	var idx := _captain_index(tid)
	var record := GameData.get_player_record(tid, idx)
	var player := Player.new()
	var nobody: Array[Player] = []
	player.setup(side, tid, idx, str(record.get("name", "")), Player.Role.MF, Vector3.ZERO, null, nobody)
	player.apply_profile(record, idx)
	player.rotation.y = PI + (0.25 if side == 0 else -0.25)
	(_kit_views[side]["vp"] as SubViewport).add_child(player)
	player.set_physics_process(false)
	_kit_views[side]["player"] = player
	(_kit_views[side]["captain"] as Label).text = "%d  %s" % [player.shirt_number, player.player_name]

func _clear_captain(side: int) -> void:
	var view: Dictionary = _kit_views[side]
	if view["player"] != null:
		var old: Node = view["player"]
		old.get_parent().remove_child(old)
		old.queue_free()
		view["player"] = null
	view["key"] = ""
	(view["captain"] as Label).text = ""

func _clear_captains() -> void:
	for side in range(_kit_views.size()):
		_clear_captain(side)

# ---------- Paso 2: menu previo estilo FIFA ----------

func _build_setup_page() -> Control:
	var hub := Hub.new()
	hub.ovr_of = _player_ovr
	hub.stars_of = func(tid: int) -> float: return _stars_for(_team_rating(tid))
	hub.back_pressed.connect(_show_kits)
	hub.kickoff_pressed.connect(_kickoff)
	return hub

# ---------- Logica ----------

func _show_page(setup: bool) -> void:
	if not setup and GameData.is_champions_match():
		get_tree().change_scene_to_file.call_deferred(GameData.CHAMPIONS_SCENE)
		return
	_side_page.visible = false
	_kit_page.visible = false
	_clear_captains()
	_teams_page.visible = not setup
	_setup_page.visible = false
	if setup:
		_setup_page.open()
	var mode_names := {"world_cup": "COPA DEL MUNDO", "cup": "COPA", "league": "LIGA", "option": "AJUSTES", "exhibition": "PARTIDO RÁPIDO"}
	if GameData.game_mode == "cup":
		mode_names["cup"] = GameData.get_cup_name()
	_title.text = "%s  /  %s" % [mode_names.get(GameData.game_mode, "PARTIDO"), "PREPARACIÓN" if setup else "SELECCIÓN DE EQUIPOS"]
	if not setup:
		_wire_teams()
		(_cards[GameData.human_side]["team_row"] as Control).grab_focus.call_deferred()

func _region_of(tid: int) -> int:
	return maxi(0, GameData.leagues.find(GameData.get_team(tid).get("league", "")))

func _region_teams(region: int) -> Array[int]:
	var ids: Array[int] = []
	for t in GameData.teams:
		var tid := int(t.get("team_id", -1))
		if _region_of(tid) == region and (GameData.cup_id == "" or tid in GameData.cup_pool()):
			ids.append(tid)
	return ids

## ENTER: marca el equipo y pasa al rival; con los dos elegidos, pasa a CONTINUAR.
func _confirm(side: int) -> void:
	(_cards[side]["ready"] as Label).modulate.a = 1.0
	SoundFX.play_sfx("whistle")
	var rival := 1 - side
	if (_cards[rival]["ready"] as Label).modulate.a < 1.0:
		(_cards[rival]["team_row"] as Control).grab_focus()
	else:
		_next_btn.grab_focus()

## Cambia de equipo dentro del continente actual, sin repetir el del rival.
func _cycle(side: int, dir: int) -> void:
	var current := GameData.home_team_id if side == 0 else GameData.away_team_id
	var other := GameData.away_team_id if side == 0 else GameData.home_team_id
	var ids := _region_teams(_region_of(current))
	var idx := ids.find(current)
	for i in range(ids.size()):
		idx = posmod(idx + dir, ids.size())
		if ids[idx] != other:
			_set_team(side, ids[idx])
			return

## Arriba: cambia de pais (ligas de clubes) o de continente (selecciones).
func _cycle_region(side: int, dir: int) -> void:
	var current := GameData.home_team_id if side == 0 else GameData.away_team_id
	var groups: Array[String] = []
	for i in range(GameData.leagues.size()):
		if not groups.has(_group_of(i)):
			groups.append(_group_of(i))
	var index := groups.find(_group_of(_region_of(current)))
	for i in range(groups.size()):
		index = posmod(index + dir, groups.size())
		for league in _group_leagues(groups[index]):
			if _pick_from(side, league):
				return

## Abajo: cambia de division dentro del mismo pais.
func _cycle_division(side: int, dir: int) -> void:
	var current := GameData.home_team_id if side == 0 else GameData.away_team_id
	var league := _region_of(current)
	var list := _group_leagues(_group_of(league))
	var index := list.find(league)
	for i in range(list.size() - 1):
		index = posmod(index + dir, list.size())
		if _pick_from(side, list[index]):
			return

## Pone el primer equipo libre de esa liga. false si no tiene ninguno.
func _pick_from(side: int, league: int) -> bool:
	var other := GameData.away_team_id if side == 0 else GameData.home_team_id
	for tid in _region_teams(league):
		if tid != other:
			_set_team(side, tid)
			return true
	return false

## Las ligas del mismo pais forman un grupo; las de selecciones van solas.
func _group_of(league: int) -> String:
	var country := str(GameData.league_info[league]["country"])
	return country if country != "" else str(GameData.leagues[league])

## Ligas de un grupo, ordenadas por division.
func _group_leagues(group: String) -> Array[int]:
	var list: Array[int] = []
	for i in range(GameData.leagues.size()):
		if _group_of(i) == group:
			list.append(i)
	list.sort_custom(func(a, b): return GameData.league_info[a]["division"] < GameData.league_info[b]["division"])
	return list

func _set_team(side: int, tid: int) -> void:
	var before := [GameData.home_team_id, GameData.away_team_id]
	if side == 0:
		if tid != GameData.home_team_id:
			GameData.home_formation_manual = false
		if tid == GameData.away_team_id:
			GameData.away_team_id = GameData.home_team_id
			GameData.away_formation_manual = false
		GameData.home_team_id = tid
	else:
		if tid != GameData.away_team_id:
			GameData.away_formation_manual = false
		if tid == GameData.home_team_id:
			GameData.home_team_id = GameData.away_team_id
			GameData.home_formation_manual = false
		GameData.away_team_id = tid
	var after := [GameData.home_team_id, GameData.away_team_id]
	for i in range(2):
		if before[i] != after[i]:
			(_cards[i]["ready"] as Label).modulate.a = 0.0
	SoundFX.play_sfx("kick")
	_refresh()

func _refresh() -> void:
	for side in range(2):
		var tid := GameData.home_team_id if side == 0 else GameData.away_team_id
		var card: Dictionary = _cards[side]
		var tname := str(GameData.get_team(tid).get("team_name", "Team"))
		var league := _region_of(tid)
		var info: Dictionary = GameData.league_info[league]
		(card["region"] as Label).text = _group_of(league).to_upper()
		_division_rows[side].visible = info["country"] != ""
		(card["league_name"] as Label).text = str(GameData.leagues[league])
		(card["division_name"] as Label).text = "%dª DIVISIÓN" % info["division"]
		(card["name"] as Label).text = "Secret Team" if tname.begins_with("All Stars /") else tname
		(card["flag"] as TextureRect).texture = GameData.get_team_flag_texture(tid)
		var ratings := _ratings(tid)
		for i in range(3):
			(card["nums"][i] as Label).text = str(ratings[i])
		var stars: Control = card["stars"]
		stars.value = _stars_for(_team_rating(tid))
		stars.queue_redraw()
	_wire_teams()

# Peso de cada estadistica en la media de un jugador, segun su posicion
const OVR_WEIGHTS := {
	"GK": {"defense": 5, "technique": 1, "speed": 1, "acceleration": 1, "kick_power": 1, "stamina": 1},
	"DF": {"defense": 4, "header_jump": 2, "speed": 2, "acceleration": 1, "stamina": 1, "technique": 1, "kick_power": 1},
	"MF": {"technique": 3, "curve_pass": 2, "stamina": 2, "offense": 2, "defense": 2, "speed": 1, "acceleration": 1},
	"FW": {"offense": 4, "speed": 2, "acceleration": 2, "kick_power": 2, "technique": 2, "header_jump": 1},
}

## Media (40-99) de un jugador a partir de sus estadisticas.
static func _player_ovr(p: Dictionary) -> int:
	var weights: Dictionary = OVR_WEIGHTS.get(str(p.get("pos_group", "")), OVR_WEIGHTS["MF"])
	var stats: Dictionary = p.get("stats", {})
	var total := 0.0
	var weight_sum := 0.0
	for key in weights:
		total += float(stats.get(key, 5)) * weights[key]
		weight_sum += weights[key]
	return clampi(roundi(15.0 * total / weight_sum - 22.0), 40, 99)

## Media del equipo al estilo EA FC: 11 titulares + 7 suplentes, con bono para los que superan el promedio.
static func _team_rating(tid: int) -> int:
	var players: Array = GameData.get_team(tid).get("players", [])
	var n := mini(18, players.size())
	if n == 0:
		return 0
	var total := 0.0
	var values: Array[int] = []
	for i in range(n):
		values.append(_player_ovr(players[i]))
		total += values[i]
	var average := total / n
	var bonus := 0.0
	for v in values:
		bonus += maxf(0.0, v - average)
	return floori((total + bonus) / n)

## Tabla de estrellas de EA FC.
static func _stars_for(rating: int) -> float:
	for row in [[83, 5.0], [79, 4.5], [75, 4.0], [71, 3.5], [69, 3.0], [67, 2.5], [65, 2.0], [63, 1.5], [60, 1.0]]:
		if rating >= row[0]:
			return row[1]
	return 0.5

## [ataque, medio, defensa]: media de los titulares de cada linea (el portero cuenta en defensa).
static func _ratings(tid: int) -> Array[int]:
	return [_line_rating(tid, ["FW"]), _line_rating(tid, ["MF"]), _line_rating(tid, ["GK", "DF"])]

static func _line_rating(tid: int, groups: Array) -> int:
	var players: Array = GameData.get_team(tid).get("players", [])
	var total := 0.0
	var count := 0
	for i in range(mini(11, players.size())):
		if str(players[i].get("pos_group", "")) in groups:
			total += _player_ovr(players[i])
			count += 1
	return roundi(total / maxi(1, count))

func _back_to_menu() -> void:
	Engine.set_meta("skip_title", true)
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

func _kickoff() -> void:
	if GameData.is_champions_match():
		GameData.champions.save_lineup()   # cambios hechos en Gestion del equipo
	GameData.return_scene = GameData.CHAMPIONS_SCENE if GameData.is_champions_match() else "res://scenes/main_menu.tscn"
	GameData.preview_speed = 1.0
	if GameData.game_mode in ["cup", "world_cup"] and not GameData.cup_active:
		GameData.start_cup_tournament(GameData.home_team_id)
	get_tree().change_scene_to_file("res://scenes/match.tscn")


## Mando dibujado (generico).
class PadIcon extends Control:
	var color: Color = Color.WHITE

	func _draw() -> void:
		var c := Vector2(size.x * 0.5, 46)
		for dx in [-44, 44]:
			draw_circle(c + Vector2(dx, 0), 34, color)
			draw_circle(c + Vector2(dx * 1.25, 24), 20, color)
		draw_rect(Rect2(c + Vector2(-44, -34), Vector2(88, 56)), color)
		var dark := Color("070b1c")
		draw_rect(Rect2(c + Vector2(-58, -5), Vector2(28, 9)), dark)
		draw_rect(Rect2(c + Vector2(-48.5, -14.5), Vector2(9, 28)), dark)
		for off in [Vector2(44, -13), Vector2(44, 13), Vector2(31, 0), Vector2(57, 0)]:
			draw_circle(c + off, 5.5, dark)
		var arrow := Color(1, 1, 1, 0.7)
		draw_colored_polygon(PackedVector2Array([Vector2(4, 46), Vector2(20, 34), Vector2(20, 58)]), arrow)
		draw_colored_polygon(PackedVector2Array([Vector2(size.x - 4, 46), Vector2(size.x - 20, 34), Vector2(size.x - 20, 58)]), arrow)
