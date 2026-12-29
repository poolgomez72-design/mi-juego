class_name IntroCinematic
extends CanvasLayer
## Intro estilo FIFA: estadio, salida al campo, VS, formaciones, saludo y figuras.
## Enter / Espacio / Esc / Start salta toda la intro.

signal finished

const UI := preload("res://scripts/ui/fifa_ui.gd")
const GREEN := Color("17d65c")
## Animaciones creadas en cine_anims.gd
const A_WALK := "cine_walk"
const A_STAND := "cine_behind"
const A_HYPE := "cine_clap"

var mm: MatchManager
var cam: Camera3D
var _home: Array[Player] = []
var _away: Array[Player] = []
var _refs: Array[Referee] = []
var _shots: Array[Dictionary] = []
var _i := -1
var _t := 0.0
var _ui: Control
var _fade: ColorRect
var _done := false
var _bug: Control      # marcador de TV arriba
var _wipe: Wipe        # cortinilla entre tomas
var _confetti: Node3D
var _clock := 0.0

## Cortinilla diagonal de transmision: entra por la izquierda y sale por la derecha.
class Wipe extends Control:
	var cover := 0.0
	var leaving := false

	func _draw() -> void:
		if cover <= 0.0:
			return
		var w := size.x
		var h := size.y
		var skew := h * 0.35
		var full := w + skew + 40.0
		var x0 := full * (1.0 - cover) if leaving else 0.0
		var x1 := full if leaving else full * cover
		for band in [[GREEN, 40.0], [UI.DARK, 0.0]]:
			var a: float = x0 - band[1]
			var b: float = x1 + band[1]
			draw_colored_polygon(PackedVector2Array([Vector2(a, 0), Vector2(b, 0), Vector2(b - skew, h), Vector2(a - skew, h)]), band[0])

func _init(manager: MatchManager) -> void:
	mm = manager
	layer = 20

func _ready() -> void:
	cam = mm.cam
	CineAnims.install(PlayerAnimCache.get_library())
	for p in mm.players:
		(_home if p.team_side == 0 else _away).append(p)
		p.set_controlled(false)
	_refs.append(mm._main_ref)
	_refs.append_array(mm._linesmen)
	mm.ball.visible = false
	mm.hud.visible = false
	_ui = Control.new()
	add_child(UI.full_rect(_ui))
	_bug = _build_scorebug()
	add_child(_bug)
	_wipe = Wipe.new()
	_wipe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(UI.full_rect(_wipe))
	_fade = ColorRect.new()
	_fade.color = Color.BLACK
	add_child(UI.full_rect(_fade))
	var skip := UI.label("ENTER / ESPACIO: saltar", 15, UI.MUTED)
	add_child(skip)
	skip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	_build_shots()
	_next()

## Cada toma: duracion, camara inicial -> final (posicion, punto de mira, fov).
func _shot(dur: float, p0: Vector3, p1: Vector3, l0: Vector3, l1: Vector3, fov: float, setup: Callable = Callable(), move: Callable = Callable()) -> void:
	_shots.append({"d": dur, "p0": p0, "p1": p1, "l0": l0, "l1": l1, "fov": fov, "setup": setup, "move": move})

