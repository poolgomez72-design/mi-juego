extends RefCounted
## Copa de Campeones con el formato actual de la Champions League:
## liga de 36 equipos (8 partidos, 4 bombos), play-off (9-24), octavos, cuartos,
## semifinales a ida y vuelta y final a partido unico. Sin gol de visitante.
## Todo el estado va en "data" para poder guardarlo.

const SLOTS := 4
const OLD_PATH := "user://champions.json"   # guardado unico anterior: pasa al espacio 1
const SIZE := 36
const EUROPE := ["España", "Francia", "Alemania", "Italia", "Inglaterra", "Portugal", "Países Bajos", "Holanda",
	"Bélgica", "Escocia", "Turquía", "Grecia", "Austria", "Suiza", "Ucrania", "Rusia", "Dinamarca", "Noruega",
	"Suecia", "Polonia", "República Checa", "Chequia", "Croacia", "Serbia", "Rumania", "Rumanía", "Hungría",
	"Bulgaria", "Eslovaquia", "Eslovenia", "Chipre", "Israel", "Irlanda", "Gales", "Islandia", "Finlandia"]
const STAGE_NAMES := {"league": "FASE LIGA", "PO": "PLAY-OFF", "R16": "OCTAVOS DE FINAL",
	"QF": "CUARTOS DE FINAL", "SF": "SEMIFINAL", "F": "FINAL", "done": "COPA TERMINADA"}

var data: Dictionary = {}
var slot := 1
var in_session := false   # ya se eligio cargar o nueva partida
var unsaved := false
var fresh: int = -1   # primer partido de "log" aun sin mostrar en la pantalla de resultados

# ---------- Participantes ----------

## Clubes europeos de primera division.
static func eligible() -> Array[int]:
	var ids: Array[int] = []
	for t: Dictionary in GameData.teams:
		if str(t.get("type", "")) != "club":
			continue
		var league := GameData.leagues.find(t.get("league", ""))
		if league < 0:
			continue
		var info: Dictionary = GameData.league_info[league]
		if int(info["division"]) == 1 and str(info["country"]) in EUROPE:
			ids.append(int(t["team_id"]))
	return ids

static func country_of(tid: int) -> String:
	var league := GameData.leagues.find(GameData.get_team(tid).get("league", ""))
	return "" if league < 0 else str(GameData.league_info[league]["country"])

static func name_of(tid: int) -> String:
	return str(GameData.get_team(tid).get("team_name", "?"))

## Fuerza del equipo (media de los 11 titulares): decide bombos y resultados simulados.
static func rating(tid: int) -> float:
	var players: Array = GameData.get_team(tid).get("players", [])
	var total := 0.0
	var count := mini(11, players.size())
	for i in range(count):
		var stats: Dictionary = players[i].get("stats", {})
		for v in stats.values():
			total += float(v) / maxi(1, stats.size())
	return total / maxi(1, count)

# ---------- Crear, guardar, cargar ----------

func active() -> bool:
	return not data.is_empty()

## "pots" = los 4 bombos armados a mano; vacio = se toman los 36 mejores.
func start(user: int, pots: Array = []) -> bool:
	if not pots.is_empty():
		return _start_with(user, pots)
	var pool := eligible()
	if pool.size() < SIZE or not user in pool:
		return false
	pool.shuffle()
	var keys := {}
	for tid in pool:
		keys[tid] = rating(tid) + randf() * 0.01
	pool.sort_custom(func(a, b): return keys[a] > keys[b])
	var teams: Array = pool.slice(0, SIZE)
	if not user in teams:
		teams[SIZE - 1] = user
	_create(user, teams, [])
	return true

func _start_with(user: int, pots: Array) -> bool:
	var pool := eligible()
	var teams: Array = []
	for pot: Array in pots:
		if pot.size() != SIZE / 4:
			return false
		for tid in pot:
			if not tid in pool or tid in teams:
				return false
			teams.append(tid)
	if pots.size() != 4 or not user in teams:
		return false
	_create(user, teams, pots)
	return true

