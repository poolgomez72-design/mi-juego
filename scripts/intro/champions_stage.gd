extends Node3D
## Escenario de la Copa de Campeones. Solo existe durante la entrada: al terminar,
## restore() devuelve el estadio y la luz del partido tal como estaban.

const FONT := preload("res://assets/fonts/BarlowCondensed-ExtraBold.ttf")
const BLUE := Color("0b23c4")
const NIGHT := Color("060c3a")
const CYAN := Color("4fd2ff")
const SILVER := Color("dfe4ee")

var arch_z := -27.0

var _hidden: Array[Node3D] = []
var _light_backup := {}
var _cup: Node3D
var _arch: Node3D
var _letters: Node3D
var _cloth: Node3D

## Panel azul translucido de la tarjeta del partido, con lineas y estrellas.
class MatchCard extends Control:
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.07, 0.72, 0.86))
		draw_rect(Rect2(0, 0, size.x, 4), Color("4fd2ff"))
		draw_rect(Rect2(0, size.y - 4, size.x, 4), Color("4fd2ff"))
		for k in 5:
			var pts := PackedVector2Array()
			var c := Vector2(size.x * 0.5, size.y * 0.5)
			for j in 11:
				var a := -PI / 2 + TAU * j / 10.0 + k * 0.09
				var r := (size.x * (0.62 - k * 0.07)) * (1.0 if j % 2 == 0 else 0.55)
				pts.append(c + Vector2(cos(a), sin(a)) * r)
			for j in 10:
				var a: Vector2 = pts[j].clamp(Vector2.ZERO, size)
				var b: Vector2 = pts[j + 1].clamp(Vector2.ZERO, size)
				draw_line(a, b, Color(0.45, 0.65, 1.0, 0.16), 2.0, true)
		for j in 8:
			var at := Vector2(size.x * 0.5, 100) + Vector2.from_angle(TAU * j / 8.0) * 56.0
			var star := PackedVector2Array()
			for i in 10:
				star.append(at + Vector2.from_angle(-PI / 2 + TAU * i / 10.0) * (17.0 if i % 2 == 0 else 7.0))
			draw_colored_polygon(star, Color.WHITE)

func _ready() -> void:
	_hide_old_stadium()
	_night_light()
	_build_ground()
	_build_stands()
	_build_arch()
	_build_cup()
	_build_letters()
	_build_cloth()

## "salida": arco y trofeo. "formacion": letras, escudos y lona. "lona": sin letras. "juego": campo despejado.
func show_layout(layout: String, cup_z: float) -> void:
	_arch.visible = layout != "juego"
	_cup.visible = layout != "juego"
	_cup.position = Vector3(0, 0, cup_z) if layout == "salida" else Vector3(7.2, 0, 11.0)
	_letters.visible = layout == "formacion"
	_cloth.visible = layout in ["formacion", "lona"]

# ---------- ambiente ----------
func _hide_old_stadium() -> void:
	var mm := get_parent()
	for n in mm.find_children("*", "Node3D", true, false):
		var nm := String(n.name)
		if nm == "StandFlags" or nm == "CrowdFlashes":
			_hide(n)
		elif nm.begins_with("ExtractedStadium_") or nm == "Stadium":
			# se conserva el cesped (la primera pieza y su espejo)
			for child in n.get_children():
				var mi := child as MeshInstance3D
				if mi != null and not (mi.mesh != null and mi.mesh.resource_path.get_file().begins_with("part_00")):
					_hide(mi)

func _hide(n: Node3D) -> void:
	if n.visible:
		n.visible = false
		_hidden.append(n)

func _night_light() -> void:
	var mm := get_parent()
	var sun := mm.get_node_or_null("StadiumSun") as DirectionalLight3D
	if sun != null:
		_light_backup = {"sun": sun, "energy": sun.light_energy, "color": sun.light_color}
		sun.light_energy = 1.0
		sun.light_color = Color(0.88, 0.91, 1.0)
	var env := mm.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if env != null and env.environment != null:
		_light_backup["env"] = env
		_light_backup["environment"] = env.environment
		var e := env.environment.duplicate() as Environment
		e.background_mode = Environment.BG_COLOR
		e.background_color = Color(0.01, 0.012, 0.035)
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = Color(0.55, 0.6, 0.8)
		e.ambient_light_energy = 0.75
		env.environment = e