func _build_shots() -> void:
	var hid := GameData.home_team_id
	var aid := GameData.away_team_id
	_shot(7.0, Vector3(-61, 2.4, 12), Vector3(-59, 3.2, -6), Vector3(-42, 2, -4), Vector3(-20, 3, -10), 52, _walk_start)
	_shot(8.0, Vector3(0, 27, 50), Vector3(0, 23, 44), Vector3(0, 0, -6), Vector3(0, 0, -6), 50, _card_vs)
	# salida al campo desde la banda (la camara acompana) y vista abierta
	_shot(10.0, Vector3(7, 1.7, -7), Vector3(7, 1.6, 6), Vector3(0, 1.1, -13), Vector3(0, 1.1, 0), 42, _walk_start, _walk)
	_shot(7.0, Vector3(-14, 4, 25), Vector3(10, 4, 25), Vector3(-2, 1, 0), Vector3(2, 1, 4), 46, Callable(), _walk)
	_shot(7.0, Vector3(6, 4, 27), Vector3(-6, 4, 27), Vector3(0, 1.5, 0), Vector3(0, 1.5, 0), 40, _line_up)
	# capitan y arquero de cerca
	_shot(6.0, Vector3(-2.4, 1.6, 3.6), Vector3(-4.2, 1.55, 3.2), Vector3(-3.2, 1.4, 0), Vector3(-3.6, 1.4, 0), 32, _line_up)
	_shot(9.0, Vector3(-14, 1.8, 5), Vector3(-2, 1.8, 5), Vector3(-11, 1.1, 0), Vector3(-2, 1.1, 0), 40, _line_up)
	_team_shots(hid, 0, -1.0)
	_shot(11.0, Vector3(-0.5, 1.9, 4.6), Vector3(-3.5, 1.8, 4.2), Vector3(-4, 1.2, 0), Vector3(-7.5, 1.2, 0), 40, _greet_start, _greet)
	_shot(11.0, Vector3(-14, 3, 9), Vector3(-10, 2.6, 8), Vector3(-9, 1, 0), Vector3(-7, 1, 0), 45, Callable(), _greet)
	_team_shots(aid, 1, 1.0)
	_shot(8.0, Vector3(0.6, 1.3, 2.6), Vector3(-0.6, 2.6, 3.4), Vector3(0, 1.1, 0), Vector3(0, 1.0, 0), 60, _huddle)
	_shot(9.0, Vector3(61, 4.2, 6), Vector3(60, 4.4, -4), Vector3(47, 1.1, 0), Vector3(47, 1.1, 0), 30, _gk_warmup)
	# final: caminan a sus puestos; se alterna un jugador de cada equipo
	for pick in [[_home, Player.Role.FW], [_away, Player.Role.FW], [_home, Player.Role.MF], [_away, Player.Role.MF]]:
		_position_shot(pick[0], pick[1])

func _team_shots(tid: int, side: int, s: float) -> void:
	var a := Vector3(s * 60, 2.0, 7)
	var b := Vector3(s * 62, 3.4, -3)
	var look := Vector3(s * 45, 1.8, 0)
	var squad: Array[Player] = _home if side == 0 else _away
	var groups := [[Player.Role.GK, "ARQUERO"], [Player.Role.DF, "DEFENSA"], [Player.Role.MF, "MEDIOCAMPO"], [Player.Role.FW, "DELANTERA"]]
	for g in groups:
		var line := squad.filter(func(p): return p.role == g[0])
		_shot(4.0, a, b, look, look, 45, _card_line.bind(tid, side, str(g[1]), line))
	_shot(9.0, b, a, look, look, 45, _card_squad.bind(tid, side))

const STROLL := 1.05  # m/s: caminata tranquila hacia el puesto

func _position_shot(squad: Array[Player], role: int) -> void:
	var star: Player = squad.filter(func(p): return p.role == role)[0]
	_shot(11.0, Vector3.ZERO, Vector3.ZERO, Vector3.FORWARD, Vector3.FORWARD, 36, _positions_setup.bind(star), _positions_walk.bind(star))

# ---------- movimientos ----------
func _place(n: Node3D, pos: Vector3, yaw: float, anim: String) -> void:
	n.visible = true
	n.global_position = pos
	n.rotation.y = yaw
	n._play_anim(anim, 0.3)
	if n._anim_player != null and n._anim_player.current_animation != "":
		n._anim_player.seek(randf() * n._anim_player.current_animation_length, true)

func _walk_start() -> void:
	for i in 11:
		_place(_home[i], Vector3(-1.4, 0, -10.0 - i * 1.6), PI, A_WALK)
		_place(_away[i], Vector3(1.4, 0, -10.0 - i * 1.6), PI, A_WALK)
	for i in _refs.size():
		_place(_refs[i], Vector3([0.0, -1.0, 1.0][i % 3], 0, -7.5 - (0.6 if i > 0 else 0.0)), PI, A_WALK)

