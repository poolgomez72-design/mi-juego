extends Node
## Mueve la base 3D de los jugadores con las animaciones PS1 sin deformarlo.
## De las piezas PS1 solo se copia el GIRO. La posicion de cada hueso sale de las
## articulaciones propias de la base, asi los brazos y piernas nunca se estiran ni se separan.

var parts_root: Node3D
var skeleton: Skeleton3D

## Altura de la base respecto a su modelo original (baja o sube este numero a gusto).
const ESCALA := 0.93
## Altura del tobillo sobre la planta del pie.
const ALTO_TOBILLO := 0.06

const HUESOS := ["00_Head", "01_Torso", "02_R_UpperArm", "03_R_Forearm", "04_L_UpperArm", "05_L_Forearm",
	"06_R_Thigh", "07_R_Shin", "08_R_Foot", "09_L_Thigh", "10_L_Shin", "11_L_Foot"]
## Orden de calculo: cada padre antes que sus hijos (el torso, 1, es la raiz).
const ORDEN := [0, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]
const PADRE := [1, -1, 1, 2, 1, 4, 1, 6, 7, 1, 9, 10]
## Articulaciones de la base (cuello, hombros, codos, caderas, rodillas, tobillos).
const ARTICULACION: Array[Vector3] = [
	Vector3(-0.00245, 0.60327, 0.01817),
	Vector3(0.00000, 0.00000, 0.00000),
	Vector3(-0.24157, 0.40238, 0.01250),
	Vector3(-0.40930, 0.27008, 0.00158),
	Vector3(0.23195, 0.41675, 0.01634),
	Vector3(0.39943, 0.28270, -0.00152),
	Vector3(-0.08179, -0.03946, 0.03924),
	Vector3(-0.15605, -0.43331, 0.04982),
	Vector3(-0.21063, -0.93920, 0.06611),
	Vector3(0.08916, -0.04299, 0.04040),
	Vector3(0.15801, -0.43123, 0.04866),
	Vector3(0.20915, -0.93561, 0.06930),
]
## Correccion entre la pose del modelo de la base y la pose PS1 de reposo (idle).
const CORRECCION: Array[Quaternion] = [
	Quaternion(-0.099554, -0.010532, 0.002595, 0.994973),
	Quaternion(-0.215359, -0.000088, 0.003161, 0.976530),
	Quaternion(0.460495, 0.841915, 0.275730, -0.055652),
	Quaternion(0.374469, 0.923788, -0.079726, 0.005636),
	Quaternion(-0.292976, -0.050587, -0.455625, 0.839054),
	Quaternion(0.083003, 0.007479, -0.374383, 0.923521),
	Quaternion(0.116965, 0.976556, -0.153443, -0.095462),
	Quaternion(0.104691, 0.985647, -0.025128, -0.130033),
	Quaternion(0.002202, 0.993904, 0.000509, -0.110224),
	Quaternion(0.153501, -0.081059, -0.096658, 0.980063),
	Quaternion(0.045829, -0.080623, -0.100006, 0.990656),
	Quaternion(-0.003310, -0.128511, -0.003310, 0.991697),
]
## Pose con la que se peso la malla (sacada de messi.glb).
const BIND: Array[Transform3D] = [
	Transform3D(Vector3(1.00241, -0.01692, -0.03077), Vector3(0.01157, 0.98898, -0.16685), Vector3(0.03315, 0.16639, 0.98857), Vector3(-0.00024, 0.48925, -0.00008)),
	Transform3D(Vector3(0.87943, -0.00972, 0.00203), Vector3(0.01088, 0.76562, 0.03339), Vector3(-0.00213, -0.01517, 1.00234), Vector3(-0.00418, 0.22002, -0.00056)),
	Transform3D(Vector3(-0.57472, 0.73395, 0.37025), Vector3(0.60500, 0.50471, -0.06259), Vector3(-0.29543, 0.23717, -0.92873), Vector3(-0.28380, 0.43276, 0.00784)),
	Transform3D(Vector3(0.05888, 0.06640, 0.99909), Vector3(0.73642, 0.46034, -0.07399), Vector3(-0.53331, 0.84913, -0.02501), Vector3(-0.53160, 0.20759, 0.02636)),
	Transform3D(Vector3(0.61738, 0.74802, 0.25569), Vector3(-0.61722, 0.53165, -0.06341), Vector3(-0.22466, -0.14503, 0.96672), Vector3(0.27796, 0.43143, 0.00451)),
	Transform3D(Vector3(0.46192, 0.82581, 0.33275), Vector3(-0.75557, 0.45142, -0.07146), Vector3(-0.23693, -0.24733, 0.94274), Vector3(0.53229, 0.20371, 0.02460)),
	Transform3D(Vector3(-0.99937, 0.05591, -0.05900), Vector3(0.04374, 0.87390, -0.12826), Vector3(0.05181, -0.13390, -0.99234), Vector3(-0.15583, -0.13353, 0.00708)),
	Transform3D(Vector3(-0.98621, 0.16913, -0.07093), Vector3(0.16581, 1.01835, 0.07491), Vector3(0.08207, 0.06008, -0.99786), Vector3(-0.19954, -0.64953, 0.03606)),
	Transform3D(Vector3(-0.99620, 0.00611, -0.11667), Vector3(0.00132, 1.00218, 0.04125), Vector3(0.11682, 0.04081, -0.99536), Vector3(-0.21322, -0.86037, 0.02240)),
	Transform3D(Vector3(0.96810, 0.06788, -0.25331), Vector3(-0.08742, 0.86575, -0.11815), Vector3(0.24201, 0.14320, 0.96254), Vector3(0.13869, -0.13540, 0.00938)),
	Transform3D(Vector3(0.95360, 0.17664, -0.25633), Vector3(-0.16091, 1.01849, 0.08941), Vector3(0.26748, -0.04255, 0.96577), Vector3(0.19585, -0.64883, 0.03262)),
	Transform3D(Vector3(0.99149, 0.05176, -0.14261), Vector3(-0.04324, 1.00015, 0.06240), Vector3(0.14542, -0.05554, 0.99087), Vector3(0.20717, -0.86007, 0.02060)),
]

