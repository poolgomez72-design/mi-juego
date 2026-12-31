extends Node
## Reglamento del partido: portero con el balon en las manos, saques reglamentarios,
## fuera de juego, doble toque, pase atras, ventaja y ocasion manifiesta de gol.
## Lo crea MatchManager; los demas lo consultan con las funciones estaticas.

const WALL_DIST := 9.15
const GK_HOLD_LIMIT := 8.0        # portero con el balon en las manos -> corner
const RESTART_GRACE := 5.0        # espera tolerada antes de que el arbitro empiece a contar
const RESTART_COUNT := 5          # cuenta visible en saque de banda y de meta

static var current: Node = null

var mm: MatchManager

# Saque pendiente (el balon aun no esta en juego)
var restart_type: String = ""
var taker: Player = null
var spot: Vector3 = Vector3.ZERO
var _restart_time: float = 0.0

# Portero con el balon en las manos
var holder: Player = null
var _hold_time: float = 0.0
var _count_shown: int = 0
var _pending_cards: Array = []    # tarjetas guardadas mientras se aplica la ventaja

# Toques
var _offside_set: Array = []
var _deliberate_team: int = -1    # equipo cuyo ultimo toque fue un pase/despeje voluntario
var _double_touch: Player = null
var _no_goal_taker: Player = null
var _no_goal_type: String = ""

# Ventaja
var _adv_time: float = 0.0
var _adv_spot: Vector3 = Vector3.ZERO
var _adv_team: int = 0

func _init(match_manager: MatchManager) -> void:
	mm = match_manager
	process_physics_priority = 10   # despues de que los jugadores se hayan movido

func _enter_tree() -> void:
	current = self

func _exit_tree() -> void:
	if current == self:
		current = null

# ---------------------------------------------------------------- Consultas

static func is_dead_ball() -> bool:
	return current != null and current.restart_type != ""

## true mientras el balon no se ha sacado (saque pendiente o en manos del portero): el reloj no corre
static func is_clock_stopped() -> bool:
	return current != null and (current.restart_type != "" or current.holder != null)

static func is_taker(p: Player) -> bool:
	return is_dead_ball() and current.taker == p

static func is_holding(p: Player) -> bool:
	return current != null and p != null and current.holder == p and p.has_ball()

## Jugadores de la IA que deben quedarse quietos hasta que se saque
static func is_frozen(p: Player) -> bool:
	return is_dead_ball() and not (p.is_human and p.is_controlled)

## Altura del balon en las manos (0 = en los pies)
static func hand_height(p: Node) -> float:
	if current == null or not (p is Player):
		return 0.0
	if current.holder == p:
		return 1.15
	if current.restart_type == "throw_in" and current.taker == p:
		return 1.85
	return 0.0

static func in_own_area(p: Player) -> bool:
	var goal_x := -PitchBuilder.HALF_LEN if p.team_side == 0 else PitchBuilder.HALF_LEN
	return in_area(p.global_position, goal_x)

static func in_area(pos: Vector3, goal_x: float) -> bool:
	return absf(pos.x - goal_x) < 16.5 and absf(pos.z) < 20.16

# ---------------------------------------------------------------- Toques

func reset() -> void:
	restart_type = ""
	taker = null
	holder = null
	_hold_time = 0.0
	_count_shown = 0
	_pending_cards.clear()
	_offside_set.clear()
	_deliberate_team = -1
	_double_touch = null
	_no_goal_taker = null
	_adv_time = 0.0

## El balon deja de tener dueno por un golpeo
func on_kick(kicker: Player, deliberate: bool) -> void:
	holder = null
	if restart_type != "":
		if kicker == taker:
			_take_restart(kicker)
			return
		restart_type = ""
	_clear_after_touch(kicker)
	_deliberate_team = kicker.team_side if deliberate else -1
	# El rechace de un portero rival no anula el fuera de juego
	if not deliberate and kicker.role == Player.Role.GK and not _offside_set.is_empty() and _offside_set[0].team_side != kicker.team_side:
		return
	_offside_set = _offside_players(kicker)

