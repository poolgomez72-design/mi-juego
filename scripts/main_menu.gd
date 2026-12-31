extends Control
## Menu principal estilo FIFA: pantalla de titulo + mosaicos de modos.

const UI := preload("res://scripts/ui/fifa_ui.gd")
const FullNames := preload("res://scripts/ui/full_names.gd")
const BG_DIR := "res://assets/textures/ui_and_bg/BACKGROUNDS/"
const TITLE_DIR := "res://assets/textures/ui_and_bg/TITLE/"

const MODES := [
	{"id": "exhibition", "label": "PARTIDO RÁPIDO", "desc": "1P vs CPU, 1P vs 2P o CPU vs CPU"},
	{"id": "cups", "label": "COPAS", "desc": "Copa de Campeones, Sudacup y Eurostars"},
	{"id": "league", "label": "LIGA", "desc": "Liga internacional"},
	{"id": "cup", "label": "COPA", "desc": "Eliminación directa"},
	{"id": "all_star", "label": "ALL-STARS", "desc": "Estrellas del mundo vs estrellas de Europa"},
	{"id": "pk", "label": "PENALES", "desc": "Tanda de penales"},
	{"id": "training", "label": "ENTRENAMIENTO", "desc": "Práctica libre y balón parado"},
	{"id": "option", "label": "AJUSTES", "desc": "Partido, estadio y dificultad"},
]

var _on_title: bool = true
var _blink: float = 0.0
var _title_layer: Control
var _mode_layer: Control
var _cups_layer: Control
var _cups_first: Button
var _cups_tile: Button
var _press_start: Label
var _desc: Label
var _first_tile: Button

func _ready() -> void:
	FullNames.apply(GameData.teams)
	UI.add_background(self, BG_DIR + "we3_bg_stadium_night.png")
	_build_title()
	_build_modes()
	_build_cups()
	SoundFX.stop_crowd_ambience()
	if Engine.has_meta("skip_title"):
		Engine.remove_meta("skip_title")
		_show_modes()
	else:
		_mode_layer.visible = false
		SoundFX.play_music("02TITLEV")

func _process(delta: float) -> void:
	if _on_title:
		_blink += delta
		_press_start.modulate.a = 0.35 + 0.65 * absf(cos(_blink * 2.5))

func _input(event: InputEvent) -> void:
	var pressed := (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton) and event.is_pressed() and not event.is_echo()
	if not pressed:
		return
	if _on_title:
		get_viewport().set_input_as_handled()
		SoundFX.play_sfx("kick")
		_show_modes()
	elif event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _cups_layer.visible:
			_close_cups()
		else:
			_show_title()

func _show_modes() -> void:
	_on_title = false
	_title_layer.visible = false
	_mode_layer.visible = true
	SoundFX.play_music("08SELECT")
	_first_tile.grab_focus.call_deferred()

func _show_title() -> void:
	_on_title = true
	_title_layer.visible = true
	_mode_layer.visible = false
	SoundFX.play_music("02TITLEV")

func _build_title() -> void:
	_title_layer = CenterContainer.new()
	add_child(UI.full_rect(_title_layer))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 36)
	_title_layer.add_child(v)
	var logo := load(TITLE_DIR + "we3_logo_full.png") as Texture2D
	v.add_child(UI.picture(logo, Vector2(620, 270)))
	_press_start = UI.label("PULSA CUALQUIER BOTÓN", 26, UI.ACCENT, 0.9, 0.2)
	_press_start.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_press_start)

func _build_modes() -> void:
	var margin := MarginContainer.new()
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 64)
	margin.add_theme_constant_override("margin_top", 32)
	margin.add_theme_constant_override("margin_bottom", 32)
	add_child(UI.full_rect(margin))
	_mode_layer = margin

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 18)
	margin.add_child(root)
	root.add_child(UI.label("WE3 REDUX", 18, UI.ACCENT, 0.9, 0.2))
	root.add_child(UI.label("MENÚ PRINCIPAL", 44, UI.TEXT, 1.2, 0.2))

	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 14)
	root.add_child(row)

	_first_tile = _make_tile(MODES[0], 40, BG_DIR + "we3_bg_stadium_day.png")
	_first_tile.size_flags_stretch_ratio = 1.0
	row.add_child(_first_tile)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.6
	right.add_theme_constant_override("separation", 14)
	row.add_child(right)

	var big := HBoxContainer.new()
	big.size_flags_vertical = Control.SIZE_EXPAND_FILL
	big.size_flags_stretch_ratio = 1.4
	big.add_theme_constant_override("separation", 14)
	right.add_child(big)
	for i in range(1, 4):
		var art: String = ["we3_bg_stadium_night.png", "we3_bg_stadium_day.png", "we3_bg_stadium_night.png"][i - 1]
		var tile := _make_tile(MODES[i], 20, BG_DIR + art)
		big.add_child(tile)
		if MODES[i]["id"] == "cups":
			_cups_tile = tile

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.size_flags_stretch_ratio = 1.6
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	right.add_child(grid)
	for i in range(4, MODES.size()):
		grid.add_child(_make_tile(MODES[i], 22))

	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", UI.box(UI.PANEL, UI.ACCENT, 0, 8, 12))
	root.add_child(bar)
	_desc = UI.label(MODES[0]["desc"], 18, UI.MUTED)
	bar.add_child(_desc)

