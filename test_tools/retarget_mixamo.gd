extends SceneTree
## Pasa una animacion de Mixamo al esqueleto de messi_moderno.
## Uso: godot --headless -s test_tools/retarget_mixamo.gd

const SRC := "res://assets/3d/mixamo/Standard_Run.fbx"
const OUT := "res://assets/3d/players/messi_moderno/anims/"
# hueso nuestro: [hueso Mixamo, hijo nuestro, hijo Mixamo]  (hijos solo en brazos y piernas)
const MAP := {
	"Pelvis": ["Hips"], "Spine": ["Spine"], "Spine1": ["Spine2"], "Neck": ["Neck"], "Head": ["Head"],
	"L Clavicle": ["LeftShoulder", "L UpperArm", "LeftArm"], "R Clavicle": ["RightShoulder", "R UpperArm", "RightArm"],
	"L UpperArm": ["LeftArm", "L ForeArm", "LeftForeArm"], "R UpperArm": ["RightArm", "R ForeArm", "RightForeArm"],
	"L ForeArm": ["LeftForeArm", "L Hand", "LeftHand"], "R ForeArm": ["RightForeArm", "R Hand", "RightHand"],
	"L Hand": ["LeftHand", "L Finger", "LeftHandMiddle1"], "R Hand": ["RightHand", "R Finger", "RightHandMiddle1"],
	"L Thigh": ["LeftUpLeg", "L Calf", "LeftLeg"], "R Thigh": ["RightUpLeg", "R Calf", "RightLeg"],
	"L Calf": ["LeftLeg", "L Foot", "LeftFoot"], "R Calf": ["RightLeg", "R Foot", "RightFoot"],
	"L Foot": ["LeftFoot"], "R Foot": ["RightFoot"], "L Toe0": ["LeftToeBase"], "R Toe0": ["RightToeBase"],
}

var src: Skeleton3D
var dst: Skeleton3D
var anim: Animation
var up: Transform3D   # del esqueleto a la raiz del modelo
var prefix := ""

func _bone(n: String) -> int:
	return src.find_bone(prefix + n)

## Transformacion global de un hueso de Mixamo en el instante t (t < 0 = reposo).
func _src(i: int, t: float) -> Transform3D:
	var local := src.get_bone_rest(i)
	if t >= 0.0:
		var path := ""
		for k in anim.get_track_count():
			if str(anim.track_get_path(k).get_concatenated_subnames()) == src.get_bone_name(i):
				if anim.track_get_type(k) == Animation.TYPE_ROTATION_3D:
					local.basis = Basis(anim.rotation_track_interpolate(k, t))
				elif anim.track_get_type(k) == Animation.TYPE_POSITION_3D:
					local.origin = anim.position_track_interpolate(k, t)
	var p := src.get_bone_parent(i)
	return (_src(p, t) * local) if p >= 0 else local

func _skeleton(path: String) -> Array:
	var n: Node3D = load(path).instantiate()
	var s: Skeleton3D = n.find_children("*", "Skeleton3D", true, false)[0]
	var x := s.transform
	var p := s.get_parent()
	while p != n:
		x = p.transform * x
		p = p.get_parent()
	return [s, x, n]

func _init() -> void:
	var a := _skeleton(SRC)
	var b := _skeleton("res://assets/3d/players/messi_moderno/messi_moderno.glb")
	src = a[0]
	dst = b[0]
	up = b[1]
	var ap: AnimationPlayer = a[2].find_children("*", "AnimationPlayer", true, false)[0]
	anim = ap.get_animation(ap.get_animation_list()[0])
	prefix = src.get_bone_name(0).trim_suffix("Hips")
	for spec in [["run", 0.0], ["sprint", 6.0], ["dribble", 2.0]]:
		_bake(spec[0], spec[1], a[1])
	quit()

func _bake(name: String, lean: float, sx: Transform3D) -> void:
	var out := Animation.new()
	out.length = anim.length
	out.loop_mode = Animation.LOOP_LINEAR
	var tracks := {}
	for bone: String in MAP:
		var t := out.add_track(Animation.TYPE_ROTATION_3D)
		out.track_set_path(t, "Messi/Skeleton3D:" + bone)
		tracks[bone] = t
	var pelvis := dst.find_bone("Pelvis")
	var pt := out.add_track(Animation.TYPE_POSITION_3D)
	out.track_set_path(pt, "Messi/Skeleton3D:Pelvis")
	var sq := sx.basis.orthonormalized()
	var dq := up.basis.orthonormalized()
	var hips := _bone("Hips")
	var ratio := (up * dst.get_bone_global_rest(pelvis)).origin.y / (sx * _src(hips, -1.0)).origin.y
	var steps := int(round(anim.length * 30.0))
	var positions: Array[Vector3] = []
	var lowest := INF
	for f in steps:
		var time := anim.length * f / steps
		var global: Array[Transform3D] = []
		for i in dst.get_bone_count():
			var parent := dst.get_bone_parent(i)
			var pg: Transform3D = global[parent] if parent >= 0 else up
			var g := pg * dst.get_bone_rest(i)
			var bone := dst.get_bone_name(i)
			if MAP.has(bone):
				var m: Array = MAP[bone]
				var s := _bone(m[0])
				var rest := sq * _src(s, -1.0).basis.orthonormalized()
				var pose := sq * _src(s, time).basis.orthonormalized()
				var align := Basis.IDENTITY
				if m.size() > 1 and _bone(m[2]) >= 0:
					var mine := ((up * dst.get_bone_global_rest(dst.find_bone(m[1]))).origin - (up * dst.get_bone_global_rest(i)).origin).normalized()
					var theirs := (sx.basis * (_src(_bone(m[2]), -1.0).origin - _src(s, -1.0).origin)).normalized()
					align = Basis(Quaternion(mine, theirs))
				var turn := pose * rest.inverse()
				if bone in ["Spine", "Spine1", "Neck", "Head"]:
					turn = Basis(Vector3.RIGHT, deg_to_rad(lean)) * turn
				var world := turn * align * (dq * dst.get_bone_global_rest(i).basis.orthonormalized())
				g.basis = world.orthonormalized().scaled_local(g.basis.get_scale())
				if i == pelvis:
					var moved := sx * _src(hips, time).origin - sx * _src(hips, -1.0).origin
					g.origin = up * dst.get_bone_global_rest(i).origin + Vector3(moved.x, moved.y, 0.0) * ratio
					positions.append(g.origin)
				var local := pg.basis.orthonormalized().inverse() * g.basis.orthonormalized()
				out.rotation_track_insert_key(tracks[bone], time, local.get_rotation_quaternion())
			global.append(g)
		for foot in ["L Foot", "R Foot", "L Toe0", "R Toe0"]:
			var i := dst.find_bone(foot)
			lowest = minf(lowest, global[i].origin.y - (up * dst.get_bone_global_rest(i)).origin.y)
	# Pie de apoyo sobre el cesped, sin avanzar solo (el juego mueve al jugador)
	for f in positions.size():
		out.position_track_insert_key(pt, anim.length * f / steps, up.affine_inverse() * (positions[f] - Vector3(0, lowest, 0)))
	print(name, " ", ResourceSaver.save(out, OUT + name + ".res"), " cuadros=", steps, " ajuste=", lowest)