func _create(user: int, teams: Array, pots: Array) -> void:
	var rounds := []
	while rounds.is_empty():
		rounds = _matchdays(_draw(teams, pots))
	data = {"user": user, "teams": teams, "rounds": rounds, "round": 0, "stage": "league", "leg": 1,
		"ties": [], "history": [], "log": [], "champion": -1, "positions": []}
	save()

## Se llama tras cada cambio: solo escribe si el autoguardado esta activo.
func save() -> void:
	if autosave():
		save_now()
	else:
		unsaved = true

func autosave() -> bool:
	return bool(data.get("autosave", true))

func set_autosave(on: bool) -> void:
	data["autosave"] = on
	save_now()   # deja grabada la preferencia junto con el avance

func save_now() -> bool:
	var f := FileAccess.open(path(), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data))
	if f != null:
		unsaved = false
	return f != null

func path() -> String:
	return "user://champions_%d.json" % slot

func migrate_old() -> void:
	if FileAccess.file_exists(OLD_PATH) and not FileAccess.file_exists("user://champions_1.json"):
		DirAccess.rename_absolute(OLD_PATH, "user://champions_1.json")

func load_saved() -> void:
	migrate_old()
	data = {}
	unsaved = false
	if not FileAccess.file_exists(path()):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path()))
	if typeof(parsed) != TYPE_DICTIONARY or not parsed.has("teams"):
		return
	data = _ints(parsed)
	# Si en el editor se borro un participante, la copa guardada ya no sirve
	for tid in data["teams"]:
		if int(GameData.get_team(tid).get("team_id", -1)) != tid:
			data = {}
			return

func abandon() -> void:
	data = {}
	if FileAccess.file_exists(path()):
		DirAccess.remove_absolute(path())

## JSON devuelve decimales: se convierten otra vez a enteros.
static func _ints(value: Variant) -> Variant:
	if value is float:
		return int(value)
	if value is Array:
		return value.map(func(v): return _ints(v))
	if value is Dictionary:
		var out := {}
		for k in value:
			out[k] = _ints(value[k])
		return out
	return value

# ---------- Sorteo ----------

## 4 bombos de 9. Cada equipo juega contra 2 de cada bombo (1 en casa y 1 fuera).
## Nunca contra un club de su pais y, si se puede, maximo 2 de un mismo pais.
func _draw(teams: Array, chosen: Array = []) -> Array:
	var countries := {}
	for tid in teams:
		countries[tid] = country_of(tid)
	var pots: Array = chosen.duplicate(true) if not chosen.is_empty() else _pots(teams, countries)
	var best: Array = []
	var best_cost := 1 << 30
	for attempt in range(8):
		var result := _draw_attempt(pots, countries)
		if result[0] < best_cost:
			best_cost = result[0]
			best = result[1]
		if best_cost < 1000:   # sin partidos repetidos ni del mismo pais
			break
	return best

## Bombos por media, pero con 3 clubes del mismo pais como maximo en cada uno
## (con mas seria imposible que no se cruzaran entre ellos).
func _pots(teams: Array, countries: Dictionary) -> Array:
	var pots := [[], [], [], []]
	var waiting: Array = teams.duplicate()   # ya vienen ordenados por media
	for p in range(4):
		var count := {}
		var i := 0
		while pots[p].size() < 9 and i < waiting.size():
			var tid: int = waiting[i]
			if int(count.get(countries[tid], 0)) < 3:
				count[countries[tid]] = int(count.get(countries[tid], 0)) + 1
				pots[p].append(tid)
				waiting.remove_at(i)
			else:
				i += 1
	# Los que no cupieron cambian de sitio con uno de un bombo anterior
	for p in range(4):
		while pots[p].size() < 9:
			var tid: int = waiting.pop_front()
			if _fits(pots[p], tid, countries):
				pots[p].append(tid)
				continue
			var placed := false
			for q in range(p - 1, -1, -1):
				for i in range(8, -1, -1):
					var other: int = pots[q][i]
					var rest: Array = pots[q].duplicate()
					rest.remove_at(i)
					if not placed and _fits(rest, tid, countries) and _fits(pots[p], other, countries):
						pots[q][i] = tid
						pots[p].append(other)
						placed = true
			if not placed:
				pots[p].append(tid)
	for pot: Array in pots:
		pot.shuffle()
	return pots

