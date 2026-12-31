extends Node
## Copia en el modelo con huesos de Mixamo la animacion que esta sonando en el jugador PS1 (oculto).
## Las reglas del juego y sus tiempos no cambian.

const EQUIVALE := {
	"sprint_alt": "sprint", "dribble_turn": "dribble", "dribble_fast": "dribble", "dribble_alt": "dribble",
	"pass_alt": "pass", "pass_long": "shoot", "cross_alt": "shoot", "header_alt": "header",
	"celebrate_alt": "celebrate", "celebrate_3": "celebrate", "celebrate_4": "celebrate",
	"ending_celebrate": "celebrate_jump", "ending_idle": "idle", "ending_walk": "walk", "ending_bow": "idle",
	"gk_save_alt": "gk_dive", "gk_throw": "throw_in",
}
const ANIMS := "res://assets/3d/players/messi_moderno/anims/"
const BUCLES := ["idle", "walk", "run", "sprint", "dribble", "celebrate", "celebrate_jump"]

## Carreras de Mixamo. El numero es el ritmo de reserva si no se sabe la velocidad del jugador.
const CADENCIA := {"run": 1.25, "sprint": 1.45, "dribble": 1.15}
## Metros por segundo que avanza Running.fbx a ritmo 1.0: asi los pies no patinan.
const ZANCADA := 4.8
## Ritmo de la caminata de la intro (walk.fbx avanza 1.68 m/s; en la intro caminan a 1.1 m/s).
const RITMO_WALK := 0.65
## Segundo en que empieza el pase: la pierna ya viene hacia el balon (el golpe es cerca de 0.17).
const INICIO_PASE := 0.08

var _mio: AnimationPlayer
var _ps1: AnimationPlayer
var _nombre := ""
var _antes := 0.0

func _ready() -> void:
	process_priority = 100
	# Codos y rodillas sin aplastarse
	get_parent().find_children("*", "Skeleton3D", true, false)[0].add_child(preload("res://scripts/articulaciones.gd").new())
	_mio = get_parent().find_children("*", "AnimationPlayer", true, false)[0]
	# Animaciones de Mixamo: cada .res de anims/ reemplaza a la accion del mismo nombre
	# (se generan con test_tools/convertir_mixamo.gd)
	var lib := _mio.get_animation_library("")
	for archivo in ResourceLoader.list_directory(ANIMS):
		if archivo.get_extension() != "res":
			continue
		var clave := archivo.get_basename()
		var nueva: Animation = load(ANIMS + archivo)
		if not lib.has_animation(clave) or lib.get_animation(clave) != nueva:
			if lib.has_animation(clave):
				lib.remove_animation(clave)
			lib.add_animation(clave, nueva)
	_completar_huesos()
	for n in _mio.get_animation_list():
		_mio.get_animation(n).loop_mode = Animation.LOOP_LINEAR if String(n) in BUCLES else Animation.LOOP_NONE
	_mio.play("idle")

## Las carreras mueven huesos que las demas animaciones no tocan (claviculas, cuello, manos, pies).
## Sin una pista propia, esos huesos se quedaban con la pose de carrera al pararse.
func _completar_huesos() -> void:
	var sk: Skeleton3D = get_parent().find_children("*", "Skeleton3D", true, false)[0]
	var usadas := {}
	for n in _mio.get_animation_list():
		var a := _mio.get_animation(n)
		for t in a.get_track_count():
			if a.track_get_type(t) == Animation.TYPE_ROTATION_3D:
				usadas[a.track_get_path(t)] = true
	for n in _mio.get_animation_list():
		var a := _mio.get_animation(n)
		for ruta: NodePath in usadas:
			if a.find_track(ruta, Animation.TYPE_ROTATION_3D) < 0:
				var hueso := sk.find_bone(ruta.get_concatenated_subnames())
				var t := a.add_track(Animation.TYPE_ROTATION_3D)
				a.track_set_path(t, ruta)
				a.rotation_track_insert_key(t, 0.0, sk.get_bone_rest(hueso).basis.get_rotation_quaternion())

func _process(_delta: float) -> void:
	if _ps1 == null:
		for ap in get_parent().get_parent().find_children("*", "AnimationPlayer", true, false):
			if ap != _mio:
				_ps1 = ap
		if _ps1 == null:
			return
	var nombre := String(_ps1.assigned_animation)
	if nombre.is_empty() or not _ps1.has_animation(nombre):
		return
	var largo := _ps1.get_animation(nombre).length
	var pos := _ps1.current_animation_position if _ps1.is_playing() else largo
	var clave := nombre.get_slice("/", nombre.get_slice_count("/") - 1)
	var mia: String = EQUIVALE.get(clave, clave)
	if not _mio.has_animation(mia):
		mia = "run" if "run" in clave else ("walk" if "walk" in clave else "idle")
	if mia == "pass":
		# Pierna habil del jugador; si no se sabe, derecha
		var izquierdo = get_parent().get_parent().get_parent().get("foot") == "L"
		mia = "pase_izquierda" if izquierdo else "pase_derecha"
	_mio.speed_scale = _ps1.speed_scale * _mio.get_animation(mia).length / maxf(largo, 0.01)
	if CADENCIA.has(mia):
		var vel = get_parent().get_parent().get_parent().get("vel")
		if vel is Vector3:
			_mio.speed_scale = clampf(Vector2(vel.x, vel.z).length() / ZANCADA, 0.8, 1.5)
		else:
			_mio.speed_scale = CADENCIA[mia] * _ps1.speed_scale
	if mia == "walk":
		_mio.speed_scale = RITMO_WALK
	# La respiracion va a su ritmo natural, no al de la animacion PS1
	if mia == "idle":
		_mio.speed_scale = 1.0
	var es_pase := mia.begins_with("pase_")
	if es_pase:
		_mio.speed_scale = 1.0
	var repite := pos < _antes - largo * 0.5 and not mia in BUCLES
	if nombre != _nombre or repite:
		# Entre correr, sprint y conducir se sigue en el mismo paso, sin reiniciar las piernas
		var sigue := CADENCIA.has(mia) and CADENCIA.has(String(_mio.current_animation))
		var fase := _mio.current_animation_position if sigue else 0.0
		_mio.play(mia, 0.05 if es_pase else 0.15)
		if es_pase:
			fase = INICIO_PASE
		# Cada jugador respira en un momento distinto
		var quieto := mia == "idle"
		if quieto:
			fase = randf() * _mio.get_animation(mia).length
		if repite or sigue or es_pase or quieto:
			_mio.seek(fase)
		_nombre = nombre
	_antes = pos