func _walk(delta: float) -> void:
	for n in _everyone():
		n.global_position.z += 1.1 * delta

func _line_up() -> void:
	for i in 11:
		_place(_home[i], Vector3(-2.6 - i * 1.25, 0, 0), PI, A_STAND)
		_place(_away[i], Vector3(2.6 + i * 1.25, 0, 0), PI, A_STAND)
	for i in _refs.size():
		_place(_refs[i], Vector3([0.0, -1.1, 1.1][i % 3], 0, 0), PI, A_STAND)

func _greet_start() -> void:
	_line_up()
	for i in 11:
		_place(_away[i], Vector3(-2.0 + i * 1.25, 0, 0.95), PI * 0.5, A_WALK)

func _greet(delta: float) -> void:
	for p in _away:
		p.global_position.x -= 1.1 * delta
		var meets := _home.any(func(h): return absf(p.global_position.x - h.global_position.x) < 0.55)
		p._play_anim("cine_walk_shake" if meets else A_WALK, 0.25)
	for h in _home:
		var near := _away.any(func(a): return absf(a.global_position.x - h.global_position.x) < 0.55)
		h._play_anim("cine_shake" if near else "cine_stand", 0.25)

func _only(list: Array) -> void:
	for n in _everyone():
		n.visible = list.has(n)

func _huddle() -> void:
	for i in 11:
		var a := TAU * i / 11.0
		_place(_away[i], Vector3(sin(a), 0, cos(a)) * 1.35, a, "cine_huddle")
	_only(_away)

func _gk_warmup() -> void:
	var gk: Player = _away.filter(func(p): return p.role == Player.Role.GK)[0]
	_place(gk, Vector3(48, 0, 0), -PI * 0.5, "cine_warmup")
	_only([gk])

## Cada jugador empieza a 10 m de su puesto de saque y llega caminando.
func _positions_setup(star: Player) -> void:
	for p in mm.players:
		var x := minf(p.home_anchor.x, -2.0) if p.team_side == 0 else maxf(p.home_anchor.x, 2.0)
		_place(p, Vector3(x, 0, p.home_anchor.z + 11.0), 0.0, A_WALK)
		p._anim_player.speed_scale = 0.95
	for r in _refs:
		r.visible = false
	_name_card(star)
	_follow(star)

func _positions_walk(delta: float, star: Player) -> void:
	for p in mm.players:
		p.global_position.z -= STROLL * delta
	_follow(star)

func _follow(star: Player) -> void:
	var k := clampf(_t / 11.0, 0.0, 1.0)
	cam.global_position = star.global_position + Vector3(lerpf(2.6, 1.2, k), 1.7, -5.0)
	cam.look_at(star.global_position + Vector3(0, 1.05, 0), Vector3.UP)

func _everyone() -> Array:
	var out: Array = []
	out.append_array(_home)
	out.append_array(_away)
	out.append_array(_refs)
	return out

# ---------- tarjetas ----------
func _team(tid: int) -> String:
	return str(GameData.get_team(tid).get("team_name", "?")).to_upper()

func _pname(p: Player) -> String:
	var rec := GameData.get_player_record(p.team_id, p.roster_slot)
	return str(rec.get("name", "Jugador %d" % p.shirt_number))

func _panel(pos: Vector2, min_size: Vector2, color: Color) -> VBoxContainer:
	_bug.visible = false
	var pc := PanelContainer.new()
	pc.position = pos
	pc.custom_minimum_size = min_size
	pc.add_theme_stylebox_override("panel", UI.box(color, GREEN, 3, 6, 20))
	_ui.add_child(pc)
	var v := VBoxContainer.new()
	pc.add_child(v)
	return v

func _center(l: Label) -> Label:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

