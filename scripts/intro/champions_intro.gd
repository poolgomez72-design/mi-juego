extends IntroCinematic
## Entrada exclusiva de la Copa de Campeones: estadio de noche con mosaicos, arco de salida,
## trofeo, letras gigantes, lona en el centro, tarjeta azul y alineaciones.
## Los disenos (trofeo, emblema, arco) son propios del juego.

const Look := preload("res://scripts/champions/champions_ui.gd")
const Stage := preload("res://scripts/intro/champions_stage.gd")
const BLUE := Color("0a1fb0")
const NIGHT := Color("050a2e")
const CYAN := Color("4fd2ff")

const LINE_Z := 5.0       # fila de los equipos
const ARCH_Z := -27.0     # arco de salida
const CUP_Z := -15.0      # trofeo durante la salida
const WALK := 1.1         # m/s, igual que el ritmo de la caminata

var _stage: Node3D
var _tags: Array[String] = []

class BlueWipe extends IntroCinematic.Wipe:
	func _draw() -> void:
		if cover <= 0.0:
			return
		var skew := size.y * 0.35
		var full := size.x + skew + 40.0
		var x0 := full * (1.0 - cover) if leaving else 0.0
		var x1 := full if leaving else full * cover
		for band in [[Color("4fd2ff"), 46.0], [Color("2a3df0"), 22.0], [Color("050a2e"), 0.0]]:
			var a: float = x0 - band[1]
			var b: float = x1 + band[1]
			draw_colored_polygon(PackedVector2Array([Vector2(a, 0), Vector2(b, 0), Vector2(b - skew, size.y), Vector2(a - skew, size.y)]), band[0])

func _add(tag: String, dur: float, p0: Vector3, p1: Vector3, l0: Vector3, l1: Vector3, fov: float, setup: Callable = Callable(), move: Callable = Callable()) -> void:
	_shot(dur, p0, p1, l0, l1, fov, setup, move)
	_tags.append(tag)

func _build_shots() -> void:
	var old := _wipe
	_wipe = BlueWipe.new()
	_wipe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(UI.full_rect(_wipe))
	move_child(_wipe, old.get_index())
	old.queue_free()
	_stage = Stage.new()
	_stage.arch_z = ARCH_Z
	mm.add_child(_stage)

	# 1. El trofeo delante del arco
	_add("apertura", 7.0, Vector3(2.6, 0.7, CUP_Z + 4.6), Vector3(-1.8, 1.25, CUP_Z + 3.6), Vector3(0, 2.0, CUP_Z), Vector3(0, 1.75, CUP_Z), 40, _opening)
	# 2. Desde detras del arco de futbol, mirando los mosaicos
	_add("estadio", 6.0, Vector3(-62, 3.6, 9), Vector3(-60, 4.6, -3), Vector3(-30, 6.0, -30), Vector3(-20, 6.5, -34), 52, _walk_start)
	# 3. Tarjeta del partido
	_add("tarjeta", 7.0, Vector3(-30, 24, 46), Vector3(-10, 21, 42), Vector3(0, 3, -12), Vector3(0, 3, -12), 52, _card_vs)
	# 4. Salida por el arco, camara detras de los jugadores
	_add("salida", 9.0, Vector3(3.4, 2.1, ARCH_Z - 9.0), Vector3(2.2, 2.0, ARCH_Z - 3.0), Vector3(0, 1.5, ARCH_Z), Vector3(0, 1.4, ARCH_Z + 8), 46, _walk_start, _walk)
	# 5. Pasan junto al trofeo
	_add("trofeo", 9.0, Vector3(-6.4, 1.5, CUP_Z + 6.5), Vector3(-4.6, 1.6, CUP_Z + 4.0), Vector3(0, 1.5, CUP_Z - 1), Vector3(0, 1.6, CUP_Z), 40, _walk_past, _walk)
	# 6. Gran plano de la formacion
	_add("formacion", 8.0, Vector3(-9, 13, 33), Vector3(6, 9.5, 28), Vector3(0, 0.5, 4), Vector3(0, 0.8, 5), 46, _formation)
	# 7 y 8. Travelling por las caras
	_add("caras", 9.0, Vector3(-13.5, 1.55, LINE_Z + 3.8), Vector3(-3.5, 1.55, LINE_Z + 3.8), Vector3(-12, 1.4, LINE_Z), Vector3(-5, 1.4, LINE_Z), 34, _faces.bind(0), _face_names.bind(0))
	_add("caras", 9.0, Vector3(3.5, 1.55, LINE_Z + 3.8), Vector3(13.5, 1.55, LINE_Z + 3.8), Vector3(5, 1.4, LINE_Z), Vector3(12, 1.4, LINE_Z), 34, _faces.bind(1), _face_names.bind(1))
	# 9. La lona del circulo central
	_add("lona", 6.0, Vector3(-4, 10, -23), Vector3(5, 8.5, -21), Vector3(0, 0.5, -6), Vector3(0, 0.8, -5), 52, _cloth_shot)
	# 10. Saludo
	_add("saludo", 9.0, Vector3(-0.5, 1.9, LINE_Z + 4.8), Vector3(-4.5, 1.8, LINE_Z + 4.4), Vector3(-4, 1.2, LINE_Z), Vector3(-8, 1.2, LINE_Z), 40, _greet_start, _greet)
	# 11. Alineaciones
	var before := _shots.size()
	_team_shots(GameData.home_team_id, 0, -1.0)
	_team_shots(GameData.away_team_id, 1, 1.0)
	for i in range(before, _shots.size()):
		_tags.append("alineacion")
	# 12. Cada uno a su puesto
	for pick in [[_home, Player.Role.FW], [_away, Player.Role.FW]]:
		_position_shot(pick[0], pick[1])
		_shots.back()["d"] = 7.0
		_tags.append("puestos")

