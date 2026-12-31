extends IntroCinematic
## Intro exclusiva de la Copa de Campeones: apertura con el trofeo, himno propio,
## lona en el circulo central y graficos azul noche y dorado.

const Look := preload("res://scripts/champions/champions_ui.gd")
const GOLD := Color("e9c46a")
const NAVY := Color("0b1730")
const IVORY := Color("f3efe3")

var _props: Node3D

func _build_shots() -> void:
	super._build_shots()
	_build_props()
	# Apertura con el trofeo y, tras la fila, himno con travelling por las caras
	_shot(6.0, Vector3(-6.6, 1.0, -3.6), Vector3(-5.4, 1.8, -4.2), Vector3(-4, 1.2, -7), Vector3(-4, 1.5, -7), 40, _opening)
	_shots.push_front(_shots.pop_back())
	_shot(9.0, Vector3(-13, 1.6, 4.2), Vector3(13, 1.6, 4.2), Vector3(-12, 1.35, 0), Vector3(12, 1.35, 0), 34, _anthem)
	_shots.insert(6, _shots.pop_back())

func _opening() -> void:
	_walk_start()
	_fanfare()
	_bug.visible = false
	var v := _box(Vector2(720, 200), Vector2(480, 0))
	v.add_child(_label("COPA DE", 40, Color.WHITE))
	v.add_child(_label("CAMPEONES", 84, GOLD))
	v.add_child(_label(GameData.get_cup_round_name(), 24, Color.WHITE))

func _anthem() -> void:
	_line_up()
	_fanfare()

## El guion normal se desplaza por las dos tomas nuevas.
func _next() -> void:
	super._next()
	if _done:
		return
	if _i == 1:
		for c in _ui.get_children():
			c.queue_free()
		_lower_third()
	elif _i == 0:
		for c in _ui.get_children():
			if c is PanelContainer and c.name == "Stadium":
				c.queue_free()
	elif _i == 3:
		_start_confetti()
		SoundFX.play_sfx("cheer")

func _label(text: String, size: int, color: Color) -> Label:
	return Look.text(text, size, color, Look.F_HEAVY, HORIZONTAL_ALIGNMENT_CENTER)

func _box(pos: Vector2, min_size: Vector2, color: Color = Color(0.04, 0.08, 0.18, 0.94)) -> VBoxContainer:
	var pc := Look.panel(color, GOLD, 18)
	pc.position = pos
	pc.custom_minimum_size = min_size
	_ui.add_child(pc)
	var v := VBoxContainer.new()
	pc.add_child(v)
	return v

## Las tarjetas de alineacion pasan de verde a dorado y marfil.
func _panel(pos: Vector2, min_size: Vector2, color: Color) -> VBoxContainer:
	_bug.visible = false
	return _box(pos, min_size, GOLD if color == GREEN else IVORY)

func _card_vs() -> void:
	_bug.visible = false
	var v := _box(Vector2(140, 150), Vector2(1000, 400))
	v.add_child(_label("COPA DE CAMPEONES  ·  " + GameData.get_cup_round_name(), 26, GOLD))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 40)
	v.add_child(row)
	for i in 2:
		var tid: int = GameData.home_team_id if i == 0 else GameData.away_team_id
		var col := VBoxContainer.new()
		col.custom_minimum_size = Vector2(330, 0)
		col.add_child(Look.crest(tid, 230))
		col.add_child(_label(_team(tid), 36, Color.WHITE))
		if i == 1:
			var cup := Look.Celebration.new()
			cup.confetti = false
			cup.custom_minimum_size = Vector2(160, 240)
			row.add_child(cup)
		row.add_child(col)
	if GameData.agg != [0, 0]:
		v.add_child(_label("GLOBAL  %d - %d" % [GameData.agg[0], GameData.agg[1]], 30, GOLD))

func _lower_third() -> void:
	var v := _box(Vector2(48, 590), Vector2(520, 0))
	v.add_child(Look.text("NOCHE DE COPA", 34, GOLD, Look.F_HEAVY))
	v.add_child(Look.text("%s  vs  %s" % [_team(GameData.home_team_id), _team(GameData.away_team_id)], 22))
	v.get_parent().name = "Stadium"