func _card_vs() -> void:
	var ids := [GameData.home_team_id, GameData.away_team_id]
	var names := _panel(Vector2(360, 130), Vector2(270, 440), Color(0.94, 0.95, 0.94, 0.97))
	var flags := _panel(Vector2(650, 130), Vector2(270, 440), GREEN)
	for i in 2:
		if i == 1:
			names.add_child(_center(UI.label("vs", 34, UI.DARK, 0.8)))
		names.add_child(_center(UI.label(_team(ids[i]).substr(0, 3), 64, UI.DARK, 1.5)))
		names.add_child(_center(UI.label(_team(ids[i]), 18, UI.DARK, 0.8)))
		flags.add_child(UI.picture(GameData.get_team_flag_texture(ids[i]), Vector2(220, 190)))
	var stadium := str(MatchHUD.Hub.STADIUM_LABELS.get(GameData.selected_stadium, GameData.selected_stadium))
	names.add_child(_center(UI.label("\n" + stadium, 15, UI.DARK)))

## Retrato 3D del jugador con los brazos cruzados, como en las tarjetas del video.
func _portrait(p: Player) -> TextureRect:
	var vp := SubViewport.new()
	vp.size = Vector2i(280, 360)
	vp.own_world_3d = true
	vp.transparent_bg = true
	var model := p._model_root.duplicate() as Node3D
	model.rotation = Vector3.ZERO
	vp.add_child(model)
	var c := Camera3D.new()
	c.fov = 30
	c.position = Vector3(0, 1.32, 1.9)
	vp.add_child(c)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-25, 20, 0)
	vp.add_child(light)
	var holder := UI.picture(vp.get_texture(), Vector2(140, 180), false)
	holder.add_child(vp)
	var ap := model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	ap.ready.connect(func(): ap.play("we3/cine_crossed"))
	return holder

## Mini pizarra con la formacion; resalta la linea que se esta presentando.
func _board(side: int, role: int) -> Control:
	var board := Control.new()
	board.custom_minimum_size = Vector2(250, 190)
	var form: Array = MatchManager.FORMATION_TEMPLATES.get(GameData.resolve_formation(side), [])
	board.draw.connect(func():
		board.draw_rect(Rect2(0, 0, 250, 180), UI.DARK, false, 2.0)
		for slot in form:
			var pos := Vector2(125 + float(slot["z"]) * 4.4, 165 + (float(slot["x"]) + 49.5) * -3.2)
			board.draw_circle(pos, 8.0, GREEN if int(slot["role"]) == role else UI.DARK)
	)
	return board

func _header(tid: int, side: int, role: int = -1) -> VBoxContainer:
	var v := _panel(Vector2(70, 110), Vector2(300, 440), Color(0.93, 0.95, 0.93, 0.96))
	v.add_child(UI.picture(GameData.get_team_flag_texture(tid), Vector2(100, 60)))
	v.add_child(_center(UI.label(_team(tid), 24, UI.DARK, 1.3)))
	v.add_child(_center(UI.label(GameData.resolve_formation(side), 30, UI.DARK, 1.4)))
	v.add_child(_board(side, role))
	# Espacio del DT: se llenara cuando exista la base de datos de entrenadores.
	v.add_child(_center(UI.label("DIRECTOR TÉCNICO", 15, UI.DARK, 0.8)))
	v.add_child(_center(UI.label("—", 24, UI.DARK, 0.8)))
	return v

func _card_line(tid: int, side: int, title: String, line: Array) -> void:
	_header(tid, side, -1 if line.is_empty() else int(line[0].role))
	var v := _panel(Vector2(400, 130), Vector2(810, 420), GREEN)
	v.add_child(_center(UI.label(title, 30, UI.DARK, 1.4, 0.2)))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	v.add_child(row)
	for p in line:
		var cell := VBoxContainer.new()
		cell.custom_minimum_size = Vector2(140, 0)
		row.add_child(cell)
		cell.add_child(_portrait(p))
		cell.add_child(_center(UI.label(str(p.shirt_number), 48, UI.DARK, 1.6, 0.2)))
		var n := _center(UI.label(_pname(p), 17, UI.DARK, 0.9))
		n.clip_text = true
		cell.add_child(n)

