extends Node
## Cinematica previa al partido: tomas del estadio, VS, salida por el tunel,
## saludo, primeros planos y alineaciones. Al terminar (o al saltarla) emite "finished".

signal finished

const Anims := preload("res://scripts/intro/intro_anims.gd")
const Overlay := preload("res://scripts/intro/intro_overlay.gd")

const LINE_Z := -12.0        # fila de saludo
const SPACING := 1.05        # separacion entre jugadores en la fila
const TUNNEL_Z := -38.5      # detras de esto el jugador sigue dentro del tunel
const WALK_SPEED := 1.45

var mm: MatchManager
var _overlay: CanvasLayer
var _shots: Array[Dictionary] = []
var _idx: int = -1
var _t: float = 0.0
var _done: bool = false
var _skip_requested: bool = false
var _sides: Array = [[], []]   # jugadores por equipo, en orden de puesto
var _refs: Array = []
var _viewports: Array[SubViewport] = []
var _portraits := {}

func _init(p_match: MatchManager) -> void:
	mm = p_match

func _ready() -> void:
	Anims.ensure()
	for p in mm.players:
		_sides[p.team_side].append(p)
		p.set_physics_process(false)
		_set_indicators(p, false)
	_refs.append(mm._main_ref)
	_refs.append_array(mm._linesmen)
	for r in _refs:
		r.set_physics_process(false)
	mm.ball.set_physics_process(false)
	mm.ball.visible = false
	mm.cam.set_process(false)
	mm.hud.visible = false
	_overlay = Overlay.new()
	add_child(_overlay)
	_build_portraits()
	_build_shots()
	_next_shot()

# ---------------------------------------------------------------- guion
func _build_shots() -> void:
	var home_id := GameData.home_team_id
	var away_id := GameData.away_team_id
	var stadium := GameData.selected_stadium
	var label: String = str(Overlay.Hub.STADIUM_LABELS.get(stadium, stadium))

	_add(5.0, func():
		_setup_warmup()
		_overlay.lower_third(label.to_upper(), "Bienvenidos al partido de hoy"),
		func(k: float, _d: float): _camera(Vector3(-42, 14, 30), Vector3(10, 21, 44), Vector3(-10, 0, -12), Vector3(0, 0, -8), 55, k))
	_add(4.5, func():
		_overlay.clear(),
		func(k: float, _d: float): _camera(Vector3(-55.8, 1.2, 7.6), Vector3(-53.6, 1.6, 6.6), Vector3(-40, 2.4, -4), Vector3(-28, 3.5, -18), 55, k))
	_add(4.5, func():
		_overlay.versus(home_id, away_id, stadium),
		func(k: float, _d: float): _camera(Vector3(-14, 24, 48), Vector3(14, 22, 46), Vector3(0, 0, -6), Vector3(0, 0, -6), 52, k))
	_add(7.0, func():
		_overlay.clear()
		_setup_walkout()
		SoundFX.play_sfx("cheer"),
		func(k: float, d: float):
			_update_walkout(d)
			_camera(Vector3(-6.5, 1.5, -24.0), Vector3(-4.5, 2.2, -19.0), Vector3(0.5, 1.2, -33.0), Vector3(0.0, 1.1, -30.0), 45, k))
	_add(4.0, func():
		_setup_lineup()
		_overlay.lower_third(_team_name(home_id) + "  -  " + _team_name(away_id), "Los equipos sobre el campo"),
		func(k: float, _d: float): _camera(Vector3(-15, 1.3, -1.5), Vector3(7, 3.2, 0.5), Vector3(-6, 1.6, LINE_Z), Vector3(3, 1.0, LINE_Z), 50, k))
	_add(7.0, func():
		_overlay.clear()
		_setup_lineup(),
		func(k: float, _d: float):
			_update_handshake(k * 7.0)
			_camera(Vector3(-9.4, 2.5, -7.2), Vector3(-6.0, 2.3, -7.4), Vector3(-5.6, 1.0, -11.6), Vector3(-3.6, 1.0, -11.6), 38, k))
	for side in 2:
		var star := _star_player(side)
		_add(3.2, func():
			_setup_lineup()
			star._play_anim("intro_stand" if side == 0 else "intro_clap", 0.0)
			_overlay.lower_third(star.player_name.to_upper(), _team_name(star.team_id), str(star.shirt_number)),
			func(k: float, _d: float):
				var at := star.global_position
				_camera(at + Vector3(-0.75, 1.55, 2.3), at + Vector3(0.45, 1.62, 1.9), at + Vector3(0, 1.38, 0), at + Vector3(0, 1.45, 0), 36, k))
	for side in 2:
		_add_lineup_shots(side)
	_add(3.0, func():
		_overlay.clear()
		_setup_lineup()
		for p in mm.players:
			p._play_anim("intro_clap" if p.slot_index % 3 == 0 else "intro_wave" if p.slot_index % 3 == 1 else "intro_stand", 0.2)
		SoundFX.play_sfx("cheer"),
		func(k: float, _d: float): _camera(Vector3(-6, 2.0, -2.0), Vector3(0, 6.0, 6.0), Vector3(-1, 1.2, LINE_Z), Vector3(0, 0, -6), 50, k))