var _partes: Array[Node3D] = []
var _huesos: Array[int] = []
var _anim: AnimationPlayer = null
var _suave: Array[Quaternion] = []

## Animaciones PS1 que la base reemplaza por su propia carrera.
const CARRERAS := {"we3/run": 1.0, "we3/dribble": 0.85, "we3/sprint": 1.15, "we3/sprint_alt": 1.15}
## Momento del ciclo PS1 en que apoya el pie izquierdo (0 a 1), para mantener el ritmo.
const MANO_IZQ := Vector3(0.626, 0.051, 0.051)
const MANO_DER := Vector3(-0.629, 0.045, 0.050)
const DESFASE := 0.667

func _ready() -> void:
	process_priority = 100  # despues del AnimationPlayer
	for nombre in HUESOS:
		_partes.append(parts_root.get_node(NodePath(nombre)) as Node3D)
		_huesos.append(skeleton.find_bone(nombre))
	_process(0.0)

func _process(delta: float) -> void:
	if _anim == null:
		# El AnimationPlayer esta en la raiz del modelo, encima de PlayerRoot
		var lista := parts_root.get_parent().find_children("*", "AnimationPlayer", true, false)
		if not lista.is_empty():
			_anim = lista[0]
	var corre := _anim != null and CARRERAS.has(_anim.current_animation)
	var objetivo: Array[Quaternion] = []
	if corre:
		var fase := fposmod(_anim.current_animation_position / _anim.current_animation_length - DESFASE, 1.0)
		objetivo = _carrera(fase, CARRERAS[_anim.current_animation])
	else:
		for i in 12:
			objetivo.append((_partes[i].quaternion * CORRECCION[i]).normalized())
	# Transicion suave entre una animacion y otra
	if _suave.is_empty() or delta <= 0.0:
		_suave = objetivo
	else:
		for i in 12:
			_suave[i] = _suave[i].slerp(objetivo[i], 1.0 - exp(-delta * 22.0))
	var giro: Array[Basis] = []
	for i in 12:
		giro.append(Basis(_suave[i]))
	var pos: Array[Vector3] = []
	pos.resize(12)
	pos[1] = _partes[1].position / ESCALA - giro[1] * BIND[1].origin
	for i in ORDEN:
		var p: int = PADRE[i]
		pos[i] = giro[p] * ARTICULACION[i] + pos[p] - giro[i] * ARTICULACION[i]
	# Apoyar los pies a la misma altura que el jugador PS1
	var tobillo := minf((giro[8] * ARTICULACION[8] + pos[8]).y, (giro[11] * ARTICULACION[11] + pos[11]).y)
	var suelo := (minf(_partes[8].position.y, _partes[11].position.y) - ALTO_TOBILLO) / ESCALA
	if corre:
		# Pie de apoyo en el cesped, con un pequeno salto entre pasos
		var t2 := _anim.current_animation_position / _anim.current_animation_length - DESFASE
		suelo = ALTO_TOBILLO / ESCALA + 0.05 * absf(sin(TAU * t2))
	var subir := Vector3(0.0, suelo - tobillo, 0.0)
	for i in 12:
		var piel := Transform3D(giro[i] * ESCALA, (pos[i] + subir) * ESCALA)
		var t := piel * BIND[i]
		skeleton.set_bone_pose_position(_huesos[i], t.origin)
		skeleton.set_bone_pose_rotation(_huesos[i], t.basis.get_rotation_quaternion())
		skeleton.set_bone_pose_scale(_huesos[i], t.basis.get_scale())

