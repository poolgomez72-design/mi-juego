extends CanvasLayer
## Graficos de TV de la intro: titulo, VS, nombre de jugador y alineaciones.

const UI := preload("res://scripts/ui/fifa_ui.gd")
const Hub := preload("res://scripts/ui/prematch_hub.gd")
const INK := Color("0b0f1f")
const PAPER := Color("f4f7ff")

var _root: Control
var _content: Control = null
var _fade: ColorRect

func _ready() -> void:
	layer = 20
	_root = Control.new()
	UI.full_rect(_root)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", UI.box(UI.PANEL, UI.ACCENT, 2, 4, 6))
	badge.add_child(UI.label("  EN VIVO  ", 16, UI.TEXT, 0.9))
	_pin(badge, Control.PRESET_TOP_RIGHT, -140, 28, -28, 64)

	var hint := UI.label("ENTER / J: siguiente     ESC: saltar intro", 13, Color(1, 1, 1, 0.65), 0.3)
	hint.add_theme_color_override("font_shadow_color", Color.BLACK)
	_pin(hint, Control.PRESET_BOTTOM_RIGHT, -380, -30, -16, -8)

	_fade = ColorRect.new()
	_fade.color = Color.BLACK
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.full_rect(_fade)
	add_child(_fade)

## Fundido desde negro al empezar cada toma
func flash_in(duration: float = 0.35) -> void:
	_fade.color.a = 1.0
	create_tween().tween_property(_fade, "color:a", 0.0, duration)

func clear() -> void:
	if _content != null:
		_content.queue_free()
		_content = null

func _new_content() -> Control:
	clear()
	_content = Control.new()
	UI.full_rect(_content)
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_content)
	_content.modulate.a = 0.0
	create_tween().tween_property(_content, "modulate:a", 1.0, 0.4)
	return _content

func _pin(c: Control, preset: Control.LayoutPreset, l: float, t: float, r: float, b: float, parent: Control = null) -> void:
	(parent if parent != null else _root).add_child(c)
	c.set_anchors_preset(preset)
	c.offset_left = l
	c.offset_top = t
	c.offset_right = r
	c.offset_bottom = b
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _rect(parent: Control, color: Color, x: float, y: float, w: float, h: float) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	_pin(r, Control.PRESET_CENTER, x, y, x + w, y + h, parent)
	return r