func _fits(pot: Array, tid: int, countries: Dictionary) -> bool:
	return pot.filter(func(t): return countries[t] == countries[tid]).size() < 3

## Sorteo al azar que se va corrigiendo intercambiando rivales. Devuelve [coste, partidos].
func _draw_attempt(pots: Array, countries: Dictionary) -> Array:
	# Cada bloque es [locales, visitantes, es_el_mismo_bombo]; el partido k es locales[k] contra visitantes[k]
	var blocks := []
	for i in range(4):
		var ring: Array = pots[i].duplicate()
		ring.shuffle()
		var shifted: Array = ring.slice(1)
		shifted.append(ring[0])
		blocks.append([ring, shifted, true])
		for j in range(i + 1, 4):
			for pair in [[i, j], [j, i]]:
				var away: Array = pots[pair[1]].duplicate()
				away.shuffle()
				blocks.append([pots[pair[0]], away, false])
	var seen := {}
	var per_country := {}
	var cost := 0
	for block in blocks:
		for k in range(9):
			cost += _count(block[0][k], block[1][k], 1, countries, seen, per_country)
	var still := 0
	for step in range(60000):
		if still > 6000 or cost == 0:
			break
		var block: Array = blocks[randi() % blocks.size()]
		var x := randi() % 9
		var y := randi() % 9
		if x == y:
			continue
		# Partidos que cambian con este intercambio
		var changed := {x: true, y: true}
		if block[2]:
			changed[(x + 8) % 9] = true
			changed[(y + 8) % 9] = true
		var delta := 0
		for k in changed:
			delta += _count(block[0][k], block[1][k], -1, countries, seen, per_country)
		_swap(block, x, y)
		for k in changed:
			delta += _count(block[0][k], block[1][k], 1, countries, seen, per_country)
		if delta <= 0:
			still = 0 if delta < 0 else still + 1
			cost += delta
		else:
			for k in changed:
				_count(block[0][k], block[1][k], -1, countries, seen, per_country)
			_swap(block, x, y)
			for k in changed:
				_count(block[0][k], block[1][k], 1, countries, seen, per_country)
			still += 1
	var matches := []
	for block in blocks:
		for k in range(9):
			matches.append([block[0][k], block[1][k]])
	return [cost, matches]

## Anade (step = 1) o quita (-1) un partido y devuelve cuanto cambia el coste.
func _count(a: int, b: int, step: int, countries: Dictionary, seen: Dictionary, per_country: Dictionary) -> int:
	var delta := 0
	var key := mini(a, b) * 100000 + maxi(a, b)
	var before: int = seen.get(key, 0)
	seen[key] = before + step
	delta += 10000 * (maxi(0, before + step - 1) - maxi(0, before - 1))
	if countries[a] == countries[b]:
		delta += 1000 * step
	for side in [[a, b], [b, a]]:
		var ck: String = str(side[0]) + countries[side[1]]
		var had: int = per_country.get(ck, 0)
		per_country[ck] = had + step
		delta += maxi(0, had + step - 2) - maxi(0, had - 2)
	return delta

## En el bloque de un mismo bombo se cambia el orden del circulo; en los demas, el rival.
func _swap(block: Array, x: int, y: int) -> void:
	var list: Array = block[0] if block[2] else block[1]
	var t: int = list[x]
	list[x] = list[y]
	list[y] = t
	if block[2]:
		for k in range(9):
			block[1][k] = list[(k + 1) % 9]

