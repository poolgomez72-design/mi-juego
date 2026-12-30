extends RefCounted
## Controles estilo FIFA para el jugador controlado por una persona.
## Cada Player tiene uno; la IA sigue usando su propia logica.

const PASS_CHARGE_RATE := 1.7
const SHOT_CHARGE_RATE := 1.25
const BUFFER_TIME := 1.2
const DOUBLE_TAP_TIME := 0.30
const STAND_TACKLE_TIME := 0.26
const PASS_ACTIONS := ["pass_short", "pass_through", "pass_loft"]

## "Presion del segundo jugador" por equipo (se mantiene mientras se aprieta el boton)
const MatchRules := preload("res://scripts/match_rules.gd")

static var second_press: Array[bool] = [false, false]

var p: Player

var charge_kind: String = ""
var charge_mod: String = ""          # "", "finesse", "chip", "one_two", "lofted"
var buffered_power: float = 0.0
var buffered_mod: String = ""

var receive_timer: float = 0.0
var receive_point: Vector3 = Vector3.ZERO
var _receive_stick: Vector3 = Vector3.ZERO
var _receive_age: float = 0.0

var shielding: bool = false
var jockeying: bool = false
var evade_timer: float = 0.0
var _skill_timer: float = 0.0
var _skill_len: float = 0.0
var _skill_vel: Vector3 = Vector3.ZERO
var _skill_spin: bool = false
var _skill_cd: float = 0.0
var _rstick_was_out: bool = false
var _sprint_tap_timer: float = 0.0
var _stand_timer: float = 0.0
var _stand_done: bool = false

func _init(player: Player) -> void:
	p = player

# ---------------------------------------------------------------- Entrada

## Registra las acciones nuevas y el mando (distribucion FIFA) sin tocar project.godot.
static func ensure_actions() -> void:
	var keys := {
		"switch_player": [KEY_Q], "finesse": [KEY_E], "jockey": [KEY_F], "skill": [KEY_R],
		"p2_switch_player": [KEY_KP_9], "p2_finesse": [KEY_KP_MULTIPLY],
		"p2_jockey": [KEY_KP_SUBTRACT], "p2_skill": [KEY_KP_DIVIDE],
	}
	for act in keys:
		if not InputMap.has_action(act):
			InputMap.add_action(act)
		for kc in keys[act]:
			var ev := InputEventKey.new()
			ev.physical_keycode = kc
			if not InputMap.action_has_event(act, ev):
				InputMap.action_add_event(act, ev)

	var buttons := {
		"pass_short": JOY_BUTTON_A, "shoot": JOY_BUTTON_B, "pass_loft": JOY_BUTTON_X,
		"pass_through": JOY_BUTTON_Y, "switch_player": JOY_BUTTON_LEFT_SHOULDER,
		"finesse": JOY_BUTTON_RIGHT_SHOULDER,
	}
	var axes := {
		"move_left": [JOY_AXIS_LEFT_X, -1.0], "move_right": [JOY_AXIS_LEFT_X, 1.0],
		"move_up": [JOY_AXIS_LEFT_Y, -1.0], "move_down": [JOY_AXIS_LEFT_Y, 1.0],
		"sprint": [JOY_AXIS_TRIGGER_RIGHT, 1.0], "jockey": [JOY_AXIS_TRIGGER_LEFT, 1.0],
	}
	for device in [0, 1]:
		var prefix := "" if device == 0 else "p2_"
		# Quita el mapeo de mando anterior para que no haya botones duplicados
		for base in buttons.keys() + axes.keys():
			var act: String = prefix + base
			if not InputMap.has_action(act):
				InputMap.add_action(act)
			for old in InputMap.action_get_events(act):
				if (old is InputEventJoypadButton or old is InputEventJoypadMotion) and old.device == device:
					InputMap.action_erase_event(act, old)
		for base in buttons:
			var jb := InputEventJoypadButton.new()
			jb.device = device
			jb.button_index = buttons[base]
			InputMap.action_add_event(prefix + base, jb)
		for base in axes:
			var jm := InputEventJoypadMotion.new()
			jm.device = device
			jm.axis = axes[base][0]
			jm.axis_value = axes[base][1]
			InputMap.action_add_event(prefix + base, jm)
	var start := InputEventJoypadButton.new()
	start.device = -1
	start.button_index = JOY_BUTTON_START
	if InputMap.has_action("pause") and not InputMap.action_has_event("pause", start):
		InputMap.action_add_event("pause", start)

