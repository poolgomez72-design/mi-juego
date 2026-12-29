class_name CineAnims
extends RefCounted
## Animaciones de la intro creadas por codigo sobre los 12 huesos del modelo WE3.
## Cada pose son angulos en grados. Se agregan a la libreria "we3" como "cine_*".
## hombro: [adelante, abrir, giro, codo]   pierna: [cadera adelante, rodilla, abrir]

const PARTS := ["00_Head","01_Torso","02_R_UpperArm","03_R_Forearm","04_L_UpperArm","05_L_Forearm",
	"06_R_Thigh","07_R_Shin","08_R_Foot","09_L_Thigh","10_L_Shin","11_L_Foot"]

static func install(lib: AnimationLibrary) -> void:
	if lib.has_animation("cine_walk"):
		return
	var paths := {}
	var idle := lib.get_animation("idle")
	for t in idle.get_track_count():
		var p := str(idle.track_get_path(t))
		paths[p.get_file()] = p
	var list := {"walk": 1.8, "walk_shake": 1.8, "stand": 4.0, "anthem": 4.0, "crossed": 4.0, "behind": 4.0,
		"shake": 1.2, "clap": 0.7, "wave": 1.0, "look": 5.0, "warmup": 1.6, "stretch": 3.0, "huddle": 2.0, "jog": 0.9, "legs": 2.4}
	for n in list:
		lib.add_animation("cine_" + n, _bake(n, list[n], paths))

static func _pose(n: String, u: float) -> Dictionary:
	var w := u * TAU
	var b := sin(w)
	var d := {"y": 0.004 * b, "lean": 3.0 + 0.8 * b, "twist": 0.0, "head": [0.0, 0.0],
		"ra": [2.0, 9.0, 0.0, 12.0], "la": [2.0, 9.0, 0.0, 12.0], "rl": [0.0, 2.0, 5.0], "ll": [0.0, 2.0, 5.0]}
	match n:
		"walk", "walk_shake":
			d.y = 0.025 * cos(2.0 * w) - 0.02
			d.lean = 5.0
			d.twist = 5.0 * b
			d.rl = [30.0 * b + 5.0, 14.0 + 66.0 * pow(maxf(0.0, cos(w)), 2.0), 5.0]
			d.ll = [-30.0 * b + 5.0, 14.0 + 66.0 * pow(maxf(0.0, -cos(w)), 2.0), 5.0]
			d.ra = [-18.0 * b, 8.0, 0.0, 18.0 - 8.0 * b]
			d.la = [18.0 * b, 8.0, 0.0, 18.0 + 8.0 * b]
			if n == "walk_shake":
				d.ra = [38.0 + 5.0 * sin(3.0 * w), 4.0, 15.0, 45.0]
				d.head = [20.0, 4.0]
		"jog":
			d.y = 0.05 * absf(cos(w))
			d.lean = 8.0
			d.rl = [58.0 * maxf(0.0, b), 8.0 + 90.0 * maxf(0.0, b), 5.0]
			d.ll = [58.0 * maxf(0.0, -b), 8.0 + 90.0 * maxf(0.0, -b), 5.0]
			d.ra = [-28.0 * b + 8.0, 10.0, 0.0, 80.0]
			d.la = [28.0 * b + 8.0, 10.0, 0.0, 80.0]
		"legs":
			# soltar piernas: talon al gluteo, una y otra
			var r := pow(maxf(0.0, b), 0.7)
			var l := pow(maxf(0.0, -b), 0.7)
			d.rl = [-8.0 * r, 8.0 + 115.0 * r, 5.0]
			d.ll = [-8.0 * l, 8.0 + 115.0 * l, 5.0]
			d.ra = [-15.0 * r, 16.0, 0.0, 15.0]
			d.la = [-15.0 * l, 16.0, 0.0, 15.0]
			d.head = [14.0 * sin(w * 2.0), 6.0]
		"anthem":
			d.ra = [12.0, 12.0, 78.0, 128.0]
			d.head = [0.0, -5.0]
		"crossed":
			d.ra = [28.0, 14.0, 82.0, 108.0]
			d.la = [34.0, 14.0, -82.0, 104.0]
			d.head = [6.0 * b, 0.0]
		"behind":
			d.ra = [-12.0, 7.0, 20.0, 22.0]
			d.la = [-12.0, 7.0, -20.0, 22.0]
			d.head = [10.0 * b, 0.0]
		"shake":
			d.lean = 8.0
			d.ra = [40.0 + 9.0 * sin(3.0 * w), 3.0, 18.0, 42.0]
			d.head = [15.0, 8.0]
		"clap":
			var c := 22.0 * absf(b)
			d.ra = [118.0, 20.0, 25.0 + c, 40.0]
			d.la = [118.0, 20.0, -25.0 - c, 40.0]
			d.head = [0.0, -8.0]
		"wave":
			d.ra = [20.0, 150.0 + 14.0 * b, 0.0, 25.0 + 20.0 * b]
		"look":
			d.head = [38.0 * b, 6.0 * maxf(0.0, sin(2.0 * w))]
			d.twist = 8.0 * b
			d.rl = [2.0, 4.0, 7.0 + 2.0 * b]
		"warmup":
			var s := absf(sin(w))
			d.y = 0.16 * s
			d.ra = [10.0, 20.0 + 130.0 * s, 0.0, 20.0]
			d.la = [10.0, 20.0 + 130.0 * s, 0.0, 20.0]
			d.rl = [8.0 * s, 25.0 * (1.0 - s), 5.0 + 10.0 * s]
			d.ll = [8.0 * s, 25.0 * (1.0 - s), 5.0 + 10.0 * s]
		"stretch":
			var k := 0.5 - 0.5 * cos(w)
			d.ra = [-10.0 * k, 12.0, 0.0, 10.0]
			d.ll = [70.0 * k, 110.0 * k, 4.0]
			d.head = [0.0, 18.0 * k]
		"huddle":
			d.lean = 28.0 + 3.0 * b
			d.ra = [30.0, 72.0, 20.0, 35.0]
			d.la = [30.0, 72.0, -20.0, 35.0]
			d.rl = [12.0, 24.0, 10.0]
			d.ll = [12.0, 24.0, 10.0]
			d.y = -0.04 + 0.015 * b
	return d