func _add_lineup_shots(side: int) -> void:
	var tid := GameData.home_team_id if side == 0 else GameData.away_team_id
	var form := GameData.resolve_formation(side)
	var template: Array = MatchManager.FORMATION_TEMPLATES.get(form, MatchManager.FORMATION_TEMPLATES["4-4-2"])
	var coach := str(GameData.get_team(tid).get("coach", ""))
	var z := -10.0 if side == 0 else -4.0
	var background := func(k: float, _d: float):
		_camera(Vector3(-20, 6, z + 30), Vector3(20, 6, z + 30), Vector3(-6, 5, -30), Vector3(6, 5, -30), 55, k)
	var groups := [["PORTERO Y DEFENSA", [Player.Role.GK, Player.Role.DF]], ["MEDIOCAMPO", [Player.Role.MF]], ["DELANTERA", [Player.Role.FW]]]
	for group in groups:
		var slots: Array = []
		var entries: Array = []
		for p: Player in _sides[side]:
			if p.role in group[1]:
				slots.append(p.slot_index)
				entries.append({"name": p.player_name, "number": p.shirt_number, "portrait": _portraits[p]})
		if not slots.is_empty():
			_add(2.6, func(): _overlay.line_cards(tid, template, slots, entries, group[0], coach), background)

	var starters: Array = []
	var used := {}
	for p: Player in _sides[side]:
		starters.append({"name": p.player_name, "number": p.shirt_number})
		used[p.roster_slot] = true
	var subs: Array = []
	var roster: Array = GameData.get_team(tid).get("players", [])
	for i in roster.size():
		if not used.has(i) and subs.size() < 7:
			subs.append({"name": str(roster[i].get("name", "")), "number": int(roster[i].get("shirt_number", 0))})
	_add(3.8, func(): _overlay.full_list(tid, starters, subs, coach), background)

func _add(duration: float, enter: Callable, tick: Callable) -> void:
	_shots.append({"dur": duration, "enter": enter, "tick": tick})

func _next_shot() -> void:
	_idx += 1
	_t = 0.0
	if _idx >= _shots.size():
		skip_all()
		return
	_overlay.flash_in()
	_shots[_idx]["enter"].call()
	_shots[_idx]["tick"].call(0.0, 0.0)

func _process(delta: float) -> void:
	if _done:
		return
	# Se salta aqui y no en _input para que el mismo Esc no abra la pausa del partido
	if _skip_requested:
		skip_all()
		return
	_t += delta
	var shot: Dictionary = _shots[_idx]
	shot["tick"].call(smoothstep(0.0, 1.0, clampf(_t / float(shot["dur"]), 0.0, 1.0)) , delta)
	if _t >= float(shot["dur"]):
		_next_shot()

func _input(event: InputEvent) -> void:
	if _done or event.is_echo() or not event.is_pressed():
		return
	var skip := event.is_action("pause")
	var next := event.is_action("ui_accept") or event.is_action("pass_short") or event.is_action("p2_pass_short")
	if event is InputEventJoypadButton:
		skip = skip or event.button_index == JOY_BUTTON_START
		next = next or event.button_index == JOY_BUTTON_A
	if event is InputEventMouseButton:
		next = event.button_index == MOUSE_BUTTON_LEFT
	if skip:
		get_viewport().set_input_as_handled()
		_skip_requested = true
	elif next and _t > 0.25:
		get_viewport().set_input_as_handled()
		_next_shot()

## Devuelve el control al partido
func skip_all() -> void:
	if _done:
		return
	_done = true
	for p in mm.players:
		p.set_physics_process(true)
		p.visible = true
		p._current_anim = ""
		p._play_anim("idle", 0.0)
		_set_indicators(p, p.is_controlled)
	for r in _refs:
		r.set_physics_process(true)
		r.visible = true
		r._current_anim = ""
		r._play_anim("idle", 0.0)
	mm._main_ref.position = Vector3(-4.0, 0.0, -8.0)
	mm._linesmen[0].position = Vector3(12.0, 0.0, mm._linesmen[0].touchline_z)
	mm._linesmen[1].position = Vector3(-12.0, 0.0, mm._linesmen[1].touchline_z)
	mm.ball.set_physics_process(true)
	mm.ball.visible = true
	mm.cam.set_process(true)
	mm.cam._snap_to_target()
	mm.hud.visible = true
	finished.emit()
	queue_free()

# ---------------------------------------------------------------- puesta en escena
func _camera(from: Vector3, to: Vector3, look_from: Vector3, look_to: Vector3, fov: float, k: float) -> void:
	mm.cam.global_position = from.lerp(to, k)
	mm.cam.look_at(look_from.lerp(look_to, k), Vector3.UP)
	mm.cam.fov = fov