func _held(a: String) -> bool:
	return Input.is_action_pressed(p._act(a))

func _pressed(a: String) -> bool:
	return Input.is_action_just_pressed(p._act(a))

func _stick() -> Vector3:
	var v := Vector2(
		Input.get_action_strength(p._act("move_right")) - Input.get_action_strength(p._act("move_left")),
		Input.get_action_strength(p._act("move_down")) - Input.get_action_strength(p._act("move_up")))
	if v.length() > 1.0:
		v = v.normalized()
	return Vector3(v.x, 0.0, v.y)

func _forward() -> Vector3:
	var f := -p.global_transform.basis.z
	f.y = 0.0
	return f.normalized() if f.length_squared() > 0.001 else Vector3.RIGHT

func _atk() -> float:
	return 1.0 if p.team_side == 0 else -1.0

# ---------------------------------------------------------------- Estado

func reset() -> void:
	_cancel_charge()
	p._one_touch_action = ""
	p._one_touch_timer = 0.0
	receive_timer = 0.0
	shielding = false
	jockeying = false
	evade_timer = 0.0
	_skill_timer = 0.0
	_skill_cd = 0.0
	_stand_timer = 0.0
	second_press[p.team_side] = false
	if p._model_root != null:
		p._model_root.rotation.y = PI

func tick_timers(delta: float) -> void:
	evade_timer = maxf(0.0, evade_timer - delta)
	_skill_cd = maxf(0.0, _skill_cd - delta)
	_sprint_tap_timer = maxf(0.0, _sprint_tap_timer - delta)
	if receive_timer > 0.0:
		receive_timer = maxf(0.0, receive_timer - delta)
		_receive_age += delta
		var b := p._ball
		if b.owner_player != null or b.last_touch_team != p.team_side:
			receive_timer = 0.0

func _cancel_charge() -> void:
	charge_kind = ""
	charge_mod = ""
	p.is_charging_shot = false
	p.shot_charge = 0.0

## El companero que va a recibir el pase
func expect_pass(point: Vector3) -> void:
	receive_timer = 2.8
	receive_point = point
	_receive_age = 0.0
	_receive_stick = _stick() if p.is_human else Vector3.ZERO

func _is_receiving() -> bool:
	var b := p._ball
	if b.owner_player != null or b.last_touch_team != p.team_side:
		return false
	return receive_timer > 0.0 or p.global_position.distance_to(b.global_position) < 9.0

# ---------------------------------------------------------------- Bucle principal

func process(delta: float) -> void:
	if p.role == Player.Role.GK and p._gk_dive_t >= 0.0:
		p._process_ai(delta)  # termina la estirada ya iniciada
		return
	if _skill_timer > 0.0:
		_process_skill(delta)
		return

	if MatchRules.is_taker(p):
		_process_restart_taker(delta)
		return

	var move_dir := _stick()
	var b := p._ball
	var mine := p.has_ball()
	var carrier: Player = b.owner_player as Player if b.owner_player is Player else null
	var opp_has := carrier != null and carrier.team_side != p.team_side
	var receiving := _is_receiving()

	shielding = mine and _held("jockey")
	jockeying = not mine and not receiving and _held("jockey")
	second_press[p.team_side] = not mine and opp_has and _held("finesse")
	MatchState.gk_rush[p.team_side] = not mine and not receiving and (b.owner_player == null or opp_has) and _held("pass_through")

	_process_movement(move_dir, opp_has, receiving, carrier, delta)

	if _stand_timer > 0.0:
		_process_stand_tackle(delta)
	elif mine or receiving:
		_process_attack(move_dir, delta)
	else:
		_cancel_charge()
		_process_defence(move_dir, carrier)

