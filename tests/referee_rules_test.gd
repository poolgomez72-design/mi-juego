extends Node
## Prueba de las reglas nuevas del arbitro.

var _fails := 0

func _check(c: bool, m: String) -> void:
	print(("PASS: " if c else "FAIL: ") + m)
	if not c:
		_fails += 1

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	GameData.game_mode = "friendly"
	var m := (load("res://scenes/match.tscn") as PackedScene).instantiate() as MatchManager
	get_tree().root.add_child(m)
	await get_tree().physics_frame
	m.set_process(false)
	m.set_physics_process(false)
	for p in m.players:
		p.set_physics_process(false)
	m.ball.set_physics_process(false)
	var rules = m.rules
	rules.set_physics_process(false)

	# 8 segundos del portero
	var gk: Player = null
	for p in m.players:
		if p.team_side == 0 and p.role == Player.Role.GK:
			gk = p
	rules.reset()
	MatchState.set_phase(MatchState.Phase.OPEN_PLAY)
	gk.global_position = Vector3(-48, 0, 0)
	m.ball.set_owner_player(gk, 0)
	_check(rules.holder == gk, "el portero tiene el balon en las manos")
	for i in 79:
		rules._physics_process(0.1)
	_check(MatchState.phase == MatchState.Phase.OPEN_PLAY, "a los 7.9 s sigue el juego")
	for i in 3:
		rules._physics_process(0.1)
	_check(MatchState.phase == MatchState.Phase.OUT_CORNER and m._pending_restart_team == 1, "a los 8 s es corner para el rival")

	# Saque de banda y de meta demorados (jugador humano)
	var p1: Player = m.players[5]
	p1.is_human = true
	p1.is_controlled = true
	for type in ["throw_in", "goal_kick"]:
		rules.reset()
		MatchState.set_phase(MatchState.Phase.OPEN_PLAY)
		m.ball.set_owner_player(p1, 0)
		var at := Vector3(0, 0, 33) if type == "throw_in" else Vector3(-47, 0, 8)
		rules.begin_restart(type, p1, at)
		for i in 99:
			rules._physics_process(0.1)
		_check(rules.restart_type == type, type + ": a los 9.9 s aun puede sacar")
		for i in 3:
			rules._physics_process(0.1)
		var want := MatchState.Phase.OUT_THROW_IN if type == "throw_in" else MatchState.Phase.OUT_CORNER
		_check(MatchState.phase == want and m._pending_restart_team == 1, type + ": demora sancionada a favor del rival")

	# Ventaja: la amarilla se muestra en la siguiente interrupcion
	rules.reset()
	MatchState.set_phase(MatchState.Phase.OPEN_PLAY)
	var att: Player = m.players[9]
	var def: Player = null
	for p in m.players:
		if p.team_side == 1 and p.role == Player.Role.DF:
			def = p
	att.global_position = Vector3(5, 0, 0)
	m.ball.set_owner_player(att, 0)
	rules.foul(def, att, 2)
	_check(MatchState.phase == MatchState.Phase.OPEN_PLAY and def.yellow_cards == 0, "ventaja sin tarjeta todavia")
	m._on_out_of_bounds("throw_in", Vector3(0, 0, 33), 0)
	_check(def.yellow_cards == 1, "amarilla mostrada al parar el juego")

	# Segunda amarilla: sin ventaja
	rules.reset()
	MatchState.set_phase(MatchState.Phase.OPEN_PLAY)
	m.ball.set_owner_player(att, 0)
	rules.foul(def, att, 2)
	_check(def.is_sent_off and MatchState.phase == MatchState.Phase.OUT_FREE_KICK, "segunda amarilla: expulsion y tiro libre")

	# Tiempo anadido
	rules.reset()
	MatchState.set_phase(MatchState.Phase.OPEN_PLAY)
	m.ball.set_owner_player(att, 0)
	m.ball.global_position = Vector3.ZERO
	m._stoppage_minutes = 2.3
	var half := GameData.half_duration_seconds
	MatchState.added_minutes = 0
	MatchState.match_elapsed_real = half
	m._process(0.0)
	_check(MatchState.added_minutes == 3 and MatchState.phase == MatchState.Phase.OPEN_PLAY, "anuncia +3 y no pita todavia")
	MatchState.match_elapsed_real = half + 3.0 * half / 45.0 + 0.1
	m._process(0.0)
	_check(MatchState.phase == MatchState.Phase.HALFTIME, "pita al cumplirse el descuento")

	print("ALL TESTS PASSED!" if _fails == 0 else "TESTS FAILED: %d" % _fails)
	get_tree().quit(1 if _fails else 0)