## Un jugador pasa a controlar el balon
func on_gain(p: Player) -> void:
	if restart_type != "" and p != taker:
		restart_type = ""
	_clear_after_touch(p)
	_offside_set.clear()
	var hands := p.role == Player.Role.GK and in_own_area(p) and _deliberate_team != p.team_side
	var new_holder: Player = p if hands else null
	if new_holder != holder:
		_hold_time = 0.0
		_count_shown = 0
	holder = new_holder
	_deliberate_team = -1

func _clear_after_touch(p: Player) -> void:
	if _double_touch != null and p != _double_touch:
		_double_touch = null
	if _no_goal_taker != null and p != _no_goal_taker:
		_no_goal_taker = null

## Antes de que un jugador toque un balon suelto. Devuelve true si no puede jugarlo.
func blocks_touch(p: Player) -> bool:
	if p in _offside_set:
		_offside_set.clear()
		_whistle_offence("offside", p.global_position, 1 - p.team_side, p)
		return true
	if p == _double_touch:
		# El sacador no puede tocarlo dos veces seguidas (la IA simplemente lo deja)
		if p.is_human and p.is_controlled:
			_double_touch = null
			_whistle_offence("indirect", p.global_position, 1 - p.team_side, p)
		return true
	return false

func _offside_players(kicker: Player) -> Array:
	var out := []
	if mm._pk_active or MatchState.phase != MatchState.Phase.OPEN_PLAY:
		return out
	var dir := 1.0 if kicker.team_side == 0 else -1.0
	var rivals: Array[float] = []
	for p in mm.players:
		if p.team_side != kicker.team_side and not p.is_sent_off:
			rivals.append(p.global_position.x * dir)
	rivals.sort()
	if rivals.size() < 2:
		return out
	var line := maxf(rivals[rivals.size() - 2], maxf(mm.ball.global_position.x * dir, 0.0))
	for p in mm.players:
		if p != kicker and p.team_side == kicker.team_side and not p.is_sent_off and p.global_position.x * dir > line + 0.2:
			out.append(p)
	return out

## true si el gol no vale por venir directo de un saque
func disallow_goal(scoring_team: int) -> bool:
	if _no_goal_taker == null:
		return false
	var own_goal := scoring_team != _no_goal_taker.team_side
	return own_goal or _no_goal_type in ["throw_in", "offside", "indirect"]

func restart_after_disallowed(scoring_team: int) -> void:
	var team := _no_goal_taker.team_side
	_no_goal_taker = null
	var goal_x := PitchBuilder.HALF_LEN if scoring_team == 0 else -PitchBuilder.HALF_LEN
	var z := -1.0 if mm.ball.global_position.z < 0.0 else 1.0
	mm.ball.is_active_play = false
	if scoring_team == team:
		mm._on_out_of_bounds("goal_kick", Vector3(signf(goal_x) * 47.136, 0.0, z * 8.92), 1 - team)
	else:
		mm._on_out_of_bounds("corner", Vector3(goal_x - signf(goal_x) * 0.6, 0.0, z * (PitchBuilder.HALF_WID - 0.6)), 1 - team)

func _whistle_offence(kind: String, pos: Vector3, to_team: int, offender: Player) -> void:
	offender.action_lock_timer = 0.3
	mm.ball.vel = Vector3.ZERO
	mm._on_out_of_bounds(kind, Vector3(pos.x, 0.0, pos.z), to_team)

# ---------------------------------------------------------------- Faltas

