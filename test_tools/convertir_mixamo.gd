extends SceneTree
## Convierte las animaciones de Mixamo (assets/3d/mixamo/*.fbx) para el jugador.
## Si la animacion se hizo con los huesos de este modelo, sus giros se copian tal cual.
## Si viene de otro personaje, se adapta. En ambos casos se le quita el avance.
##
## Para una animacion nueva:
##   1. Descargala de Mixamo (FBX, "Without Skin") y guardala en assets/3d/mixamo/
##      con el nombre de la accion: shoot.fbx, pass.fbx, tackle.fbx, header.fbx, idle.fbx...
##   2. Abre Godot una vez para que la importe.
##   3. Corre:  godot --headless -s test_tools/convertir_mixamo.gd

const CARPETA := "res://assets/3d/mixamo/"
const OUT := "res://assets/3d/players/messi_moderno/anims/"
const MODELO := "res://assets/3d/players/messi_moderno/messi_moderno.glb"
## Archivos que generan varias acciones: [accion, inclinacion del tronco en grados]
const ESPECIALES := {
	"Running": [["run", 0.0], ["sprint", 0.0], ["dribble", 0.0]],
	"Standard_Run": [],  # la carrera anterior, ya no se usa
}
## Huesos de piernas y brazos: hueso -> su hijo (para igualar la apertura en reposo)
const HIJOS := {"LeftArm": "LeftForeArm", "LeftForeArm": "LeftHand", "RightArm": "RightForeArm",
	"RightForeArm": "RightHand", "LeftUpLeg": "LeftLeg", "LeftLeg": "LeftFoot",
	"RightUpLeg": "RightLeg", "RightLeg": "RightFoot"}
const PIES := ["LeftFoot", "RightFoot", "LeftToeBase", "RightToeBase"]

func _init() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	for archivo in DirAccess.get_files_at(CARPETA):
		if archivo.get_extension().to_lower() != "fbx":
			continue
		var nombre := archivo.get_basename()
		for salida: Array in ESPECIALES.get(nombre, [[nombre.to_snake_case(), 0.0]]):
			_convertir(CARPETA + archivo, salida[0], salida[1])
	quit()

## Devuelve [escena, esqueleto, transformacion del esqueleto, {nombre sin prefijo: indice}]
func _cargar(path: String) -> Array:
	var escena: Node3D = load(path).instantiate()
	var sk: Skeleton3D = escena.find_children("*", "Skeleton3D", true, false)[0]
	var x := sk.transform
	var p := sk.get_parent()
	while p != escena:
		x = p.transform * x
		p = p.get_parent()
	var huesos := {}
	var prefijo := RegEx.create_from_string("^mixamorig\\d*[_:]")
	for i in sk.get_bone_count():
		huesos[prefijo.sub(sk.get_bone_name(i), "")] = i
	return [escena, sk, x, huesos]

func _pose(sk: Skeleton3D, x: Transform3D, anim: Animation, pistas: Dictionary, t: float) -> Array[Transform3D]:
	var global: Array[Transform3D] = []
	for i in sk.get_bone_count():
		var local := sk.get_bone_rest(i)
		var nombre := sk.get_bone_name(i)
		if pistas[Animation.TYPE_ROTATION_3D].has(nombre):
			local.basis = Basis(anim.rotation_track_interpolate(pistas[Animation.TYPE_ROTATION_3D][nombre], t))
		if pistas[Animation.TYPE_POSITION_3D].has(nombre):
			local.origin = anim.position_track_interpolate(pistas[Animation.TYPE_POSITION_3D][nombre], t)
		var p := sk.get_bone_parent(i)
		global.append((global[p] if p >= 0 else x) * local)
	return global