## En un saque no se puede conducir: se apunta con el stick y se pasa o patea
func _process_restart_taker(delta: float) -> void:
	var type: String = MatchRules.current.restart_type
	var dir := _stick()
	p.vel = Vector3.ZERO
	p._step_motion(Vector3.ZERO, 0.0, false, delta)
	p.vel = Vector3.ZERO
	if dir.length() > 0.2:
		p._face_direction(dir, delta)
	if p._pending_kick_timer > 0.0:
		return
	p._play_anim("idle")
	if charge_kind == "":
		var allowed: Array = PASS_ACTIONS if type in ["throw_in", "kickoff"] else (["shoot"] if type == "penalty" else ["shoot"] + PASS_ACTIONS)
		for kind: String in allowed:
			if _pressed(kind):
				charge_kind = kind
				charge_mod = _modifier_for(kind)
				p.shot_charge = 0.0
				break
		if charge_kind == "":
			return
	p.is_charging_shot = true
	p.shot_charge = minf(1.0, p.shot_charge + (SHOT_CHARGE_RATE if charge_kind == "shoot" else PASS_CHARGE_RATE) * delta)
	if _held(charge_kind):
		return
	var kind := charge_kind
	var mod := charge_mod
	var power := p.shot_charge
	_cancel_charge()
	p.action_lock_timer = 0.0
	execute(kind, "" if mod == "one_two" else mod, dir, power)

func _process_movement(move_dir: Vector3, opp_has: bool, receiving: bool, carrier: Player, delta: float) -> void:
	var has := p.has_ball()
	var sprinting := _held("sprint") and p.stamina > 5.0 and not shielding
	var dir := move_dir
	var face := Vector3.ZERO

	# Ayuda de recepcion: el jugador va al encuentro del pase mientras no se cambie el stick
	if receiving and receive_timer > 0.0 and not has:
		var new_input := move_dir.length() > 0.2 and (_receive_stick.length() < 0.2 or move_dir.normalized().dot(_receive_stick.normalized()) < 0.6)
		if not new_input:
			var to_b := _intercept_point() - p.global_position
			to_b.y = 0.0
			if to_b.length() > 0.25:
				dir = to_b.normalized()
				sprinting = sprinting or to_b.length() > 4.0

	# Contencion: mantener pase (A) sin el balon sigue al rival entre el y el arco
	var containing := not has and not receiving and _held("pass_short") and not MatchRules.is_holding(carrier)
	if containing:
		var goal := Vector3(-_atk() * PitchBuilder.HALF_LEN, 0.0, 0.0)
		var spot := p._ball.predict_landing_point(18)
		if opp_has:
			spot = carrier.global_position + carrier.vel * 0.18 + (goal - carrier.global_position).normalized() * 1.5
		var to_s := spot - p.global_position
		to_s.y = 0.0
		dir = to_s.normalized() if to_s.length() > 0.35 else Vector3.ZERO
		sprinting = sprinting or to_s.length() > 6.0

	sprinting = sprinting and dir.length() > 0.1

	if has and _pressed("sprint") and p.action_lock_timer <= 0.0 and p._pending_kick_timer <= 0.0:
		if _sprint_tap_timer > 0.0 and p.stamina > 10.0:
			_knock_on(move_dir)
			_sprint_tap_timer = 0.0
		else:
			_sprint_tap_timer = DOUBLE_TAP_TIME

	if sprinting:
		p.stamina = maxf(0.0, p.stamina - 12.0 * p._stam_drain * delta)
	else:
		p.stamina = minf(100.0, p.stamina + 10.0 * delta)

	var spd := p._walk_speed
	if sprinting:
		spd = p._sprint_speed * (0.93 if has else 1.0)
	elif has:
		spd = p._dribble_speed
	if shielding:
		spd = p._walk_speed * 0.45
		face = _away_from_nearest()
	elif jockeying:
		spd = p._walk_speed * (0.95 if _held("sprint") else 0.72)
		sprinting = false
		face = p._ball.global_position - p.global_position
	elif containing and opp_has and p.global_position.distance_to(carrier.global_position) < 4.0:
		face = carrier.global_position - p.global_position
	spd *= p._fat_spd()
	if p.action_lock_timer > 0.0:
		spd *= 0.35

	p._step_motion(dir, spd, sprinting, delta)
	if face.length_squared() > 0.01:
		p._face_direction(face, delta)