## Falta con tarjeta ya decidida: aplica ventaja, penal o tiro libre
func foul(offender: Player, carrier: Player, severity: int) -> void:
	var def_goal_x := -PitchBuilder.HALF_LEN if offender.team_side == 0 else PitchBuilder.HALF_LEN
	var penalty := in_area(carrier.global_position, def_goal_x)
	# Ocasion manifiesta de gol: roja fuera del area, amarilla si es penal
	if _is_clear_chance(carrier, def_goal_x):
		severity = maxi(severity, 2 if penalty else 3)
	# Una segunda amarilla detiene el juego: no hay ventaja
	var second_yellow := severity == 2 and offender.yellow_cards >= 1
	var advantage := not penalty and severity < 3 and not second_yellow and carrier.has_ball() and carrier.global_position.x * signf(def_goal_x) > 0.0
	mm.add_stoppage(0.5 if penalty else 0.2)
	if mm._main_ref != null:
		mm._main_ref.go_to(carrier.global_position, 1.6)
	if severity >= 2:
		if advantage:
			_pending_cards.append([offender, severity])   # se muestra en la siguiente interrupcion
		else:
			_book(offender, severity)
	if penalty:
		var pen_x := def_goal_x - signf(def_goal_x) * 11.0
		mm._on_out_of_bounds("penalty", Vector3(pen_x, 0.0, 0.0), carrier.team_side)
	elif advantage:
		mm.hud.show_banner("¡VENTAJA! Siga el juego", 1.4)
		if mm._main_ref != null:
			mm._main_ref.trigger_signal("celebrate", 0.9)
		_adv_time = 2.0
		_adv_spot = carrier.global_position
		_adv_team = carrier.team_side
		carrier.action_lock_timer = 0.0
	else:
		mm._on_out_of_bounds("foul", carrier.global_position, carrier.team_side)

func _book(offender: Player, severity: int) -> void:
	if offender.is_sent_off:
		return
	offender._apply_foul_card(severity)
	mm.add_stoppage(0.5)
	if mm._main_ref != null:
		mm._main_ref.show_card(Color(0.95, 0.15, 0.12) if offender.is_sent_off else Color(1.0, 0.85, 0.1))

## Muestra las tarjetas pendientes al detenerse el juego
func apply_pending_cards() -> void:
	var cards := _pending_cards.duplicate()
	_pending_cards.clear()
	for c: Array in cards:
		_book(c[0], c[1])

## El jugador sustituido se lleva su amonestacion pendiente
func forget_pending_card(p: Player) -> void:
	_pending_cards = _pending_cards.filter(func(c: Array) -> bool: return c[0] != p)

func _is_clear_chance(carrier: Player, goal_x: float) -> bool:
	if not carrier.has_ball() or absf(carrier.global_position.x - goal_x) > 30.0 or absf(carrier.global_position.z) > 18.0:
		return false
	var mine := absf(carrier.global_position.x - goal_x)
	for p in mm.players:
		if p.team_side != carrier.team_side and p.role != Player.Role.GK and not p.is_sent_off:
			if absf(p.global_position.x - goal_x) < mine and absf(p.global_position.z - carrier.global_position.z) < 12.0:
				var tackling := p.tackle_timer > 0.0
				if not tackling:
					return false
	return true

## Barrida que se lleva al hombre sin tocar el balon
func check_slide_contact(p: Player) -> bool:
	if restart_type != "" or MatchState.phase != MatchState.Phase.OPEN_PLAY or p.role == Player.Role.GK:
		return false
	if p.has_ball() or mm.ball.last_touch_player == p:
		return false   # ya gano el balon
	var ball_d := Vector2(mm.ball.global_position.x - p.global_position.x, mm.ball.global_position.z - p.global_position.z).length()
	for o in mm.players:
		if o.team_side == p.team_side or o.is_sent_off:
			continue
		if o.global_position.distance_to(p.global_position) > 0.75:
			continue
		var has_it := o.has_ball()
		if not is_holding(o) and ball_d < 0.85:
			return false   # llego al balon: lo resuelve la disputa normal
		var sev := 1
		if is_holding(o):
			sev = 2
		elif has_it:
			sev = maxi(1, p._eval_we3_foul_severity(o))
		p.tackle_timer = 0.0
		p.action_lock_timer = 0.65
		p._play_anim("foul_react", 0.05)
		foul(p, o, sev)
		return true
	return false

# ---------------------------------------------------------------- Saques