static func _rx(a: float) -> Basis:
	return Basis(Vector3.RIGHT, deg_to_rad(a))
static func _ry(a: float) -> Basis:
	return Basis(Vector3.UP, deg_to_rad(a))
static func _rz(a: float) -> Basis:
	return Basis(Vector3.BACK, deg_to_rad(a))

## Union del brazo con el torso: medio ancho y altura del hombro.
const SHOULDER_X := 0.222
const SHOULDER_Y := 0.232

## Cinematica directa: de angulos a posicion y rotacion de cada pieza (+Z adelante, derecha = -X).
static func _solve(d: Dictionary) -> Array:
	var out: Array = []
	out.resize(12)
	var flip := _ry(180.0)
	var pelvis := Vector3(0.0, 1.07 + d.y, 0.0)
	var bt: Basis = _ry(d.twist) * _rx(d.lean)
	var torso: Vector3 = pelvis + bt * Vector3(0, 0.16, 0)
	var neck: Vector3 = torso + bt * Vector3(0, 0.28, 0)
	var bh := _ry(d.head[0]) * _rx(d.head[1])
	out[0] = [neck + bh * Vector3(0, 0.055, 0.01), bh]
	out[1] = [torso, bt]
	for side in [-1.0, 1.0]:
		var right: bool = side < 0.0
		var a: Array = d.ra if right else d.la
		var i := 2 if right else 4
		var bu: Basis = bt * _rx(-a[0]) * _rz(side * a[1]) * _ry(a[2])
		var bf: Basis = bu * _rx(-a[3])
		var sh: Vector3 = torso + bt * Vector3(side * SHOULDER_X, SHOULDER_Y, 0)
		var fix := flip if right else Basis.IDENTITY
		out[i] = [sh + bu * Vector3(side * 0.038, -0.14, 0), bu * fix]
		out[i + 1] = [sh + bu * Vector3(0, -0.30, 0) + bf * Vector3(0, -0.205, 0), bf * fix]
		var l: Array = d.rl if right else d.ll
		var j := 6 if right else 9
		var bth: Basis = _rx(-l[0]) * _rz(side * l[2])
		var bs: Basis = bth * _rx(l[1])
		var hip := pelvis + Vector3(side * 0.135, 0, 0)
		var knee: Vector3 = hip + bth * Vector3(0, -0.53, 0)
		out[j] = [hip + bth * Vector3(0, -0.295, 0), bth * fix]
		out[j + 1] = [knee + bs * Vector3(0, -0.22, 0), bs * fix]
		var pitch: float = clampf(l[1] - l[0], -25.0, 40.0)
		out[j + 2] = [knee + bs * Vector3(0, -0.45, 0), _rx(pitch) * fix]
	return out

static func _bake(n: String, length: float, paths: Dictionary) -> Animation:
	var anim := Animation.new()
	anim.length = length
	anim.loop_mode = Animation.LOOP_LINEAR
	var tracks: Array = []
	for part in PARTS:
		var tp := anim.add_track(Animation.TYPE_POSITION_3D)
		var tr := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(tp, paths[part])
		anim.track_set_path(tr, paths[part])
		tracks.append([tp, tr])
	var frames := int(length * 30.0)
	for f in frames:
		var pose := _solve(_pose(n, float(f) / frames))
		for i in 12:
			var time := length * f / frames
			anim.position_track_insert_key(tracks[i][0], time, pose[i][0])
			anim.rotation_track_insert_key(tracks[i][1], time, (pose[i][1] as Basis).get_rotation_quaternion())
	return anim