func _away_from_nearest() -> Vector3:
	var opp := p._find_nearest_opponent(p.global_position)
	if opp == null or opp.global_position.distance_to(p.global_position) > 4.0:
		return Vector3.ZERO
	return p.global_position - opp.global_position

func _intercept_point() -> Vector3:
	var b := p._ball
	var reach := maxf(p._sprint_speed, 4.5)
	for n in range(3, 61, 3):
		var pos := b.position_after(n)
		var d := Vector2(pos.x - p.global_position.x, pos.z - p.global_position.z).length()
		if pos.y < 1.9 and d <= reach * float(n) / 30.0 + 0.5:
			return pos
	return receive_point

# ---------------------------------------------------------------- Ataque

func _process_attack(move_dir: Vector3, delta: float) -> void:
	if p._pending_kick_timer > 0.0:
		return

	if charge_kind == "":
		for kind in ["shoot"] + PASS_ACTIONS:
			if _pressed(kind):
				charge_kind = kind
				charge_mod = _modifier_for(kind)
				p.shot_charge = 0.0
				p._one_touch_action = ""
				break
		if charge_kind == "" and p.has_ball() and p.action_lock_timer <= 0.0:
			_check_skill(move_dir)
		if charge_kind == "":
			return

	p.is_charging_shot = true
	var rate := SHOT_CHARGE_RATE if charge_kind == "shoot" else PASS_CHARGE_RATE
	p.shot_charge = minf(1.0, p.shot_charge + rate * delta)

	# Amague: otro boton de pase mientras se carga el tiro lo cancela
	if charge_kind == "shoot" and _pressed("pass_short"):
		_cancel_charge()
		evade_timer = 0.35
		p.action_lock_timer = 0.18
		p._play_anim("turn_brake", 0.04)
		return

	if _held(charge_kind):
		return
	var kind := charge_kind
	var mod := charge_mod
	var power := p.shot_charge
	_cancel_charge()
	if p.has_ball() and p.action_lock_timer <= 0.0:
		execute(kind, mod, move_dir, power)
	else:
		# Primer toque: queda guardado hasta que llegue el balon
		p._one_touch_action = kind
		p._one_touch_timer = BUFFER_TIME
		buffered_mod = mod
		buffered_power = power

func _modifier_for(kind: String) -> String:
	if kind == "shoot":
		if _held("switch_player"):
			return "chip"
		if _held("finesse"):
			return "finesse"
	elif kind == "pass_short" and _held("switch_player"):
		return "one_two"
	elif kind == "pass_through" and _held("switch_player"):
		return "lofted"
	return ""

## Llamado al controlar el balon: ejecuta lo que se pidio antes de recibirlo
func on_ball_received() -> void:
	receive_timer = 0.0
	if p._one_touch_timer > 0.0 and p._one_touch_action != "":
		var kind := p._one_touch_action
		p._one_touch_action = ""
		p._one_touch_timer = 0.0
		var aim := _stick()
		execute(kind, buffered_mod, aim if aim.length() > 0.2 else _forward(), buffered_power)

func execute(kind: String, mod: String, aim: Vector3, power: float) -> void:
	var dir := aim if aim.length() > 0.2 else _forward()
	dir.y = 0.0
	dir = dir.normalized()
	if kind == "shoot":
		_shoot(aim, clampf(power, 0.2, 1.0), mod)
	else:
		_pass(kind, mod, dir, clampf(power, 0.0, 1.0))

## Elige al companero segun la direccion del stick y la potencia
func _pick_target(dir: Vector3, power: float, through: bool) -> Player:
	var wanted := lerpf(7.0, 36.0, power)
	var best: Player = null
	var best_score := -INF
	for m: Player in p._all_players:
		if m == p or m.team_side != p.team_side or m.is_sent_off:
			continue
		var to_m := m.global_position - p.global_position
		to_m.y = 0.0
		var d := to_m.length()
		if d < 2.0 or d > 48.0:
			continue
		var align := dir.dot(to_m / d)
		if align < 0.55:
			continue
		var score := align * 6.0 - absf(d - wanted) / 12.0
		if p._is_pass_lane_clear(p.global_position, m.global_position):
			score += 0.6
		if m.role == Player.Role.GK:
			score -= 1.5
		if through and (m.global_position.x - p.global_position.x) * _atk() > 2.0:
			score += 0.8
		if score > best_score:
			best_score = score
			best = m
	return best

