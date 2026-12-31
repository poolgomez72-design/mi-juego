extends Node
## Copia en el modelo de 32 huesos la animacion que esta sonando en el jugador PS1 (oculto).
## Las reglas del juego y sus tiempos no cambian.

const EQUIVALE := {
	"sprint_alt": "sprint", "dribble_turn": "dribble", "dribble_fast": "dribble", "dribble_alt": "dribble",
	"pass_alt": "pass", "pass_long": "shoot", "cross_alt": "shoot", "header_alt": "header",
	"celebrate_alt": "celebrate", "celebrate_3": "celebrate", "celebrate_4": "celebrate",
	"ending_celebrate": "celebrate_jump", "ending_idle": "idle", "ending_walk": "walk", "ending_bow": "idle",
	"gk_save_alt": "gk_dive", "gk_throw": "throw_in",
}
const BUCLES := ["idle", "walk", "run", "sprint", "dribble", "celebrate", "celebrate_jump"]

## Velocidad de cada carrera: 1.0 = tal cual viene de Mixamo.
const CADENCIA := {"run": 1.05, "sprint": 1.25, "dribble": 0.95}

var _mio: AnimationPlayer
var _ps1: AnimationPlayer
var _nombre := ""
var _antes := 0.0

func _ready() -> void:
	process_priority = 100
	_mio = get_parent().find_children("*", "AnimationPlayer", true, false)[0]
	# Carreras de Mixamo adaptadas a nuestros huesos (test_tools/retarget_mixamo.gd)
	var lib := _mio.get_animation_library("")
	for clave: String in CADENCIA:
		var nueva: Animation = load("res://assets/3d/players/messi_moderno/anims/%s.res" % clave)
		if lib.get_animation(clave) != nueva:
			lib.remove_animation(clave)
			lib.add_animation(clave, nueva)
	for n in _mio.get_animation_list():
		_mio.get_animation(n).loop_mode = Animation.LOOP_LINEAR if String(n) in BUCLES else Animation.LOOP_NONE
	_mio.play("idle")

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
	_mio.speed_scale = _ps1.speed_scale * _mio.get_animation(mia).length / maxf(largo, 0.01)
	if CADENCIA.has(mia):
		_mio.speed_scale = CADENCIA[mia] * _ps1.speed_scale
	var repite := pos < _antes - largo * 0.5 and not mia in BUCLES
	if nombre != _nombre or repite:
		_mio.play(mia, 0.15)
		if repite:
			_mio.seek(0.0)
		_nombre = nombre
	_antes = pos
