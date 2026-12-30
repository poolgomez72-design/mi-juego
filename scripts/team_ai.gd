extends RefCounted
## Cerebro de equipo: reparte los papeles de los jugadores sin balon (quien presiona,
## quien cubre, quien marca, quien se ofrece y quien pica al espacio), como en FIFA.
## Se calcula una vez por equipo cada pocos cuadros; player.gd solo pregunta su orden.

const FifaControls := preload("res://scripts/fifa_controls.gd")
const THINK_FRAMES := 6          # 10 veces por segundo
const SUPPORT_ANGLES := [0.0, 0.7, -0.7, 1.35, -1.35, 2.1, -2.1]

static var _teams := {}          # id de equipo -> {frame, ball, orders, chaser}

## Orden para el jugador: {"pos": Vector3, "sprint": bool}. Vacio = usar su puesto.
static func order_for(p: Player) -> Dictionary:
	var st: Dictionary = _teams.get(p.team_side, {})
	var now := Engine.get_physics_frames()
	var ball_id := p._ball.get_instance_id()
	var owner_id: int = p._ball.owner_player.get_instance_id() if p._ball.owner_player != null else 0
	if st.is_empty() or st.ball != ball_id or st.owner != owner_id or now - int(st.frame) >= THINK_FRAMES:
		var prev: int = st.chaser if not st.is_empty() and st.ball == ball_id else 0
		st = {"frame": now, "ball": ball_id, "owner": owner_id, "orders": {}, "chaser": prev}
		_think(p, st)
		_teams[p.team_side] = st
	return st.orders.get(p.get_instance_id(), {})

static func is_chaser(p: Player) -> bool:
	order_for(p)
	return _teams[p.team_side].chaser == p.get_instance_id()

static func _think(me: Player, st: Dictionary) -> void:
	var side := me.team_side
	var ball := me._ball
	var dir := 1.0 if side == 0 else -1.0
	var mates: Array[Player] = []     # de campo, disponibles, manejados por la IA
	var rivals: Array[Player] = []
	var human: Player = null
	for q in me._all_players:
		if q.is_sent_off:
			continue
		if q.team_side != side:
			rivals.append(q)
		elif q.is_human and q.is_controlled:
			human = q
		elif q.role != Player.Role.GK:
			mates.append(q)
	var carrier := ball.owner_player as Player
	if carrier == null:
		_loose_ball(st, ball, mates, rivals, human, dir)
	elif carrier.team_side == side:
		_attack(st, ball, carrier, mates, rivals, dir)
	else:
		_defend(st, carrier, mates, rivals, human, dir)

# ---------- Balon suelto: va el que llega primero ----------

## Recorrido previsto del balon, una muestra cada 0,1 s durante 3 s.
static func _ball_path(ball: Ball) -> Array[Vector3]:
	var path: Array[Vector3] = []
	for n in range(3, 91, 3):
		path.append(ball.position_after(n))
	return path

## Primer punto del recorrido al que el jugador llega a tiempo: [segundos, punto].
static func _reach(q: Player, path: Array[Vector3]) -> Array:
	var speed := maxf(q._sprint_speed, 4.5) * 0.92
	for i in range(path.size()):
		var t := (i + 1) * 0.1
		var pos := path[i]
		var d := Vector2(pos.x - q.global_position.x, pos.z - q.global_position.z).length()
		if pos.y < 1.9 and d <= speed * t + 0.6:
			return [t, pos]
	var last := path[path.size() - 1]
	return [3.0 + q.global_position.distance_to(last) / speed, last]

static func _loose_ball(st: Dictionary, ball: Ball, mates: Array[Player], rivals: Array[Player], human: Player, dir: float) -> void:
	var path := _ball_path(ball)
	var best: Player = null
	var best_t := INF
	var best_pos := Vector3.ZERO
	for q in mates:
		if q.tackle_timer > 0.0 or q.action_lock_timer > 0.25:
			continue
		var r := _reach(q, path)
		var t: float = r[0]
		if q.fifa.receive_timer > 0.0:
			t -= 0.6                       # el destinatario del pase tiene preferencia
		if q.get_instance_id() == st.chaser:
			t -= 0.2                       # evita que se turnen a cada instante
		if t < best_t:
			best = q
			best_t = t
			best_pos = r[1]
	# Si el jugador que manejas llega antes, la IA no se le cruza
	if best != null and human != null and float(_reach(human, path)[0]) <= best_t + 0.25:
		best = null

	# Mientras el balon viaja, los demas siguen jugando: atacan o defienden segun quien lo toco
	var others: Array[Player] = mates.duplicate()
	others.erase(best)
	if ball.last_touch_team == (0 if dir > 0.0 else 1):
		var ref: Player = best if best != null else _take_closest(others.duplicate(), ball.global_position, 0)
		if ref != null:
			_attack(st, ball, ref, others, rivals, dir)
	else:
		var ref: Player = _take_closest(rivals.duplicate(), ball.global_position, 0)
		if ref != null:
			_defend(st, ref, others, rivals, human, dir)

	st.chaser = 0
	if best != null:
		st.chaser = best.get_instance_id()
		st.orders[st.chaser] = {"pos": best_pos, "sprint": true}

