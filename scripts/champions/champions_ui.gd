extends RefCounted
## Piezas visuales de la Copa de Campeones: tipografia, paneles, botones y trofeo.

const UI := preload("res://scripts/ui/fifa_ui.gd")
const F_BOLD := preload("res://assets/fonts/BarlowCondensed-Bold.ttf")
const F_HEAVY := preload("res://assets/fonts/BarlowCondensed-ExtraBold.ttf")
const F_ITALIC := preload("res://assets/fonts/BarlowCondensed-BoldItalic.ttf")
const F_MEDIUM := preload("res://assets/fonts/BarlowCondensed-SemiBold.ttf")

const WHITE := Color("ffffff")
const SOFT := Color("a9b1c2")
const CYAN := Color("9cc3ee")
const LIME := Color("e9c46a")
const PINK := Color("8a2c3b")
const GOLD := Color("e9c46a")
const DARK := Color("0b1220")
const PANEL := Color(0.065, 0.09, 0.14, 0.95)
const ROW := Color(0.13, 0.17, 0.25, 0.85)

static func text(value: String, size: int, color: Color = WHITE, font: Font = F_BOLD, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = value
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

## Texto que ocupa el espacio libre y se recorta si no entra.
static func name_label(value: String, size: int, color: Color = WHITE, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := text(value, size, color, F_BOLD, align)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return l

static func box(color: Color, border: Color = Color.TRANSPARENT, width: int = 0, radius: int = 3, margin: int = 10) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(margin)
	return s

static func panel(color: Color = PANEL, accent: Color = Color.TRANSPARENT, margin: int = 12) -> PanelContainer:
	var p := PanelContainer.new()
	var s := box(color, accent, 0, 3, margin)
	if accent.a > 0.0:
		s.border_width_top = 2
	p.add_theme_stylebox_override("panel", s)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p

static func button(value: String, on_press: Callable, width: float, main: bool = false) -> Button:
	var b := Button.new()
	b.text = value
	b.custom_minimum_size = Vector2(width, 52)
	b.add_theme_font_override("font", F_BOLD)
	b.add_theme_font_size_override("font_size", 30 if main else 24)
	var normal := box(LIME if main else Color(0.10, 0.14, 0.21, 0.96), Color.TRANSPARENT if main else Color(1, 1, 1, 0.22), 0 if main else 2, 6)
	var active := box(WHITE, GOLD, 2, 3)
	b.add_theme_stylebox_override("normal", normal)
	for k in ["hover", "focus", "pressed"]:
		b.add_theme_stylebox_override(k, active)
	b.add_theme_color_override("font_color", DARK if main else WHITE)
	for k in ["font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, DARK)
	b.pressed.connect(on_press)
	b.mouse_entered.connect(b.grab_focus)
	return b

## Escudo del club: el mismo de la base de datos que muestra Partido Rapido. "size" es el ancho.
static func crest(tid: int, size: float) -> TextureRect:
	var t := UI.picture(GameData.get_team_flag_texture(tid), Vector2(size, size * 0.625))
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return t

## Entrada con deslizamiento (sirve dentro de contenedores: solo mueve el dibujo).
static func slide_in(c: Control, delay: float, from: float = 40.0) -> void:
	c.modulate.a = 0.0
	var t := c.create_tween()
	t.tween_interval(maxf(delay, 0.08))   # espera a que el contenedor acomode las piezas
	t.tween_callback(func():
		var x := c.position.x
		c.position.x = x + from
		var move := c.create_tween()
		move.tween_property(c, "position:x", x, 0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT))
	t.tween_property(c, "modulate:a", 1.0, 0.2)

## Aparicion suave, sin desplazamientos ni rebotes.
static func fade_in(c: Control, delay: float) -> void:
	c.modulate.a = 0.0
	var t := c.create_tween()
	t.tween_interval(delay)
	t.tween_property(c, "modulate:a", 1.0, 0.18)

## Copa (diseno propio) con confeti para la pantalla de campeon.
class Celebration extends Control:
	var confetti: bool = true
	var _time := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		_time += delta
		queue_redraw()

	func _draw() -> void:
		var c := Vector2(size.x * 0.5, size.y * 0.5 + sin(_time * 2.0) * 4.0)
		var s := minf(size.x, size.y) * 0.42
		var gold := Color("f5c84c")
		for side in [-1.0, 1.0]:
			draw_arc(c + Vector2(side * s * 0.52, -s * 0.45), s * 0.27, 0, TAU, 32, gold, s * 0.08, true)
		draw_colored_polygon(PackedVector2Array([c + Vector2(-.55, -.85) * s, c + Vector2(.55, -.85) * s, c + Vector2(.42, -.2) * s, c + Vector2(.13, .12) * s, c + Vector2(-.13, .12) * s, c + Vector2(-.42, -.2) * s]), gold)
		draw_rect(Rect2(c + Vector2(-.09, .1) * s, Vector2(.18, .38) * s), gold)
		draw_rect(Rect2(c + Vector2(-.38, .46) * s, Vector2(.76, .16) * s), gold)
		draw_rect(Rect2(c + Vector2(-.47, .62) * s, Vector2(.94, .2) * s), Color("b98a22"))
		if not confetti:
			return
		var colors := [CYAN, LIME, PINK, gold, WHITE]
		for i in range(70):
			var x := fposmod(i * 97.3 + sin(_time + i) * 20.0, size.x)
			var y := fposmod(i * 53.7 + _time * (40.0 + i % 7 * 12.0), size.y)
			draw_set_transform(Vector2(x, y), _time * 2.0 + i)
			draw_rect(Rect2(-4, -2, 8, 4), colors[i % colors.size()])
		draw_set_transform(Vector2.ZERO)