# ---------- movimientos ----------
## Dos filas detras del arco, arbitros delante.
func _walk_start() -> void:
	_stage.show_layout("salida", CUP_Z)
	for i in 11:
		_place(_home[i], Vector3(-1.5, 0, ARCH_Z - 0.5 - i * 1.4), PI, A_WALK)
		_place(_away[i], Vector3(1.5, 0, ARCH_Z - 0.5 - i * 1.4), PI, A_WALK)
	for i in _refs.size():
		_place(_refs[i], Vector3([0.0, -1.0, 1.0][i % 3], 0, ARCH_Z + 2.0 - (0.6 if i > 0 else 0.0)), PI, A_WALK)

## Misma salida, ya adelantada hasta el trofeo.
func _walk_past() -> void:
	_walk_start()
	for n in _everyone():
		n.global_position.z += 9.0

func _walk(delta: float) -> void:
	for n in _everyone():
		n.global_position.z += WALK * delta

func _line_up() -> void:
	for i in 11:
		_place(_home[i], Vector3(-2.6 - i * 1.25, 0, LINE_Z), PI, A_STAND)
		_place(_away[i], Vector3(2.6 + i * 1.25, 0, LINE_Z), PI, A_STAND)
	for i in _refs.size():
		_place(_refs[i], Vector3([0.0, -1.1, 1.1][i % 3], 0, LINE_Z), PI, A_STAND)

func _greet_start() -> void:
	_stage.show_layout("formacion", CUP_Z)
	_line_up()
	for i in 11:
		_place(_away[i], Vector3(-2.0 + i * 1.25, 0, LINE_Z + 0.95), PI * 0.5, A_WALK)

func _formation() -> void:
	_stage.show_layout("formacion", CUP_Z)
	_line_up()

func _cloth_shot() -> void:
	_formation()
	_stage.show_layout("lona", CUP_Z)

func _opening() -> void:
	_walk_start()
	_fanfare()
	var v := _box(Vector2(48, 570), Vector2(440, 0))
	v.add_child(_label("COPA DE CAMPEONES", 46, Color.WHITE))
	v.add_child(_label(GameData.get_cup_round_name(), 24, CYAN))

func _faces(_side: int) -> void:
	_formation()
	_fanfare()

## Nombre del jugador que tiene delante la camara.
func _face_names(_delta: float, side: int) -> void:
	var squad: Array[Player] = _home if side == 0 else _away
	var x := cam.global_position.x + (1.0 if side == 0 else -1.0)
	var best: Player = squad[0]
	for p in squad:
		if absf(p.global_position.x - x) < absf(best.global_position.x - x):
			best = p
	if _ui.get_meta("player", 0) != best.get_instance_id():
		_ui.set_meta("player", best.get_instance_id())
		for c in _ui.get_children():
			c.queue_free()
		_name_card(best)

# ---------- graficos ----------
func _label(text: String, size: int, color: Color) -> Label:
	return Look.text(text, size, color, Look.F_HEAVY, HORIZONTAL_ALIGNMENT_CENTER)