# ---------- Defensa: presion, cobertura y marcas ----------

static func _defend(st: Dictionary, carrier: Player, mates: Array[Player], rivals: Array[Player], human: Player, dir: float) -> void:
	var own_goal := Vector3(-dir * PitchBuilder.HALF_LEN, 0.0, 0.0)
	var cpos := carrier.global_position
	var to_goal := (own_goal - cpos).normalized()
	var free: Array[Player] = mates.duplicate()
	var side := 0 if dir > 0.0 else 1
	var trap := GameData.home_offside_trap if side == 0 else GameData.away_offside_trap

	# 1) El mas cercano (mejor si ya esta entre el balon y el arco) sale a presionar
	var first := _take_closest(free, cpos + to_goal * 2.0, st.chaser)
	var human_on_ball := human != null and human.global_position.distance_to(cpos) < 6.0
	if first != null:
		var danger := cpos.distance_to(own_goal) < 32.0
		# Como en FIFA: aguanta a distancia y solo por momentos mete el pie
		var commit := danger or int(Engine.get_physics_frames() / 75) % 3 == 0
		var pos := cpos + to_goal * (0.4 if commit else 2.0)
		if first.global_position.distance_to(cpos) > 5.0:
			pos = cpos + carrier.vel * 0.45 + to_goal * 1.5      # le corta el camino
		# Tu equipo solo se lanza en zona de peligro o si pides segunda presion
		if human != null and not danger and not FifaControls.second_press[side]:
			pos = cpos + to_goal * 3.0
		if human_on_ball and not FifaControls.second_press[side]:
			pos = cpos + to_goal * 5.0
		st.chaser = first.get_instance_id()
		st.orders[st.chaser] = {"pos": pos, "sprint": first.global_position.distance_to(pos) > 2.0}
	# 2) Cobertura detras del que presiona
	var cover := _take_closest(free, cpos + to_goal * 7.0, 0)
	if cover != null:
		var pos := cpos + to_goal * 7.0
		st.orders[cover.get_instance_id()] = {"pos": pos, "sprint": cover.global_position.distance_to(pos) > 5.0}

	# 3) Bloque: cada uno en su puesto, basculando hacia el balon
	var shape := {}
	for q in free:
		var ratio := 0.50 if q.role == Player.Role.DF else 0.55
		var t := q.home_anchor
		t.x = lerpf(q.home_anchor.x, cpos.x - dir * 10.0, ratio)
		if q.role == Player.Role.DF:
			if trap:
				t.x += dir * 5.5
			# La linea de cuatro nunca queda por delante del balon
			t.x = minf(t.x * dir, cpos.x * dir - 5.0) * dir
		t.x = clampf(t.x, -PitchBuilder.HALF_LEN + 7.0, PitchBuilder.HALF_LEN - 7.0)
		t.z = lerpf(q.home_anchor.z, cpos.z, 0.35) * 0.9
		shape[q] = t

	# 4) Marcas: los rivales mas peligrosos primero
	var threats: Array[Player] = []
	for r in rivals:
		if r != carrier and r.role != Player.Role.GK and r.global_position.x * dir < 12.0:
			threats.append(r)
	threats.sort_custom(func(a: Player, b: Player): return a.global_position.distance_squared_to(own_goal) < b.global_position.distance_squared_to(own_goal))
	for r in threats:
		var best: Player = null
		var best_d := 15.0
		for q: Player in shape.keys():
			var d: float = (shape[q] as Vector3).distance_to(r.global_position)
			if d < best_d:
				best = q
				best_d = d
		if best == null:
			continue
		shape.erase(best)
		# Entre el rival y el arco, un poco inclinado hacia el balon
		var gap := 1.8 if r.global_position.distance_to(own_goal) < 25.0 else 3.6
		var mark := r.global_position + r.vel * 0.35
		mark += (own_goal - mark).normalized() * gap + (cpos - mark).normalized() * 0.7
		st.orders[best.get_instance_id()] = {"pos": mark, "sprint": best.global_position.distance_to(mark) > 3.0}
	for q: Player in shape.keys():
		var t: Vector3 = shape[q]
		var behind: bool = q.global_position.x * dir > cpos.x * dir   # le ganaron la espalda: repliega
		var d: float = q.global_position.distance_to(t)
		st.orders[q.get_instance_id()] = {"pos": t, "sprint": d > 9.0 or (behind and d > 4.0)}