func restore() -> void:
	for n in _hidden:
		if is_instance_valid(n):
			n.visible = true
	_hidden.clear()
	if _light_backup.has("sun"):
		var sun: DirectionalLight3D = _light_backup["sun"]
		sun.light_energy = _light_backup["energy"]
		sun.light_color = _light_backup["color"]
	if _light_backup.has("env"):
		(_light_backup["env"] as WorldEnvironment).environment = _light_backup["environment"]

# ---------- piezas ----------
func _mat(color: Color, unshaded: bool = false, metal: float = 0.0, rough: float = 0.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.metallic = metal
	m.roughness = rough
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if color.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m

func _node(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = mat
	n.position = pos
	parent.add_child(n)
	return n

func _box(parent: Node3D, size: Vector3, mat: Material, pos: Vector3) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _node(parent, b, mat, pos)

func _text(parent: Node3D, value: String, size: int, pixel: float, color: Color, pos: Vector3) -> Label3D:
	var l := Label3D.new()
	l.text = value
	l.font = FONT
	l.font_size = size
	l.pixel_size = pixel
	l.modulate = color
	l.outline_size = 0
	l.position = pos
	parent.add_child(l)
	return l

func _star(parent: Node3D, radius: float, color: Color, pos: Vector3) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 10:
		for k in [i, i + 1, -1]:
			if k < 0:
				st.add_vertex(Vector3.ZERO)
			else:
				var a: float = PI / 2 + TAU * k / 10.0
				var r: float = radius if k % 2 == 0 else radius * 0.42
				st.add_vertex(Vector3(cos(a) * r, sin(a) * r, 0))
	return _node(parent, st.commit(), _mat(color, true), pos)

## Cesped que rodea el campo, para que no quede el vacio donde estaban las gradas.
func _build_ground() -> void:
	var p := PlaneMesh.new()
	p.size = Vector2(170, 130)
	_node(self, p, _mat(Color(0.05, 0.16, 0.07)), Vector3(0, -0.12, 0))

## Dos anillos de gradas con mosaico de los dos equipos, vallas y luces de techo.
func _build_stands() -> void:
	var ids := [GameData.home_team_id, GameData.away_team_id]
	var colors: Array[Color] = []
	for tid in ids:
		colors.append(GameData.get_team_primary_color(tid))
		colors.append(GameData.get_team_secondary_color(tid))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var seats: Array = []   # [posicion, color]
	var concrete := _mat(Color(0.045, 0.05, 0.085))
	var glow := _mat(Color(1.0, 0.12, 0.14), true)
	var lamp := _mat(Color(1.0, 0.98, 0.92), true)
	var board := _mat(Color("0a1a8c"), true)
	# [centro del borde interior, direccion hacia fuera, largo]
	for side in [
			[Vector3(0, 0, -41), Vector3(0, 0, -1), 126.0], [Vector3(0, 0, 41), Vector3(0, 0, 1), 126.0],
			[Vector3(-63, 0, 0), Vector3(-1, 0, 0), 82.0], [Vector3(63, 0, 0), Vector3(1, 0, 0), 82.0]]:
		var out: Vector3 = side[1]
		var along := out.cross(Vector3.UP).abs()
		var length: float = side[2]
		var yaw := atan2(-out.x, -out.z)
		var base: Vector3 = side[0]
		for tier in 2:
			var rows := 11 if tier == 0 else 13
			var y0 := 1.3 if tier == 0 else 10.6
			var d0 := 0.0 if tier == 0 else 9.5
			var span := length + d0 * 2.0
			for row in rows:
				var at := base + out * (d0 + row * 0.85) + Vector3(0, y0 + row * 0.55, 0)
				var step := _box(self, Vector3(span, 0.55, 0.85), concrete, at - Vector3(0, 0.55, 0))
				step.rotation.y = yaw
				var count := int(span / 0.62)
				for i in count:
					var x := (i + 0.5) * 0.62 - span * 0.5
					if fposmod(x, 14.0) < 0.9:
						continue   # pasillos
					var half := x + along.dot(base) < 0.0 if along.x > 0.5 else base.x < 0.0
					var team := 0 if half else 2
					var stripe := int(floor((x + row * 0.9 * (1.0 if tier == 0 else -1.0)) / 9.0)) % 2 != 0
					var c: Color = colors[team + (1 if stripe else 0)]
					if rng.randf() < 0.14:
						c = Color(0.12, 0.12, 0.17)
					c = c.darkened(rng.randf_range(0.08, 0.34))
					seats.append([at + along * x + Vector3(0, 0.3, 0), c, yaw])
			# Banda publicitaria de cada anillo
			var rim := _box(self, Vector3(span, 0.9, 0.25), board, base + out * (d0 - 0.6) + Vector3(0, y0 - 0.55, 0))
			rim.rotation.y = yaw
			var words := _text(self, "★  COPA DE CAMPEONES  ★  ".repeat(int(span / 22.0)), 96, 0.0075, Color.WHITE, base + out * (d0 - 0.76) + Vector3(0, y0 - 0.55, 0))
			words.rotation.y = yaw
		# Techo con franja roja y focos
		var roof_at := base + out * 21.5 + Vector3(0, 20.6, 0)
		var roof := _box(self, Vector3(length + 44.0, 0.5, 6.0), concrete, roof_at)
		roof.rotation.y = yaw
		var line := _box(self, Vector3(length + 42.0, 0.35, 0.2), glow, roof_at - out * 3.1)
		line.rotation.y = yaw
		for i in int(length / 3.0):
			var x := (i + 0.5) * 3.0 - length * 0.5
			if i % 12 < 8:
				_box(self, Vector3(0.7, 0.45, 0.45), lamp, roof_at - out * 3.1 + along * x - Vector3(0, 0.6, 0))
		var wall := _box(self, Vector3(length + 44.0, 22.0, 0.5), concrete, base + out * 24.0 + Vector3(0, 10.0, 0))
		wall.rotation.y = yaw
		# Valla junto al campo
		var near := base - out * 3.0 + Vector3(0, 0.45, 0)
		var fence := _box(self, Vector3(length - 8.0, 0.9, 0.2), board, near)
		fence.rotation.y = yaw
		var fence_words := _text(self, "★  COPA DE CAMPEONES  ★  ".repeat(int(length / 18.0)), 96, 0.0068, CYAN, near - out * 0.12)
		fence_words.rotation.y = yaw

	var quad := QuadMesh.new()
	quad.size = Vector2(0.5, 0.56)
	var mat := _mat(Color.WHITE, true)
	mat.vertex_color_use_as_albedo = true
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = quad
	mm.instance_count = seats.size()
	for i in seats.size():
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, seats[i][2]), seats[i][0]))
		mm.set_instance_color(i, seats[i][1])
	var crowd := MultiMeshInstance3D.new()
	crowd.multimesh = mm
	crowd.material_override = mat
	add_child(crowd)