## Reparte los 144 partidos en 8 jornadas (cada equipo, uno por jornada). [] = reintentar.
func _matchdays(matches: Array) -> Array:
	for attempt in range(60):
		var left := matches.duplicate()
		left.shuffle()
		var rounds := []
		for day in range(8):
			var budget := [4000]
			var picked := []
			if not _match_all(left, {}, picked, budget):
				break
			for m in picked:
				left.erase(m)
			rounds.append(picked.map(func(m): return [m[0], m[1], -1, -1]))
		if rounds.size() == 8:
			return rounds
	return []

func _match_all(left: Array, busy: Dictionary, picked: Array, budget: Array) -> bool:
	if picked.size() == SIZE / 2:
		return true
	budget[0] -= 1
	if budget[0] < 0:
		return false
	# El equipo con menos opciones primero
	var options := {}
	for m in left:
		if busy.has(m[0]) or busy.has(m[1]):
			continue
		for tid in m:
			if not options.has(tid):
				options[tid] = []
			options[tid].append(m)
	if options.size() < SIZE - picked.size() * 2:
		return false
	var best: Array = []
	for tid in options:
		if best.is_empty() or options[tid].size() < best.size():
			best = options[tid]
	for m in best:
		busy[m[0]] = true
		busy[m[1]] = true
		picked.append(m)
		if _match_all(left, busy, picked, budget):
			return true
		picked.pop_back()
		busy.erase(m[0])
		busy.erase(m[1])
	return false

# ---------- Tabla ----------

## Clasificacion: puntos, dif. de goles, goles, goles fuera, victorias, victorias fuera,
## puntos / dif. / goles de los rivales y, al final, la media del equipo.
func table() -> Array:
	var rows := {}
	for tid in data["teams"]:
		rows[tid] = {"id": tid, "pj": 0, "g": 0, "e": 0, "p": 0, "gf": 0, "gc": 0, "pts": 0, "away_gf": 0,
			"away_w": 0, "rivals": [], "opp_pts": 0, "opp_dg": 0, "opp_gf": 0, "rating": rating(tid)}
	for day in data["rounds"]:
		for m in day:
			if m[2] < 0:
				continue
			for side in range(2):
				var row: Dictionary = rows[m[side]]
				var mine: int = m[2 + side]
				var other: int = m[3 - side]
				row["pj"] += 1
				row["gf"] += mine
				row["gc"] += other
				row["rivals"].append(m[1 - side])
				if side == 1:
					row["away_gf"] += mine
				if mine > other:
					row["g"] += 1
					row["pts"] += 3
					if side == 1:
						row["away_w"] += 1
				elif mine == other:
					row["e"] += 1
					row["pts"] += 1
				else:
					row["p"] += 1
	for row: Dictionary in rows.values():
		for rival in row["rivals"]:
			row["opp_pts"] += rows[rival]["pts"]
			row["opp_dg"] += rows[rival]["gf"] - rows[rival]["gc"]
			row["opp_gf"] += rows[rival]["gf"]
	var list := rows.values()
	list.sort_custom(func(a, b): return _key(a) > _key(b))
	return list

static func _key(r: Dictionary) -> Array:
	return [r["pts"], r["gf"] - r["gc"], r["gf"], r["away_gf"], r["g"], r["away_w"],
		r["opp_pts"], r["opp_dg"], r["opp_gf"], r["rating"], -r["id"]]

# ---------- Partido del usuario ----------

func stage_name() -> String:
	var stage: String = data.get("stage", "done")
	var text: String = STAGE_NAMES[stage]
	if stage == "league":
		return "%s · JORNADA %d/8" % [text, data["round"] + 1]
	if stage in ["PO", "R16", "QF", "SF"]:
		return "%s · %s" % [text, "IDA" if data["leg"] == 1 else "VUELTA"]
	return text