func begin_restart(type: String, p: Player, pos: Vector3) -> void:
	restart_type = type
	taker = p
	spot = pos
	holder = null
	_restart_time = 0.0
	_count_shown = 0
	_offside_set.clear()
	_double_touch = null
	_no_goal_taker = null
	_adv_time = 0.0
	var goal_x := PitchBuilder.HALF_LEN if p.team_side == 0 else -PitchBuilder.HALF_LEN
	var look := Vector3(goal_x, 0.0, 0.0) - pos
	match type:
		"throw_in":
			look = Vector3(signf(goal_x) * 0.6, 0.0, -signf(pos.z))
		"corner":
			look = Vector3(goal_x - signf(goal_x) * 9.0, 0.0, 0.0) - pos
		"goal_kick", "kickoff":
			look = Vector3(signf(goal_x), 0.0, 0.0)
			if type == "kickoff":
				look = -look + Vector3(0.0, 0.0, 0.4)   # saque hacia atras
	p._face_direction(look.normalized(), 1.0)
	p.rotation.y = atan2(-look.x, -look.z)
	_place_players()
	_enforce()
	mm.ball.global_position = p.global_position + look.normalized() * 0.4
	mm.ball.global_position.y = hand_height(p) if type == "throw_in" else Ball.BALL_RADIUS

func _place_players() -> void:
	var atk := 1.0 if taker.team_side == 0 else -1.0
	if restart_type == "corner":
		var gx := PitchBuilder.HALF_LEN * atk
		var spots_a := [Vector2(7, -3), Vector2(9, 2.5), Vector2(11, -0.5), Vector2(15, 6)]
		var spots_d := [Vector2(2, -3.2), Vector2(5.5, -1.5), Vector2(6, 3), Vector2(9.5, -2.5), Vector2(11, 1.5)]
		_fill_box(taker.team_side, spots_a, gx, atk, [Player.Role.FW, Player.Role.MF, Player.Role.DF])
		_fill_box(1 - taker.team_side, spots_d, gx, atk, [Player.Role.DF, Player.Role.MF, Player.Role.FW])
	elif restart_type == "throw_in":
		var inward := -signf(spot.z)
		var offs := [Vector3(7.0 * atk, 0.0, 4.0 * inward), Vector3(-6.0 * atk, 0.0, 6.0 * inward)]
		var used: Array = [taker]
		for off: Vector3 in offs:
			var dest := spot + off
			dest.x = clampf(dest.x, -PitchBuilder.HALF_LEN + 2.0, PitchBuilder.HALF_LEN - 2.0)
			var best: Player = null
			for p in mm.players:
				if p.team_side == taker.team_side and p.role != Player.Role.GK and not p.is_sent_off and not (p in used):
					if best == null or p.global_position.distance_squared_to(dest) < best.global_position.distance_squared_to(dest):
						best = p
			if best != null:
				used.append(best)
				best.global_position = dest

func _fill_box(side: int, offsets: Array, goal_x: float, atk: float, order: Array) -> void:
	var pool: Array[Player] = []
	for role: int in order:
		for p in mm.players:
			if p.team_side == side and p.role == role and p != taker and not p.is_sent_off:
				pool.append(p)
	for i in range(mini(offsets.size(), pool.size())):
		var o: Vector2 = offsets[i]
		pool[i].global_position = Vector3(goal_x - atk * o.x, 0.0, o.y)
		pool[i].rotation.y = atan2(-(spot.x - pool[i].global_position.x), -(spot.z - pool[i].global_position.z))