func _pass(kind: String, mod: String, dir: Vector3, power: float) -> void:
	var through := kind == "pass_through"
	var loft := kind == "pass_loft" or mod == "lofted"
	var from := p.global_position
	var goal_x := _atk() * PitchBuilder.HALF_LEN
	var is_cross := kind == "pass_loft" and from.x * _atk() > 28.0 and absf(from.z) > 13.0
	var target := _find_cross_target() if is_cross else _pick_target(dir, power, through)

	var dest := from + dir * lerpf(8.0, 34.0, power)
	if target != null:
		dest = target.global_position + target.vel * 0.3
		if through:
			# Al hueco: por delante de la carrera del delantero
			var run := Vector3(_atk(), 0.0, 0.0) * 0.7 + target.vel.normalized() * 0.3 + dir * 0.3
			run.y = 0.0
			dest = target.global_position + run.normalized() * lerpf(4.0, 12.0, power)
	elif is_cross:
		dest = Vector3(goal_x - _atk() * 10.0, 0.0, -signf(from.z) * 2.0)
	dest.x = clampf(dest.x, -PitchBuilder.HALF_LEN + 1.5, PitchBuilder.HALF_LEN - 1.5)
	dest.z = clampf(dest.z, -PitchBuilder.HALF_WID + 1.5, PitchBuilder.HALF_WID - 1.5)

	var to_d := dest - from
	to_d.y = 0.0
	var dist := maxf(1.0, to_d.length())
	var kick_dir := p._apply_tech_error(to_d / dist, 0.5 + 0.5 * power)
	var vel: Vector3
	if loft:
		vel = p._lob_velocity(kick_dir, dist)
		vel.x *= 1.08
		vel.z *= 1.08
	else:
		var arrive := 5.5 if through else lerpf(6.0, 9.0, power)      # pases firmes, como en FIFA
		vel = kick_dir * p._solve_pass_speed(dist, arrive)

	var offside := target != null and p._is_player_offside(target)
	p._face_direction(kick_dir, 1.0)
	p._ball.kick(vel, p, p.team_side)
	if offside:
		p._ball.offside_target = target
		p._ball.offside_defending_team = 1 - p.team_side
	MatchState.passes_completed[p.team_side] += 1
	p.action_lock_timer = 0.22
	p._play_pass_anim(through, loft, dist, kick_dir)
	if mod == "one_two":
		p._one_two_run_timer = 1.8
	if target != null:
		target.fifa.expect_pass(dest)
		p.pass_played.emit(p, target)

func _find_cross_target() -> Player:
	var goal := Vector3(_atk() * PitchBuilder.HALF_LEN, 0.0, 0.0)
	var best: Player = null
	var best_score := -INF
	for m: Player in p._all_players:
		if m == p or m.team_side != p.team_side or m.is_sent_off or m.role == Player.Role.GK:
			continue
		var d := m.global_position.distance_to(goal)
		if d > 22.0:
			continue
		var opp := p._find_nearest_opponent(m.global_position)
		var space := opp.global_position.distance_to(m.global_position) if opp != null else 8.0
		var score := minf(space, 6.0) - d * 0.2 + float(m.stats.get("header_jump", 6)) * 0.3
		if score > best_score:
			best_score = score
			best = m
	return best

