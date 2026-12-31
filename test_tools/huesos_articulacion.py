"""Agrega a messi_moderno.glb un hueso intermedio en cada codo y rodilla, para que la
articulacion no se aplaste al doblarse. Se corre una sola vez, desde la carpeta del juego:
    python test_tools/huesos_articulacion.py     (necesita numpy)"""
import json, struct
import numpy as np

RUTA = "assets/3d/players/messi_moderno/messi_moderno.glb"
NUEVOS = {"L Knee": "L Calf", "R Knee": "R Calf", "L Elbow": "L ForeArm", "R Elbow": "R ForeArm"}
PADRE = {"L Calf": "L Thigh", "R Calf": "R Thigh", "L ForeArm": "L UpperArm", "R ForeArm": "R UpperArm"}
TIPOS = {5121: np.uint8, 5123: np.uint16, 5126: np.float32}

data = open(RUTA, "rb").read()
n = struct.unpack("<I", data[12:16])[0]
gltf = json.loads(data[20:20 + n])
binario = bytearray(data[28 + n:])
nodos = gltf["nodes"]
indice = {nd.get("name"): i for i, nd in enumerate(nodos)}
if "L Knee" in indice:
    raise SystemExit("El modelo ya tiene los huesos de codo y rodilla.")
skin = gltf["skins"][0]
huesos = [nodos[i]["name"] for i in skin["joints"]]

def vista(i):
    """Arreglo numpy que escribe directo sobre el binario (accesor i)."""
    a = gltf["accessors"][i]
    v = gltf["bufferViews"][a["bufferView"]]
    tipo = TIPOS[a["componentType"]]
    cols = {"VEC4": 4, "MAT4": 16}[a["type"]]
    paso = v.get("byteStride", cols * np.dtype(tipo).itemsize)
    inicio = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    return np.ndarray((a["count"], cols), tipo, buffer=memoryview(binario), offset=inicio,
                      strides=(paso, np.dtype(tipo).itemsize))

matrices = vista(skin["inverseBindMatrices"]).copy()
for nuevo, hueso in NUEVOS.items():
    original = nodos[indice[hueso]]
    nodo = {k: original[k] for k in ("translation", "rotation", "scale") if k in original}
    nodo["name"] = nuevo
    nodos.append(nodo)
    nodos[indice[PADRE[hueso]]].setdefault("children", []).append(len(nodos) - 1)
    skin["joints"].append(len(nodos) - 1)
    matrices = np.vstack([matrices, matrices[huesos.index(hueso)]])

# Reparto de pesos: la parte que compartian los dos huesos pasa al intermedio
hechos = set()
for malla in gltf["meshes"]:
    for p in malla["primitives"]:
        ja, wa = p["attributes"]["JOINTS_0"], p["attributes"]["WEIGHTS_0"]
        if (ja, wa) in hechos:
            continue
        hechos.add((ja, wa))
        J, W = vista(ja), vista(wa)
        uno = 1.0 if W.dtype == np.float32 else np.iinfo(W.dtype).max
        cambiados = 0
        for k, (nuevo, hueso) in enumerate(NUEVOS.items()):
            a, b, c = huesos.index(PADRE[hueso]), huesos.index(hueso), len(huesos) + k
            for v in range(len(J)):
                ia = [s for s in range(4) if J[v, s] == a and W[v, s] > 0]
                ib = [s for s in range(4) if J[v, s] == b and W[v, s] > 0]
                if not ia or not ib:
                    continue
                sa, sb = ia[0], ib[0]
                comun = min(W[v, sa], W[v, sb])
                W[v, sa] -= comun
                W[v, sb] -= comun
                libre = sa if W[v, sa] == 0 else sb
                J[v, libre] = c
                W[v, libre] = min(2 * float(comun), uno)
                cambiados += 1
        print("vertices ajustados:", cambiados)

while len(binario) % 4:
    binario.append(0)
bloque = matrices.astype(np.float32).tobytes()
gltf["bufferViews"].append({"buffer": 0, "byteOffset": len(binario), "byteLength": len(bloque)})
binario += bloque
gltf["accessors"].append({"bufferView": len(gltf["bufferViews"]) - 1, "componentType": 5126,
                          "count": len(matrices), "type": "MAT4"})
skin["inverseBindMatrices"] = len(gltf["accessors"]) - 1
gltf["buffers"][0]["byteLength"] = len(binario)

texto = json.dumps(gltf, separators=(",", ":")).encode()
texto += b" " * (-len(texto) % 4)
with open(RUTA, "wb") as f:
    f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(texto) + len(binario)))
    f.write(struct.pack("<I4s", len(texto), b"JSON") + texto)
    f.write(struct.pack("<I4s", len(binario), b"BIN\0") + binario)
print("listo")