## Distancias reglamentarias hasta que el balon se ponga en juego
func _enforce() -> void:
	var opp_goal_x := PitchBuilder.HALF_LEN if taker.team_side == 0 else -PitchBuilder.HALF_LEN
	var own_goal_x := -opp_goal_x
	for p in mm.players:
		if p == taker or p.is_sent_off:
			continue
		var rival := p.team_side != taker.team_side
		var pos := p.global_position
		match restart_type:
			"penalty":
				if rival and p.role == Player.Role.GK:
					pos = Vector3(opp_goal_x - signf(opp_goal_x) * 0.4, 0.0, clampf(pos.z, -3.2, 3.2))
				else:
					if in_area(pos, opp_goal_x):
						pos.x = opp_goal_x - signf(opp_goal_x) * 16.8
					pos = _keep_away(pos, spot, WALL_DIST)
			"goal_kick":
				if rival and in_area(pos, own_goal_x):
					pos.x = own_goal_x - signf(own_goal_x) * 16.8
			"throw_in":
				if rival:
					pos = _keep_away(pos, spot, 2.0)
			"kickoff":
				var side := -1.0 if p.team_side == 0 else 1.0
				if pos.x * side < 0.3:
					pos.x = 0.3 * side
				if rival:
					pos = _keep_away(pos, spot, WALL_DIST)
			_:
				if rival and p.role != Player.Role.GK:
					pos = _keep_away(pos, spot, WALL_DIST - 0.05)
		p.global_position = pos

func _keep_away(pos: Vector3, from: Vector3, dist: float) -> Vector3:
	var d := pos - from
	d.y = 0.0
	if d.length() >= dist:
		return pos
	var dir := d.normalized() if d.length() > 0.01 else Vector3(-signf(from.x + 0.1), 0.0, 0.0)
	var out := from + dir * (dist + 0.1)
	if absf(out.x) > PitchBuilder.HALF_LEN - 0.5 or absf(out.z) > PitchBuilder.HALF_WID - 0.5:
		out = from + (-from).normalized() * (dist + 0.1)
	return Vector3(out.x, 0.0, out.z)

## El sacador golpea el balon: ya esta en juego
func _take_restart(p: Player) -> void:
	var type := restart_type
	restart_type = ""
	_double_touch = p
	_no_goal_taker = p
	_no_goal_type = type
	_deliberate_team = p.team_side
	# No hay fuera de juego en saque de banda, de meta ni corner
	_offside_set = [] if type in ["throw_in", "goal_kick", "corner"] else _offside_players(p)
	if type == "throw_in":
		var v := mm.ball.vel
		var flat := Vector2(v.x, v.z).limit_length(12.0)
		mm.ball.vel = Vector3(flat.x, clampf(v.y, 0.0, 4.0) + 1.6, flat.y)
		mm.ball.state = Ball.BallState.AIRBORNE
		p._play_anim("throw_in", 0.04)

func _ai_take() -> void:
	var p := taker
	var goal_x := PitchBuilder.HALF_LEN if p.team_side == 0 else -PitchBuilder.HALF_LEN
	var dir_x := signf(goal_x)
	match restart_type:
		"throw_in":
			var mate := p._find_best_open_teammate(dir_x)
			if mate != null:
				p._kick_pass_to_target(mate, false, false)
			else:
				p._perform_pass(Vector3(0.0, 0.0, -signf(spot.z)), false, false)
		"goal_kick":
			p._perform_pass(Vector3(dir_x, 0.0, randf_range(-0.35, 0.35)).normalized(), false, true)
		"corner":
			var box := Vector3(goal_x - dir_x * 10.0, 0.0, 0.0)
			p._perform_pass((box - p.global_position).normalized(), false, true)
		"penalty":
			var aim := Vector3(goal_x, 0.0, randf_range(-2.6, 2.6))
			p._perform_shoot((aim - p.global_position).normalized(), 0.85, true)
		"foul":
			if p.global_position.distance_to(Vector3(goal_x, 0.0, 0.0)) < 28.0:
				var aim := Vector3(goal_x, 0.0, randf_range(-2.4, 2.4))
				p._perform_shoot((aim - p.global_position).normalized(), 0.78, true)
			else:
				_ai_short_pass(p, dir_x)
		"kickoff":
			_ai_short_pass(p, -dir_x)
		_:
			_ai_short_pass(p, dir_x)

func _ai_short_pass(p: Player, dir_x: float) -> void:
	var mate := p._find_best_open_teammate(dir_x)
	if mate != null:
		p._kick_pass_to_target(mate, false, false)
	else:
		p._perform_pass(Vector3(dir_x, 0.0, 0.0), false, false)