## El stick elige el palo; la potencia, la altura y la velocidad
func _shoot(aim: Vector3, power: float, mod: String) -> void:
	var b := p._ball
	# Se apunta desde donde estara el balon al golpearlo (el jugador sigue corriendo)
	var from := Vector3(b.global_position.x, 0.0, b.global_position.z) + p.vel * 0.12
	var goal_x := _atk() * PitchBuilder.HALF_LEN
	var corner := PitchBuilder.GOAL_HALF_W - 0.85
	var aim_z := -signf(from.z) * corner * 0.55
	if absf(aim.z) > 0.25:
		aim_z = clampf(aim.z * 1.3, -1.0, 1.0) * corner
	var to_t := Vector3(goal_x, 0.0, aim_z) - from
	to_t.y = 0.0
	var dist := maxf(2.0, to_t.length())
	var dir := to_t / dist
	var right_of := p.global_transform.basis.x.dot(b.global_position - from)
	var weak := right_of < -0.05
	var wf := (16.0 / 17.0) if weak else 1.0
	var spd := lerpf(12.5, 20.0, power) * p._kick_mul * wf
	var height := lerpf(0.35, 1.9, power)
	if power > 0.9:
		height += (power - 0.9) * 16.0   # pasado de potencia: se va por arriba
	var err := 0.5 + power * 1.1
	var spin := 0.0

	if mod == "chip":
		spd = minf(dist / maxf(0.85, dist / 11.0) * 1.08, spd)
		height = 1.5
	elif mod == "finesse":
		spd *= 0.82
		height = lerpf(0.5, 1.7, power)
		err *= 0.45

	var t := dist / maxf(1.0, spd * 0.92)
	if mod == "chip":
		t = maxf(0.85, dist / 11.0)
	var vy := clampf((height - b.global_position.y + 0.5 * Ball.GRAVITY * t * t) / t, 0.6, 11.0)

	if mod == "finesse":
		# Sale abierto y se cierra hacia el palo
		var side := signf(aim_z) if absf(aim_z) > 0.1 else 1.0
		var outward := signf(dir.rotated(Vector3.UP, 0.05).z - dir.z) * side
		spin = outward * 2.2
		var turns := (t * 30.0) / 5.0
		dir = dir.rotated(Vector3.UP, outward * deg_to_rad(1.40625) * turns * 0.5)
	dir = p._apply_tech_error(dir, err * (1.3 if weak else 1.0))

	MatchState.shot_attempts[p.team_side] += 1
	p._update_mirror_foot()
	p._face_direction(dir, 1.0)
	p._pending_kick_vel = dir * spd + Vector3(0.0, vy, 0.0)
	p._pending_kick_spin = spin
	p._pending_is_shot = true
	p._pending_kick_timer = 0.14
	p.action_lock_timer = 0.34
	var h := b.global_position.y
	p._play_anim("header" if h > 1.35 else ("volley" if h > 0.75 else "shoot"), 0.05)
	SoundFX.play_commentary("shot", p.player_name)

func _knock_on(move_dir: Vector3) -> void:
	var dir := move_dir.normalized() if move_dir.length() > 0.1 else _forward()
	_cancel_charge()
	p._ball.kick(dir * 8.0, p, p.team_side)
	p.stamina = maxf(0.0, p.stamina - 5.0)

# ---------------------------------------------------------------- Regates

func _check_skill(move_dir: Vector3) -> void:
	var trigger := _pressed("skill")
	var dir := move_dir
	# Stick derecho (como en FIFA)
	var dev := p.human_slot - 1
	var rs := Vector2(Input.get_joy_axis(dev, JOY_AXIS_RIGHT_X), Input.get_joy_axis(dev, JOY_AXIS_RIGHT_Y))
	var out := rs.length() > 0.65
	if out and not _rstick_was_out:
		trigger = true
		dir = Vector3(rs.x, 0.0, rs.y)
	_rstick_was_out = out
	if not trigger or _skill_cd > 0.0 or p.stamina < 8.0:
		return

	var fwd := _forward()
	var tech := float(p.stats.get("technique", 6))
	_skill_spin = false
	_skill_len = 0.30
	if dir.length() < 0.2:
		# Ruleta
		_skill_spin = true
		_skill_len = 0.45
		_skill_vel = fwd * 3.6
		p._play_anim("dribble", 0.05)
	else:
		var d := dir.normalized()
		var along := d.dot(fwd)
		if along < -0.5:
			# Arrastre hacia atras y giro
			_skill_vel = d * 3.8
			p._face_direction(d, 1.0)
		elif along > 0.8:
			# Explosion hacia delante
			_skill_vel = d * (p._sprint_speed * 1.15)
		else:
			# Recorte lateral
			_skill_vel = (d * 0.85 + fwd * 0.35).normalized() * 6.4
			p._face_direction(d, 1.0)
		p._play_anim("turn_brake", 0.04)
	_skill_timer = _skill_len
	_skill_cd = 0.9
	evade_timer = 0.22 + tech * 0.03
	p.stamina = maxf(0.0, p.stamina - 4.0)