func _build_scorebug() -> Control:
	var root := Control.new()
	UI.full_rect(root)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pc := Look.panel(Color(0.04, 0.08, 0.18, 0.94), GOLD, 8)
	pc.position = Vector2(28, 24)
	root.add_child(pc)
	pc.add_child(Look.text("  COPA DE CAMPEONES  ·  %s  " % GameData.get_cup_round_name(), 20, GOLD))
	return root

## Papelitos dorados y blancos.
func _start_confetti() -> void:
	super._start_confetti()
	for i in _confetti.get_child_count():
		var mesh := (_confetti.get_child(i) as CPUParticles3D).mesh as QuadMesh
		(mesh.material as StandardMaterial3D).albedo_color = [GOLD, IVORY, Color("9cc3ee")][i % 3]

func _finish() -> void:
	if not _done and _props != null:
		_props.queue_free()
	super._finish()

func _mesh(mesh: Mesh, color: Color, pos: Vector3, metal: float = 0.0) -> MeshInstance3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metal
	m.roughness = 0.35
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = m
	_props.add_child(n)
	n.position = pos
	return n

func _cyl(top: float, bottom: float, height: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = height
	return c

func _build_props() -> void:
	_props = Node3D.new()
	mm.add_child(_props)
	# Trofeo sobre su pedestal, a la salida del tunel
	var at := Vector3(-4.0, 0, -7.0)
	_mesh(_cyl(0.3, 0.38, 0.9), NAVY, at + Vector3(0, 0.45, 0))
	_mesh(_cyl(0.16, 0.22, 0.1), GOLD, at + Vector3(0, 0.95, 0), 0.8)
	_mesh(_cyl(0.05, 0.08, 0.3), GOLD, at + Vector3(0, 1.15, 0), 0.8)
	_mesh(_cyl(0.3, 0.08, 0.45), GOLD, at + Vector3(0, 1.52, 0), 0.8)
	for x in [-0.29, 0.29]:
		var ring := TorusMesh.new()
		ring.inner_radius = 0.09
		ring.outer_radius = 0.13
		_mesh(ring, GOLD, at + Vector3(x, 1.56, 0), 0.8).rotation.x = PI / 2
	# Lona del circulo central
	_mesh(_cyl(8.0, 8.0, 0.02), GOLD, Vector3(0, 0.03, 0))
	_mesh(_cyl(7.5, 7.5, 0.02), NAVY, Vector3(0, 0.05, 0))
	var text := Label3D.new()
	text.text = "COPA DE\nCAMPEONES"
	text.font = preload("res://assets/fonts/BarlowCondensed-ExtraBold.ttf")
	text.font_size = 256
	text.pixel_size = 0.009
	text.modulate = GOLD
	_props.add_child(text)
	text.position = Vector3(0, 0.08, 4.0)
	text.rotation.x = -PI / 2

## Fanfarria original, generada por codigo (no usa ningun himno real).
func _fanfare() -> void:
	const RATE := 22050
	var chords := [[196.0, 247.0, 294.0], [220.0, 262.0, 330.0], [262.0, 330.0, 392.0], [294.0, 370.0, 440.0], [392.0, 494.0, 587.0]]
	var bytes := PackedByteArray()
	for i in chords.size():
		var secs := 3.0 if i == chords.size() - 1 else 1.1
		for s in int(secs * RATE):
			var t := float(s) / RATE
			var env := minf(t / 0.12, 1.0) * minf((secs - t) / 0.3, 1.0)
			var v := 0.0
			for f: float in chords[i]:
				v += sin(TAU * f * t) + 0.35 * sin(TAU * f * 2.0 * t)
			bytes.resize(bytes.size() + 2)
			bytes.encode_s16(bytes.size() - 2, int(v / 4.1 * env * 9000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	var player := get_node_or_null("Fanfare") as AudioStreamPlayer
	if player == null:
		player = AudioStreamPlayer.new()
		player.name = "Fanfare"
		add_child(player)
	player.stream = wav
	player.play()