func _card_squad(tid: int, side: int) -> void:
	_header(tid, side)
	var roster: Array = GameData.get_team(tid).get("players", [])
	var lineup: Array[int] = MatchManager.lineup_for(tid, GameData.resolve_formation(side))
	var subs: Array = []
	for i in roster.size():
		if not lineup.has(i):
			subs.append(i)
	var v := _panel(Vector2(400, 110), Vector2(810, 440), Color(0.93, 0.95, 0.93, 0.96))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 40)
	v.add_child(row)
	for col in [["TITULARES", lineup], ["SUPLENTES", subs.slice(0, 12)]]:
		var c := VBoxContainer.new()
		c.custom_minimum_size = Vector2(360, 0)
		row.add_child(c)
		c.add_child(UI.label(col[0], 24, UI.DARK, 1.4))
		for i in col[1]:
			var r: Dictionary = roster[i]
			c.add_child(UI.label("%2d   %s" % [int(r.get("shirt_number", 0)), str(r.get("name", "?"))], 19, UI.DARK, 0.6))

# ---------- transmision ----------
## Cuadro inferior con el jugador que sale en pantalla y su equipo.
func _name_card(p: Player) -> void:
	var accent := GameData.get_team_primary_color(p.team_id)
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UI.box(Color(UI.DARK, 0.9), accent, 0, 4, 12))
	(pc.get_theme_stylebox("panel") as StyleBoxFlat).border_width_bottom = 6
	_ui.add_child(pc)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	pc.add_child(row)
	row.add_child(UI.picture(GameData.get_team_flag_texture(p.team_id), Vector2(84, 56)))
	row.add_child(UI.label(str(p.shirt_number), 42, UI.TEXT, 1.4, 0.2))
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(280, 0)
	v.add_theme_constant_override("separation", 0)
	row.add_child(v)
	v.add_child(UI.label(_pname(p).to_upper(), 28, UI.TEXT, 1.2))
	v.add_child(UI.label(_team(p.team_id), 17, UI.MUTED, 0.8))
	pc.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 22)
	pc.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pc.modulate.a = 0.0
	var tw := pc.create_tween()
	tw.tween_interval(0.5)
	tw.tween_property(pc, "modulate:a", 1.0, 0.35)

## Presentacion del estadio en la primera toma.
func _lower_third() -> void:
	var stadium := str(MatchHUD.Hub.STADIUM_LABELS.get(GameData.selected_stadium, GameData.selected_stadium))
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UI.box(Color(UI.DARK, 0.9), GREEN, 0, 4, 14))
	(pc.get_theme_stylebox("panel") as StyleBoxFlat).border_width_left = 8
	_ui.add_child(pc)
	var v := VBoxContainer.new()
	pc.add_child(v)
	v.add_child(UI.label(stadium.to_upper(), 28, UI.TEXT, 1.2))
	v.add_child(UI.label("%s  vs  %s" % [_team(GameData.home_team_id), _team(GameData.away_team_id)], 18, UI.MUTED, 0.8))
	pc.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 48)

## Marcador 0-0 y aviso EN VIVO, como en la tele.
func _build_scorebug() -> Control:
	var root := Control.new()
	UI.full_rect(root)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var score := PanelContainer.new()
	score.position = Vector2(28, 24)
	score.add_theme_stylebox_override("panel", UI.box(Color(UI.DARK, 0.88), GREEN, 0, 4, 8))
	root.add_child(score)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	score.add_child(row)
	var ids := [GameData.home_team_id, GameData.away_team_id]
	for i in 2:
		if i == 1:
			row.add_child(UI.label("0 - 0", 22, GREEN, 1.2))
		var strip := ColorRect.new()
		strip.color = GameData.get_team_primary_color(ids[i])
		strip.custom_minimum_size = Vector2(6, 26)
		row.add_child(strip)
		row.add_child(UI.label(_team(ids[i]).substr(0, 3), 22, UI.TEXT, 1.2))
	row.add_child(UI.label("00:00", 20, UI.MUTED, 0.8))
	var live := PanelContainer.new()
	live.add_theme_stylebox_override("panel", UI.box(Color("d5162c"), Color.TRANSPARENT, 0, 4, 7))
	live.add_child(UI.label("● EN VIVO", 17, UI.TEXT, 1.0))
	root.add_child(live)
	live.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 24)
	return root