# ---------------------------------------------------------------- Bucle

func _physics_process(delta: float) -> void:
	if MatchState.phase != MatchState.Phase.OPEN_PLAY:
		return
	if restart_type != "":
		_process_restart(delta)
		return
	_process_holding(delta)
	_process_advantage(delta)

func _process_restart(delta: float) -> void:
	if taker == null or taker.is_sent_off or mm.ball.owner_player != taker:
		restart_type = ""
		return
	_enforce()
	if taker._pending_kick_timer > 0.0:
		return
	_restart_time += delta
	if not (taker.is_human and taker.is_controlled):
		if _restart_time >= (1.8 if restart_type == "penalty" else 1.2):
			_restart_time = 0.0
			_ai_take()
		return
	# Regla 2026/27: banda y meta demorados tienen cuenta de 5. No hay saque automatico.
	if restart_type in ["throw_in", "goal_kick"] and GameData.game_mode != "training":
		var left := RESTART_GRACE + RESTART_COUNT - _restart_time
		if left <= 0.0:
			_punish_delay()
		elif left <= RESTART_COUNT:
			_show_count("¡SACA YA!", ceili(left))

func _show_count(text: String, n: int) -> void:
	if n == _count_shown:
		return
	_count_shown = n
	mm.hud.show_banner("%s  %d" % [text, n], 1.1)

func _punish_delay() -> void:
	var type := restart_type
	var team := taker.team_side
	var at := spot
	restart_type = ""
	mm.ball.owner_player = null
	mm.ball.vel = Vector3.ZERO
	if type == "throw_in":
		mm._on_out_of_bounds("throw_in", at, 1 - team)
		mm.hud.show_banner("DEMORA: el saque de banda pasa al rival", 2.0)
	else:
		_corner_against(team, at)
		mm.hud.show_banner("DEMORA EN EL SAQUE DE META: córner", 2.0)

func _corner_against(team: int, pos: Vector3) -> void:
	var goal_x := -PitchBuilder.HALF_LEN if team == 0 else PitchBuilder.HALF_LEN
	var z := -1.0 if pos.z < 0.0 else 1.0
	mm._on_out_of_bounds("corner", Vector3(goal_x - signf(goal_x) * 0.6, 0.0, z * (PitchBuilder.HALF_WID - 0.6)), 1 - team)

func _process_holding(delta: float) -> void:
	if holder == null:
		return
	if not holder.has_ball():
		holder = null
		return
	# Regla de los 8 segundos
	if GameData.game_mode != "training" and not mm._pk_active:
		_hold_time += delta
		var left := GK_HOLD_LIMIT - _hold_time
		if left <= 0.0:
			var team := holder.team_side
			var at := holder.global_position
			holder = null
			mm.ball.owner_player = null
			mm.ball.vel = Vector3.ZERO
			_corner_against(team, at)
			mm.hud.show_banner("8 SEGUNDOS CON EL BALÓN: córner", 2.0)
			return
		if left <= 5.0:
			_show_count("PORTERO", ceili(left))
	# Con las manos no puede salir del area
	var goal_x := -PitchBuilder.HALF_LEN if holder.team_side == 0 else PitchBuilder.HALF_LEN
	var inward := -signf(goal_x)
	var depth := clampf((holder.global_position.x - goal_x) * inward, 0.3, 15.8)
	holder.global_position.x = goal_x + inward * depth
	holder.global_position.z = clampf(holder.global_position.z, -19.5, 19.5)
	# Los rivales no pueden estorbarle
	for p in mm.players:
		if p.team_side != holder.team_side and not p.is_sent_off:
			p.global_position = _keep_away(p.global_position, holder.global_position, 2.2)

func _process_advantage(delta: float) -> void:
	if _adv_time <= 0.0:
		return
	_adv_time -= delta
	var owner := mm.ball.owner_player as Player
	if owner != null and owner.team_side != _adv_team:
		_adv_time = 0.0
		mm._on_out_of_bounds("foul", _adv_spot, _adv_team)