## Proximo partido del usuario, o {} si en esta fecha no juega.
## agg_home / agg_away: goles de la ida para el local y el visitante de este partido.
func fixture() -> Dictionary:
	if not active() or data["stage"] == "done":
		return {}
	var user: int = data["user"]
	if data["stage"] == "league":
		for m in data["rounds"][data["round"]]:
			if user in [m[0], m[1]]:
				return {"home": m[0], "away": m[1], "agg_home": 0, "agg_away": 0, "extra": false}
		return {}
	for tie: Dictionary in data["ties"]:
		if not user in [tie["a"], tie["b"]]:
			continue
		if data["stage"] == "F":
			return {"home": tie["b"], "away": tie["a"], "agg_home": 0, "agg_away": 0, "extra": true}
		if data["leg"] == 1:
			return {"home": tie["a"], "away": tie["b"], "agg_home": 0, "agg_away": 0, "extra": false}
		return {"home": tie["b"], "away": tie["a"], "agg_home": tie["g1"][1], "agg_away": tie["g1"][0], "extra": true}
	return {}

## Puesto del usuario en la tabla (1-36).
func user_position() -> int:
	var rows: Array = table()
	for i in range(rows.size()):
		if rows[i]["id"] == data["user"]:
			return i + 1
	return 0

## El usuario sigue en la copa?
func user_alive() -> bool:
	if data["stage"] == "league":
		return true
	if data["stage"] == "done":
		return data["champion"] == data["user"]
	if data["stage"] == "PO" and data["positions"].find(data["user"]) < 8:
		return true   # top 8: pasa directo a octavos
	return not fixture().is_empty()

# ---------- Avanzar ----------

static func _goals(expected: float) -> int:
	var limit := exp(-expected)
	var k := 0
	var p := randf()
	while p > limit and k < 8:
		p *= randf()
		k += 1
	return k

static func simulate(home: int, away: int, factor: float = 1.0) -> Array:
	var diff := (rating(home) - rating(away)) * 0.35
	return [_goals(1.5 * exp(diff) * factor), _goals(1.15 * exp(-diff) * factor)]

static func _shootout() -> Array:
	var loser := randi_range(2, 4)
	var pens := [loser + 1, loser]
	if randf() < 0.5:
		pens.reverse()
	return pens

## Resultado simulado de un partido con sus reglas (prorroga y penales si toca).
func _play(home: int, away: int, agg_home: int, agg_away: int, extra: bool) -> Dictionary:
	var score := simulate(home, away)
	var pens := [0, 0]
	if extra and score[0] + agg_home == score[1] + agg_away:
		var more := simulate(home, away, 0.33)
		score = [score[0] + more[0], score[1] + more[1]]
		if score[0] + agg_home == score[1] + agg_away:
			pens = _shootout()
	return {"goals": score, "pens": pens}

## Juega la fecha actual. "result" es el partido del usuario ({"goals", "pens"});
## vacio = se simula tambien.
func advance(result: Dictionary = {}) -> void:
	if not active() or data["stage"] == "done":
		return
	var user: int = data["user"]
	if not data.has("log"):
		data["log"] = []   # copa guardada antes de tener estadisticas
	fresh = data["log"].size()
	if data["stage"] == "league":
		for m in data["rounds"][data["round"]]:
			var mine: bool = user in [m[0], m[1]] and not result.is_empty()
			var score: Array = result["goals"] if mine else simulate(m[0], m[1])
			m[2] = score[0]
			m[3] = score[1]
			_record(m[0], m[1], score, [0, 0], result.get("events", []) if mine else null)
		data["round"] += 1
		if data["round"] >= 8:
			data["round"] = 7
			_start_playoffs()
	else:
		var two_legs: bool = data["stage"] != "F"
		for tie: Dictionary in data["ties"]:
			var first_leg: bool = two_legs and data["leg"] == 1
			var home: int = tie["a"] if first_leg else tie["b"]
			var away: int = tie["b"] if first_leg else tie["a"]
			var agg_home: int = 0 if first_leg or not two_legs else tie["g1"][1]
			var agg_away: int = 0 if first_leg or not two_legs else tie["g1"][0]
			var played: Dictionary = result if user in [home, away] and not result.is_empty() \
				else _play(home, away, agg_home, agg_away, not first_leg)
			var real: bool = user in [home, away] and not result.is_empty()
			_record(home, away, played["goals"], played.get("pens", [0, 0]), result.get("events", []) if real else null)
			if first_leg:
				tie["g1"] = played["goals"]
				continue
			tie["g2"] = played["goals"]
			tie["pens"] = played["pens"]
			var total_home: int = played["goals"][0] + agg_home
			var total_away: int = played["goals"][1] + agg_away
			var home_wins: bool = total_home > total_away or (total_home == total_away and played["pens"][0] > played["pens"][1])
			tie["winner"] = home if home_wins else away
		if two_legs and data["leg"] == 1:
			data["leg"] = 2
		else:
			_next_stage()
	save()