func _text(parent: Control, text: String, size: int, color: Color, x: float, y: float, w: float, align: int = HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := UI.label(text, size, color, 0.9)
	l.horizontal_alignment = align
	l.clip_text = true
	_pin(l, Control.PRESET_CENTER, x, y, x + w, y + size * 1.5, parent)
	return l

## Camiseta con los colores reales del equipo
func _shirt(parent: Control, tid: int, x: float, y: float, w: float, h: float) -> void:
	var shirt := UI.Shirt.new()
	shirt.main_color = GameData.get_team_primary_color(tid)
	shirt.trim_color = GameData.get_team_secondary_color(tid)
	_pin(shirt, Control.PRESET_CENTER, x, y, x + w, y + h, parent)

## Rotulo inferior con dos lineas
func lower_third(title: String, subtitle: String, number: String = "") -> void:
	var c := _new_content()
	var accent := ColorRect.new()
	accent.color = UI.ACCENT
	_pin(accent, Control.PRESET_BOTTOM_LEFT, 60, -150, 140, -62, c)
	var num := UI.label(number if number != "" else "WE3", 34 if number != "" else 24, INK, 1.0)
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_pin(num, Control.PRESET_BOTTOM_LEFT, 60, -150, 140, -62, c)
	var bg := ColorRect.new()
	bg.color = UI.PANEL
	_pin(bg, Control.PRESET_BOTTOM_LEFT, 140, -150, 660, -62, c)
	_pin(UI.label(title, 30, UI.TEXT, 0.9), Control.PRESET_BOTTOM_LEFT, 162, -146, 660, -104, c)
	_pin(UI.label(subtitle, 17, UI.MUTED, 0.5), Control.PRESET_BOTTOM_LEFT, 162, -100, 660, -68, c)

func versus(home_id: int, away_id: int, stadium: String) -> void:
	var c := _new_content()
	_rect(c, PAPER, -340, -235, 680, 46)
	_text(c, GameData.get_cup_round_name() if GameData.cup_active else "PARTIDO AMISTOSO", 22, INK, -340, -229, 680)
	_rect(c, Color(0.05, 0.07, 0.14, 0.82), -390, -189, 780, 340)
	for side in [[home_id, -350.0], [away_id, 110.0]]:
		var tid: int = side[0]
		var x: float = side[1]
		_shirt(c, tid, x, -165, 240, 180)
		_text(c, str(GameData.get_team(tid).get("team_name", "")).to_upper(), 36, UI.TEXT, x - 30, 30, 300)
		_rect(c, GameData.get_team_primary_color(tid), x + 60, 96, 120, 8)
	_text(c, "VS", 54, UI.ACCENT, -80, -105, 160)
	_rect(c, Color("1d3f6e"), -340, 151, 680, 44)
	_text(c, str(Hub.STADIUM_LABELS.get(stadium, stadium)).to_upper(), 20, UI.TEXT, -340, 158, 680)

## Panel blanco con el esquema; los puntos resaltados son los que se muestran
func _formation_panel(c: Control, tid: int, template: Array, highlight: Array, coach: String) -> void:
	_rect(c, PAPER, -560, -240, 270, 470)
	_text(c, GameData.get_team_abbr(tid), 56, INK, -560, -228, 270)
	_rect(c, INK, -530, -140, 210, 2)
	_rect(c, INK, -530, 70, 210, 2)
	for i in template.size():
		var slot: Dictionary = template[i]
		var px := -425.0 + float(slot["z"]) * 3.8
		var py := 55.0 - (float(slot["x"]) + 49.5) * 3.9
		var dot := Panel.new()
		dot.add_theme_stylebox_override("panel", UI.box(UI.ACCENT if i in highlight else INK, INK, 2, 9, 0))
		_pin(dot, Control.PRESET_CENTER, px - 9, py - 9, px + 9, py + 9, c)
	_coach_block(c, coach, -530, 110, INK)

func _coach_block(c: Control, coach: String, x: float, y: float, color: Color) -> void:
	_text(c, "DIRECTOR TÉCNICO", 16, color, x, y, 240, HORIZONTAL_ALIGNMENT_LEFT)
	# Vacio hasta que exista la base de datos de entrenadores
	if coach != "":
		_text(c, coach.to_upper(), 24, color, x, y + 26, 240, HORIZONTAL_ALIGNMENT_LEFT)

## entries: [{"name", "number", "portrait": Texture2D}]
func line_cards(tid: int, template: Array, slots: Array, entries: Array, title: String, coach: String) -> void:
	var c := _new_content()
	_formation_panel(c, tid, template, slots, coach)
	_rect(c, UI.ACCENT, -274, -240, 834, 470)
	_text(c, title, 26, INK, -274, -228, 834)
	var w := 834.0 / maxi(1, entries.size())
	var card_w := minf(w, 230.0)
	for i in entries.size():
		var e: Dictionary = entries[i]
		var x := -274.0 + w * i + (w - card_w) * 0.5
		_text(c, str(e["number"]), 150, Color(INK, 0.9), x, -195, card_w)
		var pic := UI.picture(e["portrait"], Vector2.ZERO, false)
		_pin(pic, Control.PRESET_CENTER, x, -170, x + card_w, 130, c)
		_text(c, str(e["number"]), 34, PAPER, x, 138, card_w)
		_text(c, str(e["name"]).to_upper(), 18 if entries.size() > 4 else 21, INK, x, 182, card_w)

func full_list(tid: int, starters: Array, subs: Array, coach: String) -> void:
	var c := _new_content()
	_rect(c, UI.ACCENT, -470, -240, 250, 470)
	_shirt(c, tid, -430, -130, 170, 160)
	_text(c, str(GameData.get_team(tid).get("team_name", "")).to_upper(), 24, INK, -470, 50, 250)
	_rect(c, PAPER, -200, -240, 670, 470)
	_text(c, "TITULARES", 28, INK, -165, -222, 300, HORIZONTAL_ALIGNMENT_LEFT)
	_text(c, "SUPLENTES", 28, INK, 165, -222, 300, HORIZONTAL_ALIGNMENT_LEFT)
	for col in [[starters, -165.0], [subs, 165.0]]:
		var list: Array = col[0]
		for i in list.size():
			var y := -165.0 + i * 33.0
			_text(c, str(list[i]["number"]), 20, INK, col[1], y, 40, HORIZONTAL_ALIGNMENT_RIGHT)
			_text(c, str(list[i]["name"]).to_upper(), 19, INK, col[1] + 52, y, 250, HORIZONTAL_ALIGNMENT_LEFT)
	_coach_block(c, coach, 165, 150, INK)