## Giro que lleva un hueso de la pose del modelo a colgar recto hacia abajo.
func _abajo(hueso: int, fin: Vector3) -> Quaternion:
	return Quaternion((fin - ARTICULACION[hueso]).normalized(), Vector3.DOWN)

## Flexion en grados: positivo = hacia delante.
func _flex(grados: float) -> Quaternion:
	return Quaternion(Vector3.RIGHT, deg_to_rad(-grados))

func _pico(u: float, centro: float, ancho: float) -> float:
	var d := fposmod(u - centro + 0.5, 1.0) - 0.5
	return exp(-pow(d / ancho, 2.0))

## Ciclo de carrera propio. u = 0 es el apoyo del pie izquierdo.
func _carrera(u: float, fuerza: float) -> Array[Quaternion]:
	var q: Array[Quaternion] = []
	q.resize(12)
	var giro_torso := Quaternion(Vector3.UP, deg_to_rad(7.0 * fuerza * cos(TAU * u)))
	q[1] = giro_torso * _flex(-11.0 * fuerza)
	q[0] = _flex(-3.0)
	# [muslo, pantorrilla, pie, brazo, antebrazo, desfase, lado]
	for l in [[9, 10, 11, 4, 5, 0.0, 1.0], [6, 7, 8, 2, 3, 0.5, -1.0]]:
		var v := fposmod(u + l[5], 1.0)
		var cadera := 12.0 + 32.0 * fuerza * cos(TAU * v)
		var rodilla := 14.0 + 24.0 * _pico(v, 0.15, 0.12) + 82.0 * fuerza * _pico(v, 0.66, 0.17)
		var tibia := cadera - rodilla
		q[l[0]] = _flex(cadera) * _abajo(l[0], ARTICULACION[l[1]])
		q[l[1]] = _flex(tibia) * _abajo(l[1], ARTICULACION[l[2]])
		q[l[2]] = _flex(tibia * 0.6)
		var hombro := -6.0 - 32.0 * fuerza * cos(TAU * v)
		var abrir := Quaternion(Vector3.BACK, deg_to_rad(9.0 * l[6]))
		var mano: Vector3 = MANO_IZQ if l[6] > 0.0 else MANO_DER
		q[l[3]] = abrir * _flex(hombro) * _abajo(l[3], ARTICULACION[l[4]])
		q[l[4]] = abrir * _flex(hombro + 75.0) * _abajo(l[4], mano)
	return q