func _convertir(path: String, accion: String, inclinacion: float) -> void:
	var a := _cargar(path)
	var b := _cargar(MODELO)
	var src: Skeleton3D = a[1]
	var dst: Skeleton3D = b[1]
	var ap: AnimationPlayer = a[0].find_children("*", "AnimationPlayer", true, false)[0]
	var anim := ap.get_animation(ap.get_animation_list()[0])
	var pistas := {Animation.TYPE_ROTATION_3D: {}, Animation.TYPE_POSITION_3D: {}}
	for k in anim.get_track_count():
		if pistas.has(anim.track_get_type(k)):
			pistas[anim.track_get_type(k)][str(anim.track_get_path(k).get_concatenated_subnames())] = k

	var reposo_src: Array[Transform3D] = []
	for i in src.get_bone_count():
		reposo_src.append(a[2] * src.get_bone_global_rest(i))
	var out := Animation.new()
	out.length = anim.length
	var ruta := str(b[0].get_path_to(dst)) + ":"
	var pistas_out := {}
	for hueso: String in b[3]:
		if a[3].has(hueso) and not hueso.ends_with("_End"):
			var t := out.add_track(Animation.TYPE_ROTATION_3D)
			out.track_set_path(t, ruta + dst.get_bone_name(b[3][hueso]))
			pistas_out[b[3][hueso]] = t

	# El modelo puede estar parado con las piernas o brazos algo mas abiertos que Mixamo
	var ajuste := {}
	for hueso: String in HIJOS:
		var hijo: String = HIJOS[hueso]
		var mio: Vector3 = (b[2] * dst.get_bone_global_rest(b[3][hijo])).origin - (b[2] * dst.get_bone_global_rest(b[3][hueso])).origin
		var suyo: Vector3 = reposo_src[a[3][hijo]].origin - reposo_src[a[3][hueso]].origin
		ajuste[hueso] = Basis(Quaternion(mio.normalized(), suyo.normalized()))
	for hueso: String in b[3]:
		for lado in ["Left", "Right"]:
			if hueso.begins_with(lado + "Hand"):
				ajuste[hueso] = ajuste[lado + "ForeArm"]

	# Mismo esqueleto = cada hueso mide lo mismo (salvo la escala del modelo)
	var cadera: int = b[3]["Hips"]
	var cadera_src: int = a[3]["Hips"]
	var reposo_cadera: Vector3 = (b[2] * dst.get_bone_global_rest(cadera)).origin
	var escala := reposo_cadera.y / reposo_src[cadera_src].origin.y
	var proporciones: Array[float] = []
	for hueso: String in ["LeftLeg", "LeftFoot", "LeftForeArm", "LeftHand", "Spine2", "Head"]:
		var i: int = b[3][hueso]
		var j: int = a[3][hueso]
		var mio: float = (b[2] * dst.get_bone_global_rest(i)).origin.distance_to((b[2] * dst.get_bone_global_rest(dst.get_bone_parent(i))).origin)
		var suyo: float = reposo_src[j].origin.distance_to(reposo_src[src.get_bone_parent(j)].origin)
		proporciones.append(mio / suyo)
	var mismo: bool = proporciones.max() - proporciones.min() < 0.02
	if mismo:
		escala = proporciones[0]
	var cuadros := maxi(1, int(round(anim.length * 30.0)))
	var posiciones: Array[Vector3] = []
	var mas_bajo := INF
	for f in cuadros + 1:
		var tiempo := anim.length * f / cuadros
		var pose := _pose(src, a[2], anim, pistas, tiempo)
		var global: Array[Transform3D] = []
		for i in dst.get_bone_count():
			var p := dst.get_bone_parent(i)
			var pg: Transform3D = global[p] if p >= 0 else b[2]
			var g := pg * dst.get_bone_rest(i)
			var nombre: String = b[3].find_key(i)
			if a[3].has(nombre):
				var j: int = a[3][nombre]
				var giro := pose[j].basis.orthonormalized() * reposo_src[j].basis.orthonormalized().inverse()
				if nombre in ["Spine", "Spine1", "Spine2", "Neck", "Head"]:
					giro = Basis(Vector3.RIGHT, deg_to_rad(inclinacion)) * giro
				g.basis = giro * ajuste.get(nombre, Basis.IDENTITY) * (b[2] * dst.get_bone_global_rest(i)).basis.orthonormalized()
				if mismo:
					g.basis = pose[j].basis.orthonormalized()
					if nombre in ["Spine", "Spine1", "Spine2", "Neck", "Head"]:
						g.basis = Basis(Vector3.RIGHT, deg_to_rad(inclinacion)) * g.basis
			if i == cadera:
				g.origin = reposo_cadera + (pose[cadera_src].origin - reposo_src[cadera_src].origin) * escala
				if mismo:
					g.origin = pose[cadera_src].origin * escala
				posiciones.append(g.origin)
			if pistas_out.has(i):
				var local := pg.basis.orthonormalized().inverse() * g.basis.orthonormalized()
				out.rotation_track_insert_key(pistas_out[i], tiempo, local.get_rotation_quaternion())
			global.append(g)
		for pie: String in PIES:
			var i: int = b[3][pie]
			mas_bajo = minf(mas_bajo, global[i].origin.y - (b[2] * dst.get_bone_global_rest(i)).origin.y)

	# Sin avanzar solo (el juego mueve al jugador) y con el pie de apoyo sobre el cesped
	var avance := posiciones[-1] - posiciones[0]
	avance.y = 0.0
	var pt := out.add_track(Animation.TYPE_POSITION_3D)
	out.track_set_path(pt, ruta + dst.get_bone_name(cadera))
	for f in posiciones.size():
		var p := posiciones[f] - avance * (float(f) / cuadros) - Vector3(0, mas_bajo, 0)
		out.position_track_insert_key(pt, anim.length * f / cuadros, b[2].affine_inverse() * p)
	print(accion, " <- ", path.get_file(), " mismos_huesos=", mismo, " escala=", escala,
			" velocidad=", avance.length() / anim.length, " m/s error=", ResourceSaver.save(out, OUT + accion + ".res"))