## Papelitos con los colores de los dos equipos mientras salen a la cancha.
func _start_confetti() -> void:
	_confetti = Node3D.new()
	mm.add_child(_confetti)
	var colors := [GameData.get_team_primary_color(GameData.home_team_id), GameData.get_team_primary_color(GameData.away_team_id), Color.WHITE]
	for c in colors:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.albedo_color = c
		var quad := QuadMesh.new()
		quad.size = Vector2(0.07, 0.11)
		quad.material = mat
		var part := CPUParticles3D.new()
		part.mesh = quad
		part.amount = 220
		part.lifetime = 9.0
		part.preprocess = 5.0
		part.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		part.emission_box_extents = Vector3(18, 0.5, 18)
		part.position = Vector3(0, 7, -4)
		part.direction = Vector3.DOWN
		part.spread = 35.0
		part.gravity = Vector3(0.15, -0.35, 0)
		part.initial_velocity_min = 0.3
		part.initial_velocity_max = 0.9
		part.angle_min = -180.0
		part.angle_max = 180.0
		part.particle_flag_rotate_y = true
		_confetti.add_child(part)

## Pulso suave de camarografo y cortinilla entre tomas.
func _broadcast_fx(delta: float, dur: float) -> void:
	_clock += delta
	cam.h_offset = sin(_clock * 1.7) * 0.012 + sin(_clock * 4.3) * 0.004
	cam.v_offset = sin(_clock * 2.3) * 0.009
	var first := _i == 0 and _t < 0.6
	var last := _i == _shots.size() - 1 and dur - _t < 0.6
	_fade.color.a = clampf(1.0 - minf(_t, dur - _t) / 0.6, 0.0, 1.0) if first or last else 0.0
	_wipe.leaving = _t < dur * 0.5
	var edge := _t if _wipe.leaving else dur - _t
	_wipe.cover = 0.0 if first or last else clampf(1.0 - edge / 0.3, 0.0, 1.0)
	_wipe.queue_redraw()

# ---------- control ----------
func _next() -> void:
	_i += 1
	_t = 0.0
	if _i >= _shots.size():
		_finish()
		return
	for c in _ui.get_children():
		c.queue_free()
	for n in _everyone():
		n.visible = true
	_bug.visible = true
	var setup: Callable = _shots[_i]["setup"]
	if setup.is_valid():
		setup.call()
	if _i == 0:
		_lower_third()
	elif _i == 2:
		_start_confetti()
		SoundFX.play_sfx("cheer")
	elif _i == 6 and _confetti != null:
		_confetti.queue_free()
		_confetti = null

func _process(delta: float) -> void:
	if _done:
		return
	_t += delta
	var s: Dictionary = _shots[_i]
	var k := smoothstep(0.0, 1.0, clampf(_t / float(s["d"]), 0.0, 1.0))
	cam.global_position = (s["p0"] as Vector3).lerp(s["p1"], k)
	cam.look_at((s["l0"] as Vector3).lerp(s["l1"], k), Vector3.UP)
	cam.fov = s["fov"]
	var move: Callable = s["move"]
	if move.is_valid():
		move.call(delta)
	_broadcast_fx(delta, float(s["d"]))
	if _t >= float(s["d"]):
		_next()

func _unhandled_input(event: InputEvent) -> void:
	var skip := event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")
	if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START:
		skip = true
	if skip:
		get_viewport().set_input_as_handled()
		_finish()

func _finish() -> void:
	if _done:
		return
	_done = true
	for n in _everyone():
		n.visible = true
	mm.ball.visible = true
	mm.hud.visible = true
	cam.h_offset = 0.0
	cam.v_offset = 0.0
	if _confetti != null:
		_confetti.queue_free()
	finished.emit()
	queue_free()
