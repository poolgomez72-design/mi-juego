extends SkeletonModifier3D
## Gira los huesos de codo y rodilla a la mitad del angulo, despues de la animacion.
## Los huesos se crean con test_tools/huesos_articulacion.py

const PARES := {"L Knee": "L Calf", "R Knee": "R Calf", "L Elbow": "L ForeArm", "R Elbow": "R ForeArm"}
## Cuanto se ensancha la articulacion doblada para no verse delgada (0 = nada).
const VOLUMEN := 0.5

func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	for medio: String in PARES:
		var i := sk.find_bone(medio)
		var j := sk.find_bone(PARES[medio])
		if i < 0 or j < 0:
			continue
		var reposo := sk.get_bone_rest(j).basis.get_rotation_quaternion()
		var pose := sk.get_bone_pose_rotation(j)
		var giro := minf(reposo.angle_to(pose), deg_to_rad(120.0))
		sk.set_bone_pose_position(i, sk.get_bone_pose_position(j))
		sk.set_bone_pose_rotation(i, reposo.slerp(pose, 0.5))
		var ancho := 1.0 + (1.0 / cos(giro * 0.5) - 1.0) * VOLUMEN
		sk.set_bone_pose_scale(i, Vector3(1.0, ancho, 1.0))
