extends RefCounted
## Animaciones PROVISIONALES de la intro (caminar, dar la mano, saludar, aplaudir, brazos cruzados).
## Se generan por codigo a partir de la pose de pie anim_073 y se agregan a la libreria "we3".
## Para reemplazar una por una animacion real: cambia OVERRIDES con la ruta de tu .gltf.

const BASE_POSE := "res://assets/3d/animations/anim_073_20f.gltf"

## "nombre": "res://ruta/a/tu_animacion.gltf"  (mismo esqueleto de 12 piezas)
const OVERRIDES := {
	"intro_stand": "",
	"intro_walk": "",
	"intro_handshake": "",
	"intro_wave": "",
	"intro_clap": "",
	"intro_arms": "",
}

const PARTS := ["00_Head", "01_Torso", "02_R_UpperArm", "03_R_Forearm", "04_L_UpperArm", "05_L_Forearm",
	"06_R_Thigh", "07_R_Shin", "08_R_Foot", "09_L_Thigh", "10_L_Shin", "11_L_Foot"]
const KEYS := 24

static func ensure() -> void:
	var lib := PlayerAnimCache.get_library()
	if lib.has_animation("intro_stand"):
		return
	var base := _load_pose(BASE_POSE)
	if base.is_empty():
		return
	var lengths := {"intro_stand": 2.4, "intro_walk": 1.1, "intro_handshake": 0.8, "intro_wave": 1.0, "intro_clap": 0.5, "intro_arms": 2.4}
	for anim_name: String in lengths:
		var custom: String = OVERRIDES.get(anim_name, "")
		var anim: Animation = null
		if custom != "" and ResourceLoader.exists(custom):
			anim = _load_animation(custom)
		if anim == null:
			anim = _build(anim_name, lengths[anim_name], base)
		anim.loop_mode = Animation.LOOP_LINEAR
		lib.add_animation(anim_name, anim)

static func _load_animation(path: String) -> Animation:
	var inst := (load(path) as PackedScene).instantiate()
	var ap := PlayerAnimCache._find_anim_player(inst)
	var out: Animation = null
	if ap != null and not ap.get_animation_list().is_empty():
		out = ap.get_animation(ap.get_animation_list()[0]).duplicate(true)
		PlayerAnimCache._add_missing_tracks(out, ap.get_node(ap.root_node))
		PlayerAnimCache._smooth_animation_tracks(out)
	inst.free()
	return out

## {pieza: [posicion, rotacion]} del primer cuadro
static func _load_pose(path: String) -> Dictionary:
	var anim := _load_animation(path)
	var out := {}
	if anim == null:
		return out
	for part: String in PARTS:
		var np := NodePath("PlayerRoot/" + part)
		var p := anim.find_track(np, Animation.TYPE_POSITION_3D)
		var r := anim.find_track(np, Animation.TYPE_ROTATION_3D)
		if p < 0 or r < 0:
			return {}
		out[part] = [anim.track_get_key_value(p, 0), anim.track_get_key_value(r, 0)]
	return out

static func _build(anim_name: String, length: float, base: Dictionary) -> Animation:
	var anim := Animation.new()
	anim.length = length
	var tracks := {}
	for part: String in PARTS:
		var p := anim.add_track(Animation.TYPE_POSITION_3D)
		anim.track_set_path(p, NodePath("PlayerRoot/" + part))
		var r := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(r, NodePath("PlayerRoot/" + part))
		tracks[part] = [p, r]
	for k in range(KEYS):
		var t := length * k / KEYS
		var pose := _pose(anim_name, TAU * k / KEYS, base)
		for part: String in PARTS:
			anim.position_track_insert_key(tracks[part][0], t, pose[part][0])
			anim.rotation_track_insert_key(tracks[part][1], t, pose[part][1])
	return anim

## Gira las piezas "parts" alrededor de la articulacion de la primera
static func _bend(pose: Dictionary, parts: Array, joint: Vector3, rot: Basis) -> void:
	var root: Array = pose[parts[0]]
	var pivot: Vector3 = (root[0] as Vector3) + (root[1] as Quaternion) * joint
	for part: String in parts:
		var p: Vector3 = pose[part][0]
		var q: Quaternion = pose[part][1]
		pose[part] = [pivot + rot * (p - pivot), (rot.get_rotation_quaternion() * q).normalized()]

## pitch < 0 = hacia adelante, yaw = hacia los lados, roll = abrir el brazo
static func _rot(pitch: float, yaw: float = 0.0, roll: float = 0.0) -> Basis:
	return Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, roll) * Basis(Vector3.RIGHT, pitch)

static func _arm(pose: Dictionary, right: bool, shoulder: Basis, elbow: Basis) -> void:
	var upper := "02_R_UpperArm" if right else "04_L_UpperArm"
	var fore := "03_R_Forearm" if right else "05_L_Forearm"
	_bend(pose, [upper, fore], Vector3(0.0, 0.12, 0.0), shoulder)
	_bend(pose, [fore], Vector3(0.0, 0.19, 0.0), elbow)

static func _pose(anim_name: String, ph: float, base: Dictionary) -> Dictionary:
	var pose := base.duplicate(true)
	match anim_name:
		"intro_stand":
			var breath := sin(ph) * 0.006
			for part in ["00_Head", "01_Torso", "02_R_UpperArm", "03_R_Forearm", "04_L_UpperArm", "05_L_Forearm"]:
				pose[part][0] += Vector3(0.0, breath, 0.0)
		"intro_walk":
			var s := sin(ph)
			var c := cos(ph)
			for side in [["06_R_Thigh", "07_R_Shin", "08_R_Foot", 1.0], ["09_L_Thigh", "10_L_Shin", "11_L_Foot", -1.0]]:
				var m: float = side[3]
				_bend(pose, [side[0], side[1], side[2]], Vector3(0.0, 0.21, 0.0), _rot(-0.42 * s * m))
				_bend(pose, [side[1], side[2]], Vector3(0.0, 0.2, 0.0), _rot(0.75 * maxf(0.0, c * m)))
			_arm(pose, true, _rot(0.32 * s), _rot(-0.15))
			_arm(pose, false, _rot(-0.32 * s), _rot(-0.15))
			for part: String in PARTS:
				pose[part][0] += Vector3(0.0, absf(c) * 0.025 - 0.01, 0.0)
		"intro_handshake":
			_arm(pose, true, _rot(-0.55, 0.30), _rot(-0.70 + sin(ph * 2.0) * 0.14))
		"intro_wave":
			_arm(pose, true, _rot(0.0, 0.0, -2.3), _rot(0.0, 0.0, -0.45 + sin(ph) * 0.4))
		"intro_clap":
			var open := 0.55 + 0.3 * (0.5 + 0.5 * sin(ph))
			_arm(pose, true, _rot(-0.55, open), _rot(-0.95, 0.25))
			_arm(pose, false, _rot(-0.55, -open), _rot(-0.95, -0.25))
		"intro_arms":
			_arm(pose, true, _rot(-0.15, 0.35), _rot(-1.25, 1.15))
			_arm(pose, false, _rot(-0.15, -0.35), _rot(-1.05, -1.15))
	return pose