## Arco azul por el que salen los equipos, con estrellas y los dos escudos.
func _build_arch() -> void:
	_arch = Node3D.new()
	_arch.position = Vector3(0, 0, arch_z)
	add_child(_arch)
	const R0 := 3.7
	const R1 := 6.0
	const DEPTH := 1.6
	const N := 36
	var faces := SurfaceTool.new()
	faces.begin(Mesh.PRIMITIVE_TRIANGLES)
	var edge := SurfaceTool.new()
	edge.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in N:
		var a := -0.18 + (PI + 0.36) * i / N
		var b := -0.18 + (PI + 0.36) * (i + 1) / N
		var pa := Vector3(cos(a), sin(a), 0)
		var pb := Vector3(cos(b), sin(b), 0)
		var d := Vector3(0, 0, DEPTH * 0.5)
		for z in [d, -d]:
			_quad(faces, pa * R0 + z, pa * R1 + z, pb * R1 + z, pb * R0 + z)
			var push: Vector3 = z * 1.04
			_quad(edge, pa * R0 + push, pa * (R0 + 0.14) + push, pb * (R0 + 0.14) + push, pb * R0 + push)
			_quad(edge, pa * (R1 - 0.14) + push, pa * R1 + push, pb * R1 + push, pb * (R1 - 0.14) + push)
		_quad(faces, pa * R1 + d, pa * R1 - d, pb * R1 - d, pb * R1 + d)
		_quad(faces, pa * R0 + d, pa * R0 - d, pb * R0 - d, pb * R0 + d)
	_node(_arch, faces.commit(), _mat(BLUE, true))
	_node(_arch, edge.commit(), _mat(CYAN, true))
	var ids := [GameData.home_team_id, GameData.away_team_id]
	for face in [1.0, -1.0]:
		var z: float = face * (DEPTH * 0.5 + 0.05)
		for i in 2:
			var s := Sprite3D.new()
			s.texture = GameData.get_team_flag_texture(ids[i])
			s.pixel_size = 1.6 / s.texture.get_width()
			var a := deg_to_rad(148.0 if (i == 0) == (face > 0.0) else 32.0)
			s.position = Vector3(cos(a), sin(a), 0) * (R0 + R1) * 0.5 + Vector3(0, 0, z)
			s.rotation.y = 0.0 if face > 0.0 else PI
			_arch.add_child(s)
		for k in 9:
			var deg := [8.0, 52.0, 68.0, 90.0, 112.0, 128.0, 172.0, 18.0, 162.0]
			var a := deg_to_rad(deg[k])
			var size := 0.55 if k % 2 == 1 else 0.34
			_star(_arch, size, Color(0.55, 0.75, 1.0), Vector3(cos(a), sin(a), 0) * (R0 + R1) * 0.5 + Vector3(0, 0, z))
		var t := _text(_arch, "COPA DE CAMPEONES", 96, 0.006, Color.WHITE, Vector3(0, R1 - 0.55, z + face * 0.02))
		t.rotation.y = 0.0 if face > 0.0 else PI
	# Alfombra de salida
	_box(_arch, Vector3(5.4, 0.02, 16.0), _mat(NIGHT), Vector3(0, 0.02, 3.0))
	for x in [-2.7, 2.7]:
		_box(_arch, Vector3(0.14, 0.03, 16.0), _mat(CYAN, true), Vector3(x, 0.03, 3.0))

