extends Control
## Menu principal estilo FIFA: pantalla de titulo + mosaicos de modos.

const UI := preload("res://scripts/ui/fifa_ui.gd")
const FullNames := preload("res://scripts/ui/full_names.gd")
const BG_DIR := "res://assets/textures/ui_and_bg/BACKGROUNDS/"
const TITLE_DIR := "res://assets/textures/ui_and_bg/TITLE/"

const MODES := [
	{"id": "exhibition", "label": "PARTIDO RÁPIDO", "desc": "1P vs CPU, 1P vs 2P o CPU vs CPU"},
	{"id": "world_cup", "label": "COPA DEL MUNDO", "desc": "Torneo internacional Francia '98"},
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
var _press_start: Label
var _desc: Label
var _first_tile: Button

func _ready() -> void:
	FullNames.apply(GameData.teams)
	UI.add_background(self, BG_DIR + "we3_bg_stadium_night.png")
	_build_title()
	_build_modes()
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
		big.add_child(_make_tile(MODES[i], 20, BG_DIR + art))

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
	GameData.game_mode = mode_id
	GameData.extra_time_enabled = mode_id in ["world_cup", "cup"]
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