## Cruce: "a" juega la ida en casa; "b" (mejor cabeza de serie) define en casa.
static func _tie(x: Array, y: Array) -> Dictionary:
	var first: Array = x if x[1] > y[1] else y
	var second: Array = y if x[1] > y[1] else x
	return {"a": first[0], "sa": first[1], "b": second[0], "sb": second[1], "g1": [], "g2": [], "pens": [0, 0], "winner": -1}

## Play-off: 9/10 contra 23/24, 11/12-21/22, 13/14-19/20, 15/16-17/18 (sorteo dentro de cada grupo).
func _start_playoffs() -> void:
	var order: Array = table().map(func(r): return r["id"])
	data["positions"] = order
	var ties := []
	for g in range(4):
		var low := [23 - g * 2, 24 - g * 2]
		low.shuffle()
		for i in range(2):
			var seed: int = 9 + g * 2 + i
			ties.append(_tie([order[seed - 1], seed], [order[low[i] - 1], low[i]]))
	data["ties"] = ties
	data["stage"] = "PO"
	data["leg"] = 1

## El ganador hereda el mejor puesto de los dos.
static func _winner(tie: Dictionary) -> Array:
	return [tie["winner"], mini(tie["sa"], tie["sb"])]

func _next_stage() -> void:
	var stage: String = data["stage"]
	var ties: Array = data["ties"]
	data["history"].append({"stage": stage, "ties": ties})
	var next := []
	if stage == "PO":
		# Octavos en orden de cuadro: (1/2, 7/8) y (3/4, 5/6) en cada mitad
		var halves := [[], []]
		for pair in [[1, 3], [7, 0], [3, 2], [5, 1]]:   # [primer puesto del par, grupo de play-off rival]
			var seeds := [pair[0], pair[0] + 1]
			var winners := [_winner(ties[pair[1] * 2]), _winner(ties[pair[1] * 2 + 1])]
			seeds.shuffle()
			winners.shuffle()
			for h in range(2):
				halves[h].append(_tie([data["positions"][seeds[h] - 1], seeds[h]], winners[h]))
		next = halves[0] + halves[1]
		data["stage"] = "R16"
	elif stage == "F":
		data["champion"] = ties[0]["winner"]
		data["stage"] = "done"
	else:
		for i in range(0, ties.size(), 2):
			next.append(_tie(_winner(ties[i]), _winner(ties[i + 1])))
		data["stage"] = {"R16": "QF", "QF": "SF", "SF": "F"}[stage]
	data["ties"] = next
	data["leg"] = 1

# ---------- Registro de partidos y estadisticas ----------