## Submenu de copas
func _build_cups() -> void:
	var margin := MarginContainer.new()
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 64)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 32)
	add_child(UI.full_rect(margin))
	_cups_layer = margin
	_cups_layer.visible = false

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 18)
	margin.add_child(root)
	root.add_child(UI.label("MENÚ PRINCIPAL", 18, UI.ACCENT, 0.9, 0.2))
	root.add_child(UI.label("COPAS", 44, UI.TEXT, 1.2, 0.2))

	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 14)
	root.add_child(row)

	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", UI.box(UI.PANEL, UI.ACCENT, 0, 8, 12))
	var desc := UI.label("", 18, UI.MUTED)
	bar.add_child(desc)

	var arts := ["we3_bg_stadium_night.png", "we3_bg_stadium_day.png", "we3_bg_stadium_night.png"]
	var ids: Array = GameData.CUPS.keys()
	for i in range(ids.size()):
		var id: String = ids[i]
		var cup: Dictionary = GameData.CUPS[id]
		var tile := _make_tile({"id": "cup:" + id, "label": cup["name"], "desc": cup["desc"]}, 24, BG_DIR + arts[i])
		tile.focus_entered.connect(func(): desc.text = cup["desc"])
		row.add_child(tile)
		if i == 0:
			_cups_first = tile

	root.add_child(bar)
	var back := UI.button("VOLVER", 20)
	back.custom_minimum_size = Vector2(180, 50)
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.pressed.connect(_close_cups)
	root.add_child(back)

func _open_cups() -> void:
	_mode_layer.visible = false
	_cups_layer.visible = true
	SoundFX.play_sfx("kick")
	_cups_first.grab_focus.call_deferred()

func _close_cups() -> void:
	_cups_layer.visible = false
	_mode_layer.visible = true
	_cups_tile.grab_focus.call_deferred()

func _make_tile(mode: Dictionary, font_size: int, art: String = "") -> Button:
	var b := UI.button(mode["label"], font_size)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	if art != "" and ResourceLoader.exists(art):
		var pic := UI.picture(load(art) as Texture2D, Vector2.ZERO, false)
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		b.add_child(pic)
		pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		pic.offset_left = 8
		pic.offset_right = -8
		pic.offset_top = 8
		pic.offset_bottom = -80
		b.text = ""
		var title := UI.label(mode["label"], font_size, UI.ACCENT, 1.2, 0.2)
		title.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		title.offset_top = -68
		title.offset_left = 20
		title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(title)
		b.focus_entered.connect(func(): title.add_theme_color_override("font_color", UI.DARK))
		b.focus_exited.connect(func(): title.add_theme_color_override("font_color", UI.ACCENT))
	b.mouse_entered.connect(b.grab_focus)
	b.focus_entered.connect(func(): _desc.text = mode["desc"])
	b.pressed.connect(func(): _activate(mode["id"]))
	return b

func _activate(mode_id: String) -> void:
	if mode_id == "cups":
		_open_cups()
		return
	GameData.cup_id = ""
	GameData.agg = [0, 0]
	if mode_id == "cup:champions":
		SoundFX.play_sfx("whistle")
		GameData.champions.in_session = false
		get_tree().change_scene_to_file(GameData.CHAMPIONS_SCENE)
		return
	if mode_id.begins_with("cup:"):
		GameData.cup_id = mode_id.trim_prefix("cup:")
		mode_id = "cup"
		# Local y visita deben ser equipos de la copa elegida
		var pool := GameData.cup_pool()
		if not GameData.home_team_id in pool:
			GameData.home_team_id = pool[0]
			GameData.home_formation_manual = false
		if not GameData.away_team_id in pool or GameData.away_team_id == GameData.home_team_id:
			GameData.away_team_id = pool[1] if pool[0] == GameData.home_team_id else pool[0]
			GameData.away_formation_manual = false
	GameData.game_mode = mode_id
	GameData.extra_time_enabled = mode_id == "cup"
	GameData.cup_active = false
	GameData.is_ai_vs_ai = false
	GameData.is_two_player = false
	GameData.human_side = 0
	GameData.return_scene = "res://scenes/main_menu.tscn"
	SoundFX.play_sfx("whistle")
	match mode_id:
		"all_star":
			GameData.home_team_id = 40
			GameData.away_team_id = 41
			get_tree().change_scene_to_file("res://scenes/match.tscn")
		"pk", "training":
			get_tree().change_scene_to_file("res://scenes/match.tscn")
		_:
			get_tree().change_scene_to_file("res://scenes/team_select.tscn")
