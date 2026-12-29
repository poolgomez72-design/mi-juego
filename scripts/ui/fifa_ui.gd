extends RefCounted
## Estilo visual compartido (look FIFA moderno) para el menu y el selector de equipos.

const BG := Color("070b1c")
const PANEL := Color(0.06, 0.09, 0.20, 0.92)
const PANEL_LIGHT := Color(0.11, 0.15, 0.30, 0.95)
const ACCENT := Color("c6ff1a")
const CYAN := Color("19e6ff")
const TEXT := Color("f4f7ff")
const MUTED := Color("93a0c4")
const DARK := Color("070b1c")

static func font(bold: float = 0.8, slant: float = 0.0) -> FontVariation:
	var f := FontVariation.new()
	f.base_font = ThemeDB.fallback_font
	f.variation_embolden = bold
	f.variation_transform = Transform2D(Vector2(1, slant), Vector2(0, 1), Vector2.ZERO)
	return f

static func label(text: String, size: int, color: Color = TEXT, bold: float = 0.4, slant: float = 0.0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(bold, slant))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

static func box(color: Color, border: Color = Color.TRANSPARENT, width: int = 0, radius: int = 10, margin: int = 12) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(margin)
	return s

static func style_button(b: Button, size: int = 18, primary: bool = false) -> void:
	var normal := box(ACCENT if primary else PANEL_LIGHT, Color(1, 1, 1, 0.10), 1, 8, 10)
	var active := box(Color.WHITE if primary else ACCENT, CYAN, 2, 8, 10)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", active)
	b.add_theme_stylebox_override("pressed", active)
	b.add_theme_stylebox_override("focus", active)
	b.add_theme_font_override("font", font(0.7))
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", DARK if primary else TEXT)
	for k in ["font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, DARK)

static func button(text: String, size: int = 18, primary: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	style_button(b, size, primary)
	return b

static func picture(tex: Texture2D, min_size: Vector2, nearest: bool = true) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.custom_minimum_size = min_size
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if nearest:
		t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return t

## Fija a donde va el foco con cada flecha del teclado (null = se queda donde esta).
static func link(c: Control, up: Control, down: Control, left: Control, right: Control) -> void:
	c.focus_neighbor_top = c.get_path_to(up if up != null else c)
	c.focus_neighbor_bottom = c.get_path_to(down if down != null else c)
	c.focus_neighbor_left = c.get_path_to(left if left != null else c)
	c.focus_neighbor_right = c.get_path_to(right if right != null else c)

static func full_rect(c: Control) -> Control:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return c

## Fondo: imagen del propio juego oscurecida + franjas diagonales.
static func add_background(parent: Control, path: String) -> void:
	var base := ColorRect.new()
	base.color = BG
	parent.add_child(full_rect(base))
	if ResourceLoader.exists(path):
		var img := picture(load(path) as Texture2D, Vector2.ZERO, false)
		img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		img.modulate = Color(1, 1, 1, 0.35)
		parent.add_child(full_rect(img))
	parent.add_child(full_rect(Stripes.new()))

class Stripes extends Control:
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		draw_colored_polygon(PackedVector2Array([Vector2(w * 0.66, 0), Vector2(w * 0.82, 0), Vector2(w * 0.58, h), Vector2(w * 0.42, h)]), Color(0.10, 0.45, 1.0, 0.10))
		draw_colored_polygon(PackedVector2Array([Vector2(w * 0.84, 0), Vector2(w * 0.87, 0), Vector2(w * 0.63, h), Vector2(w * 0.60, h)]), Color(0.78, 1.0, 0.10, 0.18))
		draw_rect(Rect2(0, h - 4, w, 4), Color("c6ff1a"))

class Stars extends Control:
	var value: float = 3.0

	func _init() -> void:
		custom_minimum_size = Vector2(130, 24)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		for i in range(5):
			var c := Vector2(13 + i * 26, 12)
			var pts := PackedVector2Array()
			for k in range(10):
				var r := 11.0 if k % 2 == 0 else 4.8
				pts.append(c + Vector2.from_angle(-PI / 2 + k * PI / 5) * r)
			draw_colored_polygon(pts, Color("c6ff1a") if i < roundi(value) else Color(1, 1, 1, 0.18))

## Camiseta dibujada con los colores reales del equipo (no toca las texturas del juego).
class Shirt extends Control:
	var main_color: Color = Color.WHITE
	var trim_color: Color = Color.BLACK
	var long_sleeves: bool = false

	func _init() -> void:
		custom_minimum_size = Vector2(150, 140)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var s := minf(size.x, size.y)
		var o := (size - Vector2(s, s)) * 0.5
		var outline := [Vector2(.32, .08), Vector2(.41, .08), Vector2(.5, .18), Vector2(.59, .08), Vector2(.68, .08), Vector2(.98, .28), Vector2(.86, .48), Vector2(.74, .41), Vector2(.74, .95), Vector2(.26, .95), Vector2(.26, .41), Vector2(.14, .48), Vector2(.02, .28)]
		var cuffs := [[Vector2(.98, .28), Vector2(.86, .48)], [Vector2(.02, .28), Vector2(.14, .48)]]
		if long_sleeves:
			outline = [Vector2(.32, .08), Vector2(.41, .08), Vector2(.5, .18), Vector2(.59, .08), Vector2(.68, .08), Vector2(.86, .20), Vector2(1.0, .84), Vector2(.86, .87), Vector2(.74, .41), Vector2(.74, .95), Vector2(.26, .95), Vector2(.26, .41), Vector2(.14, .87), Vector2(0.0, .84), Vector2(.14, .20)]
			cuffs = [[Vector2(.99, .81), Vector2(.855, .84)], [Vector2(.01, .81), Vector2(.145, .84)]]
		var body := PackedVector2Array()
		for p in outline:
			body.append(o + p * s)
		draw_colored_polygon(body, main_color)
		for seg in cuffs + [[Vector2(.41, .08), Vector2(.5, .18)], [Vector2(.5, .18), Vector2(.59, .08)], [Vector2(.26, .93), Vector2(.74, .93)]]:
			draw_line(o + seg[0] * s, o + seg[1] * s, trim_color, s * 0.045, true)
		body.append(body[0])
		draw_polyline(body, Color(1, 1, 1, 0.55), 1.5, true)

## Estrellas con medias estrellas (valoracion del equipo).
class HalfStars extends Control:
	var value: float = 3.0

	func _init() -> void:
		custom_minimum_size = Vector2(150, 28)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		for i in range(5):
			var c := Vector2(15 + i * 30, 14)
			var pts := PackedVector2Array()
			for k in range(10):
				var r := 13.0 if k % 2 == 0 else 5.6
				pts.append(c + Vector2.from_angle(-PI / 2 + k * PI / 5) * r)
			draw_colored_polygon(pts, Color(1, 1, 1, 0.18))
			var fill := value - i
			if fill >= 1.0:
				draw_colored_polygon(pts, Color("f2d675"))
			elif fill >= 0.5:
				# media estrella: puntas del lado izquierdo (indices 5..9 y 0)
				var half := pts.slice(5)
				half.append(pts[0])
				draw_colored_polygon(half, Color("f2d675"))