static func _take_closest(free: Array[Player], point: Vector3, keep_id: int) -> Player:
	var best: Player = null
	var best_d := INF
	for q in free:
		if q.tackle_timer > 0.0 or q.action_lock_timer > 0.25:
			continue
		var d := q.global_position.distance_to(point) - (1.5 if q.get_instance_id() == keep_id else 0.0)
		if d < best_d:
			best = q
			best_d = d
	if best != null:
		free.erase(best)
	return best

# ---------- Ataque: apoyos cerca, desmarques arriba, el resto mantiene la forma ----------

static func _attack(st: Dictionary, ball: Ball, carrier: Player, mates: Array[Player], rivals: Array[Player], dir: float) -> void:
	st.chaser = 0
	var cpos := carrier.global_position
	var side := carrier.team_side
	var tactic := GameData.home_tactic_level if side == 0 else GameData.away_tactic_level
	var shift := (-3.0 if tactic == 0 else (6.0 if tactic == 2 else 3.0)) * dir
	var offside := carrier._get_offside_line_x(dir) * dir          # en sentido de ataque
	var limit := maxf(maxf(offside, cpos.x * dir), 0.0) - 1.0
	var free: Array[Player] = mates.duplicate()
	free.erase(carrier)
	var taken: Array[Vector3] = []

	# Desmarques: hasta dos jugadores adelantados atacan el espacio en la linea del offside
	if cpos.x * dir > -20.0:
		var runners: Array[Player] = free.filter(func(q: Player): return q.role != Player.Role.DF)
		runners.sort_custom(func(a: Player, b: Player): return a.global_position.x * dir > b.global_position.x * dir)
		for q: Player in runners.slice(0, 2):
			var x := minf(limit, maxf(cpos.x * dir + 18.0, q.home_anchor.x * dir + 14.0))
			x = minf(x, PitchBuilder.HALF_LEN - 8.0)
			var z := clampf(q.home_anchor.z * 0.8, -24.0, 24.0)
			var t := Vector3(x * dir, 0.0, z)
			# Cerca del area se reparten: primer y segundo palo
			if x > 33.0:
				t.z = clampf(z, -8.0, 8.0) if absf(z) > 2.0 else (4.0 if cpos.z < 0.0 else -4.0)
			free.erase(q)
			taken.append(t)
			st.orders[q.get_instance_id()] = {"pos": t, "sprint": q.global_position.distance_to(t) > 4.0}

	# Apoyos: los tres mas cercanos buscan una linea de pase limpia
	free.sort_custom(func(a: Player, b: Player): return a.global_position.distance_squared_to(cpos) < b.global_position.distance_squared_to(cpos))
	for q: Player in free.slice(0, 3):
		var best := q.global_position
		var best_score := -INF
		var base := (q.global_position - cpos)
		base.y = 0.0
		base = base.normalized() if base.length_squared() > 0.1 else Vector3(dir, 0.0, 0.0)
		for angle: float in SUPPORT_ANGLES:
			var c := cpos + base.rotated(Vector3.UP, angle) * 12.0
			if absf(c.z) > PitchBuilder.HALF_WID - 3.0 or absf(c.x) > PitchBuilder.HALF_LEN - 5.0 or c.x * dir > limit:
				continue
			var space := 8.0
			for r in rivals:
				space = minf(space, r.global_position.distance_to(c))
			var apart := 10.0
			for other in taken:
				apart = minf(apart, other.distance_to(c))
			var score := space * 0.7 + apart * 0.5 + (c.x - cpos.x) * dir * 0.12 - absf(angle) * 1.2 - c.distance_to(q.home_anchor) * 0.04
			if carrier._is_pass_lane_clear(cpos, c):
				score += 6.0
			if score > best_score:
				best_score = score
				best = c
		free.erase(q)
		taken.append(best)
		var d := q.global_position.distance_to(best)
		st.orders[q.get_instance_id()] = {"pos": best, "sprint": d > 7.0}

	# Los demas suben con el equipo y dan salida por detras
	for q in free:
		var t := q.home_anchor
		if q.role == Player.Role.DF:
			t.x = clampf(lerpf(q.home_anchor.x, cpos.x - dir * 12.0, 0.75) * dir + shift * dir * 0.5, -PitchBuilder.HALF_LEN + 8.0, 14.0) * dir
			t.z = lerpf(q.home_anchor.z, cpos.z, 0.25)
		else:
			t.x = clampf(lerpf(q.home_anchor.x, cpos.x + dir * 8.0, 0.6) + shift, -PitchBuilder.HALF_LEN + 8.0, PitchBuilder.HALF_LEN - 14.0)
			t.z = lerpf(q.home_anchor.z, cpos.z, 0.3)
		st.orders[q.get_instance_id()] = {"pos": t, "sprint": q.global_position.distance_to(t) > 12.0}