func _box(pos: Vector2, min_size: Vector2, color: Color = Color(0.03, 0.06, 0.34, 0.9)) -> VBoxContainer:
	_bug.visible = false
	var pc := Look.panel(color, CYAN, 18)
	pc.position = pos
	pc.custom_minimum_size = min_size
	_ui.add_child(pc)
	var v := VBoxContainer.new()
	pc.add_child(v)
	return v

## Las tarjetas de alineacion pasan de verde a azul claro y blanco.
func _panel(pos: Vector2, min_size: Vector2, color: Color) -> VBoxContainer:
	return _box(pos, min_size, Color("7fdcff") if color == GREEN else Color("eef2ff"))

func _card_vs() -> void:
	_walk_start()
	_bug.visible = false
	var card := Stage.MatchCard.new()
	card.position = Vector2(200, 80)
	card.size = Vector2(880, 540)
	_ui.add_child(card)
	var ids := [GameData.home_team_id, GameData.away_team_id]
	for i in 2:
		var x := 60.0 if i == 0 else 540.0
		var crest := Look.crest(ids[i], 250)
		crest.position = Vector2(x + 15, 170)
		crest.size = Vector2(250, 156)
		card.add_child(crest)
		var n := _label(_team(ids[i]), 38, Color.WHITE)
		n.position = Vector2(x - 10, 360)
		n.size = Vector2(300, 50)
		n.clip_text = true
		card.add_child(n)
	var title := _label("COPA DE\nCAMPEONES", 46, Color.WHITE)
	title.position = Vector2(290, 215)
	title.size = Vector2(300, 140)
	title.add_theme_constant_override("line_spacing", -8)
	card.add_child(title)
	var sub := GameData.get_cup_round_name()
	if GameData.agg != [0, 0]:
		sub += "   ·   GLOBAL %d - %d" % [GameData.agg[0], GameData.agg[1]]
	var round_label := _label(sub, 24, CYAN)
	round_label.position = Vector2(0, 430)
	round_label.size = Vector2(880, 34)
	card.add_child(round_label)
	var stadium := _label(str(MatchHUD.Hub.STADIUM_LABELS.get(GameData.selected_stadium, GameData.selected_stadium)).to_upper(), 24, Color.WHITE)
	stadium.position = Vector2(0, 478)
	stadium.size = Vector2(880, 34)
	card.add_child(stadium)
	card.modulate.a = 0.0
	card.create_tween().tween_property(card, "modulate:a", 1.0, 0.45)

func _build_scorebug() -> Control:
	var root := Control.new()
	UI.full_rect(root)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pc := Look.panel(Color(0.03, 0.06, 0.34, 0.9), CYAN, 8)
	root.add_child(pc)
	pc.add_child(Look.text("  ★ COPA DE CAMPEONES  ·  EN VIVO  ", 18, Color.WHITE))
	pc.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 24)
	pc.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	return root

# ---------- control ----------
func _next() -> void:
	_i += 1
	_t = 0.0
	if _i >= _shots.size():
		_finish()
		return
	for c in _ui.get_children():
		c.queue_free()
	_ui.remove_meta("player")
	for n in _everyone():
		n.visible = true
	_bug.visible = true
	var setup: Callable = _shots[_i]["setup"]
	if setup.is_valid():
		setup.call()
	var tag := _tags[_i]
	if tag in ["alineacion", "puestos"]:
		_stage.show_layout("juego", CUP_Z)
	if tag == "salida":
		SoundFX.play_sfx("cheer")
		_start_confetti()
	elif tag == "formacion":
		SoundFX.play_sfx("cheer")
	elif tag == "saludo" and _confetti != null:
		_confetti.queue_free()
		_confetti = null

## Papelitos plateados y azules.
func _start_confetti() -> void:
	super._start_confetti()
	for i in _confetti.get_child_count():
		var mesh := (_confetti.get_child(i) as CPUParticles3D).mesh as QuadMesh
		(mesh.material as StandardMaterial3D).albedo_color = [Color("dfe8ff"), CYAN, Color("2a3df0")][i % 3]

func _finish() -> void:
	if not _done and _stage != null:
		_stage.restore()
		_stage.queue_free()
	super._finish()

## Fanfarria original, generada por codigo (no usa ningun himno real).
func _fanfare() -> void:
	const RATE := 22050
	var player := get_node_or_null("Fanfare") as AudioStreamPlayer
	if player != null and player.playing:
		return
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
	if player == null:
		player = AudioStreamPlayer.new()
		player.name = "Fanfare"
		add_child(player)
	player.stream = wav
	player.play()