func _process_skill(delta: float) -> void:
	_skill_timer = maxf(0.0, _skill_timer - delta)
	p.vel = _skill_vel
	if p._model_root != null:
		p._model_root.rotation.y = PI + (TAU * (1.0 - _skill_timer / _skill_len) if _skill_spin else 0.0)
	if _skill_timer <= 0.0 and p._model_root != null:
		p._model_root.rotation.y = PI

# ---------------------------------------------------------------- Defensa

func _process_defence(move_dir: Vector3, carrier: Player) -> void:
	if p.action_lock_timer > 0.0:
		return
	var b := p._ball
	if p.role == Player.Role.GK:
		if _pressed("shoot") or _pressed("pass_loft"):
			var aim := p.global_position + move_dir * 2.6
			aim.y = 1.0
			p._gk_start_dive(aim)
		return
	# Balon suelto y cercano: dejar pedido el remate o pase de primera
	if b.owner_player == null and p.global_position.distance_to(b.global_position) < 3.2:
		for kind in ["shoot", "pass_through"]:
			if _pressed(kind):
				p._one_touch_action = kind
				p._one_touch_timer = 0.45
				buffered_power = 0.6
				buffered_mod = ""
				return
	if _pressed("pass_loft"):
		p._perform_slide_tackle(move_dir)
	elif _pressed("shoot"):
		_start_stand_tackle(move_dir, carrier)

func _start_stand_tackle(move_dir: Vector3, carrier: Player) -> void:
	var dir := move_dir if move_dir.length() > 0.1 else _forward()
	if carrier != null and p.global_position.distance_to(p._ball.global_position) < 3.0:
		dir = p._ball.global_position - p.global_position
	dir.y = 0.0
	dir = dir.normalized()
	p._face_direction(dir, 1.0)
	p.vel = dir * 6.2
	p.action_lock_timer = STAND_TACKLE_TIME
	_stand_timer = STAND_TACKLE_TIME
	_stand_done = false
	p._play_anim("trap", 0.04)

func _process_stand_tackle(delta: float) -> void:
	_stand_timer = maxf(0.0, _stand_timer - delta)
	var b := p._ball
	var carrier: Player = b.owner_player as Player if b.owner_player is Player else null
	var d := Vector2(b.global_position.x - p.global_position.x, b.global_position.z - p.global_position.z).length()
	if not _stand_done and carrier != null and carrier.team_side != p.team_side and d < 1.25 and not MatchRules.is_holding(carrier) and not MatchRules.is_dead_ball():
		_stand_done = true
		var from_behind := carrier.fifa._forward().dot((p.global_position - carrier.global_position).normalized()) < -0.6
		var chance := 0.72 * clampf((0.7 + 0.06 * float(p.stats["defense"])) / (0.7 + 0.06 * float(carrier.stats["technique"])), 0.7, 1.35)
		if carrier.fifa.shielding:
			chance *= 0.45
		if carrier.fifa.evade_timer > 0.0:
			chance = 0.0
		if from_behind:
			chance *= 0.4
		if randf() < chance:
			carrier.action_lock_timer = 0.45
			b.set_owner_player(p, p.team_side)
			MatchState.last_touch_team = p.team_side
			MatchState.last_touch_player_name = p.player_name
			_stand_timer = 0.0
			p.action_lock_timer = 0.12
		elif from_behind and randf() < 0.45:
			_stand_timer = 0.0
			p.action_lock_timer = 0.6
			p._call_foul(carrier, 1)
	if _stand_timer <= 0.0 and not p.has_ball() and MatchState.phase == MatchState.Phase.OPEN_PLAY:
		p.action_lock_timer = maxf(p.action_lock_timer, 0.28 if not _stand_done else 0.4)  # recuperacion