static func _set_indicators(p: Player, on: bool) -> void:
	if p._ring_mesh != null:
		p._ring_mesh.visible = on
	if p._name_label != null:
		p._name_label.visible = on

func _place(actor: Node3D, pos: Vector3, facing: Vector3, anim: String) -> void:
	actor.position = pos
	actor.rotation.y = atan2(-facing.x, -facing.z)
	actor.visible = true
	actor._play_anim(anim, 0.15)

## Calentamiento: cada uno en su puesto
func _setup_warmup() -> void:
	for p: Player in mm.players:
		var facing := Vector3.RIGHT if p.team_side == 0 else Vector3.LEFT
		_place(p, p.home_anchor, facing, "intro_stand")
	for r in _refs:
		_place(r, r.position, Vector3.BACK, "intro_stand")

func _setup_walkout() -> void:
	for side in 2:
		var x := -0.9 if side == 0 else 0.9
		for i in _sides[side].size():
			_place(_sides[side][i], Vector3(x, 0.0, -32.0 - i * 1.25), Vector3.BACK, "intro_walk")
	# El arbitro y sus asistentes salen primero
	for i in _refs.size():
		_place(_refs[i], Vector3([0.0, -0.9, 0.9][i], 0.0, -29.8 - (0.0 if i == 0 else 0.5)), Vector3.BACK, "intro_walk")
	_update_walkout(0.0)

func _update_walkout(delta: float) -> void:
	for actor: Node3D in mm.players + _refs:
		actor.position.z += WALK_SPEED * delta
		actor.visible = actor.position.z > TUNNEL_Z

func _line_x(side: int, i: int) -> float:
	var x := 2.0 + i * SPACING
	return -x if side == 0 else x

## Los dos equipos en fila mirando a la camara, arbitros al centro
func _setup_lineup() -> void:
	for side in 2:
		for i in _sides[side].size():
			_place(_sides[side][i], Vector3(_line_x(side, i), 0.0, LINE_Z), Vector3.BACK, "intro_stand")
	for i in _refs.size():
		_place(_refs[i], Vector3([0.0, -0.9, 0.9][i], 0.0, LINE_Z), Vector3.BACK, "intro_stand")

## La visita pasa dando la mano a la fila local: avanza un puesto, saluda, avanza...
func _update_handshake(t: float) -> void:
	const MOVE := 0.55
	const HOLD := 0.85
	var step := floorf(t / (MOVE + HOLD))
	var local := t - step * (MOVE + HOLD)
	var moving := local < MOVE
	var progress: float = step + (local / MOVE if moving else 1.0)
	var home: Array = _sides[0]
	var shaking := {}
	for i in _sides[1].size():
		var p: Player = _sides[1][i]
		# posicion en la fila local: 0 = junto al arbitro, 10 = el ultimo
		var slot: float = progress + 5.0 - i
		var pos := Vector3(_line_x(0, 0) - slot * SPACING, 0.0, LINE_Z + 0.95)
		var paired: bool = not moving and slot > -0.5 and slot < home.size() - 0.5
		if slot > home.size() - 0.5:
			pos.x -= 0.6
		_place(p, pos, Vector3.FORWARD if paired else Vector3.LEFT, "intro_handshake" if paired else ("intro_walk" if moving else "intro_stand"))
		if paired:
			shaking[int(roundf(slot))] = true
	for j in home.size():
		home[j]._play_anim("intro_handshake" if shaking.has(j) else "intro_stand", 0.15)

func _team_name(tid: int) -> String:
	return str(GameData.get_team(tid).get("team_name", "")).to_upper()

## El de mejor ataque de cada equipo
func _star_player(side: int) -> Player:
	var best: Player = _sides[side][0]
	for p: Player in _sides[side]:
		if int(p.stats.get("offense", 0)) + int(p.stats.get("technique", 0)) > int(best.stats.get("offense", 0)) + int(best.stats.get("technique", 0)):
			best = p
	return best

## Un retrato 3D de cada titular para las tarjetas de alineacion
func _build_portraits() -> void:
	for p: Player in mm.players:
		var vp := SubViewport.new()
		vp.size = Vector2i(230, 300)
		vp.own_world_3d = true
		vp.transparent_bg = true
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(vp)
		_viewports.append(vp)
		var cam := Camera3D.new()
		cam.fov = 24.0
		vp.add_child(cam)
		cam.look_at_from_position(Vector3(0.0, 1.38, -2.6), Vector3(0.0, 1.30, 0.0), Vector3.UP)
		if p._model_root != null:
			var model := p._model_root.duplicate() as Node3D
			vp.add_child(model)
			var ap := p._find_anim_player(model)
			if ap != null:
				ap.play("we3/intro_arms")
		_portraits[p] = vp.get_texture()