## "events" = goles reales del partido jugado; null = partido simulado (se sortean los autores).
func _record(home: int, away: int, goals: Array, pens: Array, events: Variant) -> void:
	var stage: String = data["stage"]
	var n: int = data["round"] + 1 if stage == "league" else data["leg"]
	var list: Array = events.duplicate(true) if events != null else _invent(home, away, goals)
	data["log"].append({"stage": stage, "n": n, "home": home, "away": away, "goals": goals.duplicate(),
		"pens": pens.duplicate(), "events": list})

## Titulares de un equipo (el usuario usa su alineacion).
func starters(tid: int) -> Array:
	var roster: Array = GameData.get_team(tid).get("players", [])
	if data.has("lineup") and data.get("user", -1) == tid:
		return data["lineup"]["ids"]
	return range(mini(11, roster.size()))

func _invent(home: int, away: int, goals: Array) -> Array:
	var events := []
	for side in range(2):
		var tid := home if side == 0 else away
		for g in range(goals[side]):
			var scorer := _pick(tid, {"FW": 6.0, "MF": 3.0, "DF": 1.0}, -1)
			var assist := _pick(tid, {"MF": 5.0, "FW": 3.0, "DF": 2.0}, scorer) if randf() < 0.75 else -1
			events.append([side, scorer, assist, randi_range(1, 90)])
	events.sort_custom(func(a, b): return a[3] < b[3])
	return events

## Sorteo ponderado por posicion.
func _pick(tid: int, weights: Dictionary, skip: int) -> int:
	var roster: Array = GameData.get_team(tid).get("players", [])
	var pool := []
	var total := 0.0
	for i: int in starters(tid):
		var w: float = weights.get(str(roster[i].get("pos_group", "")), 0.0)
		if i != skip and w > 0.0:
			total += w
			pool.append([i, total])
	var roll := randf() * total
	for item in pool:
		if roll <= item[1]:
			return item[0]
	return -1

## Tabla de goleadores (column = 1) o asistentes (column = 2): [equipo, jugador, cantidad].
func leaders(column: int, limit: int = 10) -> Array:
	var count := {}
	for entry: Dictionary in data.get("log", []):
		for e: Array in entry["events"]:
			if e[column] < 0:
				continue
			var tid: int = entry["home"] if e[0] == 0 else entry["away"]
			var key := tid * 100 + int(e[column])
			count[key] = count.get(key, 0) + 1
	var keys := count.keys()
	keys.sort_custom(func(a, b): return count[a] > count[b] or (count[a] == count[b] and a < b))
	return keys.slice(0, limit).map(func(k): return [k / 100, k % 100, count[k]])

## Goles a favor, en contra y vallas invictas de cada equipo en toda la copa.
func team_stats() -> Array:
	var rows := {}
	for entry: Dictionary in data.get("log", []):
		for side in range(2):
			var tid: int = entry["home"] if side == 0 else entry["away"]
			if not rows.has(tid):
				rows[tid] = {"id": tid, "pj": 0, "gf": 0, "gc": 0, "clean": 0}
			var row: Dictionary = rows[tid]
			row["pj"] += 1
			row["gf"] += entry["goals"][side]
			row["gc"] += entry["goals"][1 - side]
			if entry["goals"][1 - side] == 0:
				row["clean"] += 1
	return rows.values()

# ---------- Alineacion del usuario ----------

## Guarda en la copa la formacion y los titulares actuales del usuario.
func save_lineup() -> void:
	var user: int = data["user"]
	var side := GameData.human_side
	var form := GameData.resolve_formation(side)
	var ids: Array = load("res://scripts/match_manager.gd").lineup_for(user, form)
	data["lineup"] = {"formation": form, "ids": Array(ids)}
	save()

func apply_lineup(side: int) -> void:
	if not data.has("lineup"):
		return
	var form: String = data["lineup"]["formation"]
	GameData.custom_lineups[int(data["user"])] = {"formation": form, "ids": data["lineup"]["ids"].duplicate()}
	if side == 0:
		GameData.home_formation = form
		GameData.home_formation_manual = true
	else:
		GameData.away_formation = form
		GameData.away_formation_manual = true