func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for v in [a, b, c, a, c, d]:
		st.add_vertex(v)

## Superficie de revolucion a partir de un perfil [radio, altura].
func _lathe(profile: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	const N := 40
	for i in N:
		var a := TAU * i / N
		var b := TAU * (i + 1) / N
		for k in profile.size() - 1:
			var p: Vector2 = profile[k]
			var q: Vector2 = profile[k + 1]
			_quad(st, Vector3(cos(a) * p.x, p.y, sin(a) * p.x), Vector3(cos(b) * p.x, p.y, sin(b) * p.x),
				Vector3(cos(b) * q.x, q.y, sin(b) * q.x), Vector3(cos(a) * q.x, q.y, sin(a) * q.x))
	st.index()
	st.generate_normals()
	return st.commit()

## Trofeo propio: copa de plata con asas y cintas con los colores de los equipos.
func _build_cup() -> void:
	_cup = Node3D.new()
	add_child(_cup)
	var glass := _mat(Color(0.7, 0.85, 1.0, 0.28), false, 0.3, 0.05)
	_node(_cup, _lathe([Vector2(0.42, 0), Vector2(0.12, 0.12), Vector2(0.1, 0.85), Vector2(0.46, 1.02), Vector2(0.46, 1.07), Vector2(0.0, 1.07)]), glass)
	var silver := _mat(SILVER, false, 0.75, 0.22)
	silver.emission_enabled = true
	silver.emission = Color(0.16, 0.18, 0.24)
	var body := [Vector2(0.0, 1.07), Vector2(0.26, 1.07), Vector2(0.27, 1.13), Vector2(0.11, 1.2), Vector2(0.08, 1.34),
		Vector2(0.15, 1.42), Vector2(0.27, 1.58), Vector2(0.34, 1.8), Vector2(0.36, 2.02), Vector2(0.31, 2.1), Vector2(0.34, 2.15),
		Vector2(0.28, 2.16), Vector2(0.24, 2.04), Vector2(0.0, 1.95)]
	_node(_cup, _lathe(body), silver)
	for x in [-1.0, 1.0]:
		for i in 14:
			var a := -PI * 0.48 + PI * 0.96 * i / 13.0
			var p := Vector3(x * (0.31 + cos(a) * 0.19), 1.82 + sin(a) * 0.29, 0)
			var s := SphereMesh.new()
			s.radius = 0.032
			s.height = 0.064
			_node(_cup, s, silver, p)
			if i < 13:
				var b := -PI * 0.48 + PI * 0.96 * (i + 1) / 13.0
				var q := Vector3(x * (0.31 + cos(b) * 0.19), 1.82 + sin(b) * 0.29, 0)
				var c := CylinderMesh.new()
				c.top_radius = 0.03
				c.bottom_radius = 0.03
				c.height = p.distance_to(q) + 0.01
				var seg := _node(_cup, c, silver, (p + q) * 0.5)
				seg.quaternion = Quaternion(Vector3.UP, (q - p).normalized())
		var tid: int = GameData.home_team_id if x < 0.0 else GameData.away_team_id
		var tones := [GameData.get_team_primary_color(tid), GameData.get_team_secondary_color(tid)]
		for k in 2:
			var ribbon := _box(_cup, Vector3(0.055, 0.82, 0.012), _mat(tones[k], true), Vector3(x * (0.48 + k * 0.06), 1.66, 0.04 - k * 0.02))
			ribbon.rotation.z = x * (0.05 + k * 0.05)
	_text(_cup, "COPA DE\nCAMPEONES", 64, 0.0017, Color(0.12, 0.14, 0.22), Vector3(0, 1.83, 0.37))
	var light := OmniLight3D.new()
	light.position = Vector3(0.8, 2.4, 1.4)
	light.omni_range = 5.0
	light.light_energy = 2.0
	_cup.add_child(light)

## Letras gigantes y los dos escudos sobre el cesped, delante de la fila.
func _build_letters() -> void:
	_letters = Node3D.new()
	add_child(_letters)
	for row in [["COPA DE", 8.6, 1.15], ["CAMPEONES", 13.0, 1.5]]:
		var tm := TextMesh.new()
		tm.text = row[0]
		tm.font = FONT
		tm.font_size = 128
		tm.pixel_size = float(row[2]) / 96.0
		tm.depth = 0.22
		var n := _node(_letters, tm, _mat(Color(0.93, 0.95, 1.0), true), Vector3(0, float(row[2]) * 0.55, row[1]))
		n.rotation.x = -0.25
	var ids := [GameData.home_team_id, GameData.away_team_id]
	for i in 2:
		var x := -12.0 if i == 0 else 12.0
		_box(_letters, Vector3(6.4, 0.08, 4.4), _mat(BLUE, true), Vector3(x, 0.05, 11.5))
		var s := Sprite3D.new()
		s.texture = GameData.get_team_flag_texture(ids[i])
		s.pixel_size = 4.6 / s.texture.get_width()
		s.position = Vector3(x, 0.11, 11.5)
		s.rotation.x = -PI / 2
		_letters.add_child(s)

## Lona redonda con estrellas en el centro, sostenida por un anillo de voluntarios.
func _build_cloth() -> void:
	_cloth = Node3D.new()
	_cloth.position = Vector3(0, 0, -7.0)
	add_child(_cloth)
	const R := 7.0
	_node(_cloth, _lathe([Vector2(0.0, 1.25), Vector2(R * 0.6, 1.15), Vector2(R, 0.95)]), _mat(Color(0.93, 0.94, 0.98), true))
	var flat := Node3D.new()
	flat.position.y = 1.29
	flat.rotation.x = -PI / 2
	_cloth.add_child(flat)
	for i in 8:
		var a := TAU * i / 8.0
		_star(flat, 1.25, BLUE, Vector3(cos(a), sin(a), 0) * 4.4)
	_star(flat, 2.3, BLUE, Vector3.ZERO)
	var skin := _mat(Color(0.62, 0.45, 0.35))
	var suit := _mat(Color(0.66, 0.69, 0.78))
	var legs := _mat(Color(0.12, 0.13, 0.2))
	for i in 28:
		var a := TAU * i / 28.0
		var who := Node3D.new()
		who.position = Vector3(sin(a), 0, cos(a)) * (R + 0.35)
		who.rotation.y = a
		_cloth.add_child(who)
		for x in [-0.12, 0.12]:
			_box(who, Vector3(0.16, 0.8, 0.18), legs, Vector3(x, 0.4, 0))
		var torso := CapsuleMesh.new()
		torso.radius = 0.23
		torso.height = 0.8
		_node(who, torso, suit, Vector3(0, 1.12, 0))
		var head := SphereMesh.new()
		head.radius = 0.14
		head.height = 0.3
		_node(who, head, skin, Vector3(0, 1.66, 0))
		for x in [-0.26, 0.26]:
			var arm := _box(who, Vector3(0.11, 0.11, 0.6), suit, Vector3(x, 1.12, -0.28))
			arm.rotation.x = -0.15
