# Genera assets/models/diablero.glb (Blender 5.x, en fondo):
#   blender -b -P assets/models/src/diablero_gen.py
#   blender -b -P assets/models/src/diablero_gen.py -- --preview C:/carpeta   (además renderiza 2 PNG de vista previa)
# Diablero de la Central de Abastos empujando su diablito con rejas de jitomate, naranja y limón.
# Corre hacia -X de Blender: el diablito queda del lado -X y el señor detrás (+X).
# Origen: a ras del piso, centrado bajo todo el conjunto. Dos objetos: "diablero_cuerpo" y "diablero_diablito".
import bpy, bmesh, math, os, sys
import mathutils
from mathutils import Vector as V, Matrix

TILT = math.radians(38)      # inclinación del diablito hacia atrás (sobre sus ruedas)
LEAN = math.radians(28)      # inclinación del torso hacia adelante
AXLE = V((0.13, 0.0, 0.30))  # eje de las ruedas (coordenadas del diablito sin inclinar)
WR = 0.30                    # radio de rueda
RAIL_Y = 0.40                # separación de los largueros
GRIP_Z = 1.86                # altura (sin inclinar) donde agarra las manos

bpy.ops.wm.read_factory_settings(use_empty=True)
scn = bpy.context.scene

def mat(name, rgb):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*rgb, 1.0)
    b.inputs["Roughness"].default_value = 0.7
    m.diffuse_color = (*rgb, 1.0)
    return m

M_SKIN = mat("Piel", (0.60, 0.37, 0.22))
M_CAP = mat("Gorra", (0.07, 0.13, 0.42))
M_SHIRT = mat("Camiseta", (0.96, 0.96, 0.94))
M_PANTS = mat("Pantalon", (0.09, 0.09, 0.12))
M_FAJA = mat("Faja", (0.82, 0.10, 0.12))
M_SHOE = mat("Tenis", (0.92, 0.90, 0.86))
M_FRAME = mat("Diablito_Rojo", (0.85, 0.12, 0.10))
M_METAL = mat("Metal_Gris", (0.60, 0.62, 0.65))
M_TIRE = mat("Llanta", (0.07, 0.07, 0.08))
M_GRIP = mat("Puno", (0.10, 0.10, 0.10))
M_WOOD = mat("Madera", (0.88, 0.64, 0.36))
M_WOOD2 = mat("Madera_Oscura", (0.76, 0.50, 0.26))
M_TOMATO = mat("Jitomate", (0.88, 0.10, 0.07))
M_ORANGE = mat("Naranja", (1.00, 0.52, 0.05))
M_LIME = mat("Limon", (0.36, 0.74, 0.12))

def _apply(o):
    bpy.ops.object.select_all(action='DESELECT')
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    o.select_set(False)

def _bevel(o, w, seg=2):
    if w <= 0:
        return
    bm_ = o.modifiers.new("bisel", 'BEVEL')
    bm_.width = w
    bm_.segments = seg
    bm_.limit_method = 'ANGLE'
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.modifier_apply(modifier="bisel")
    o.select_set(False)

def box(center, size, m, quat=None, bevel=0.0, seg=2):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=center)
    o = bpy.context.active_object
    o.scale = size
    if quat is not None:
        o.rotation_mode = 'QUATERNION'
        o.rotation_quaternion = quat
    _apply(o)
    _bevel(o, bevel, seg)
    o.data.materials.append(m)
    return o

def obox(center, xdir, size, m, bevel=0.0, seg=2):
    """Caja con su eje X local alineado a xdir (y su Z lo más hacia arriba posible)."""
    q = V(xdir).normalized().to_track_quat('X', 'Z')
    return box(center, size, m, q, bevel, seg)

def tube(a, b, r, m, verts=10):
    a = V(a); b = V(b)
    d = b - a
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=d.length, location=(a + b) / 2)
    o = bpy.context.active_object
    o.rotation_mode = 'QUATERNION'
    o.rotation_quaternion = d.to_track_quat('Z', 'Y')
    _apply(o)
    o.data.materials.append(m)
    return o

def ball(c, r, m, seg=10, rings=6, scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=rings, radius=r, location=c)
    o = bpy.context.active_object
    o.scale = scale
    _apply(o)
    o.data.materials.append(m)
    return o

def wheel(c, r, w, m, verts=16):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=w, location=c, rotation=(math.pi / 2, 0, 0))
    o = bpy.context.active_object
    _apply(o)
    _bevel(o, 0.035, 1)
    o.data.materials.append(m)
    return o

def join(objs, name):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    o = bpy.context.active_object
    o.name = name
    o.data.name = name
    return o

# ------------------------------------------------------------------ diablito (sin inclinar)
cart = []
# largueros rojos, travesaños, puños negros
for s in (-1, 1):
    y = s * RAIL_Y
    cart.append(tube((0, y, 0.04), (0, y, GRIP_Z - 0.10), 0.042, M_FRAME))
    cart.append(tube((0, y, GRIP_Z - 0.12), (0, y, GRIP_Z + 0.12), 0.058, M_GRIP))
    cart.append(tube((0, y, 0.22), (AXLE.x, y, AXLE.z), 0.035, M_FRAME))          # soporte del eje
for z in (0.50, 1.00, 1.45, GRIP_Z - 0.16):
    cart.append(tube((0, -RAIL_Y, z), (0, RAIL_Y, z), 0.032, M_FRAME))
# pala (placa de abajo)
cart.append(box((-0.31, 0, 0.055), (0.68, 0.92, 0.06), M_METAL, bevel=0.015, seg=1))
# eje y ruedas
WY = 0.57
cart.append(tube((AXLE.x, -WY, AXLE.z), (AXLE.x, WY, AXLE.z), 0.03, M_METAL, 8))
for s in (-1, 1):
    cart.append(wheel((AXLE.x, s * WY, AXLE.z), WR, 0.15, M_TIRE))
    cart.append(wheel((AXLE.x, s * (WY + 0.02), AXLE.z), 0.13, 0.15, M_METAL, 10))

# rejas de madera
CD, CW, CH = 0.56, 0.86, 0.42           # fondo (x), ancho (y), alto (z)
CX = -0.04 - CD / 2                     # centro x de las rejas (pegadas a los largueros)

def crate(z0, prod_m, pr, top_open, endwood):
    xf = CX - CD / 2                    # cara del frente (-X)
    xb = CX + CD / 2
    cart.append(box((CX, 0, z0 + 0.02), (CD, CW, 0.04), M_WOOD))
    for s in (-1, 1):                   # cabeceras (tablas enteras)
        cart.append(box((CX, s * (CW / 2 - 0.03), z0 + CH / 2), (CD, 0.06, CH), endwood, bevel=0.012, seg=1))
    xs = xf + 0.02                      # tablas largas del frente: abajo y arriba, con hueco en medio
    cart.append(box((xs, 0, z0 + 0.10), (0.04, CW - 0.04, 0.12), M_WOOD))
    cart.append(box((xs, 0, z0 + CH - 0.055), (0.04, CW - 0.04, 0.11), M_WOOD))
    cart.append(box((xb - 0.02, 0, z0 + CH / 2), (0.04, CW - 0.04, CH - 0.04), M_WOOD))  # atrás (no se ve)
    # relleno de fruta + bolitas que se asoman por el hueco del frente
    cart.append(box((CX, 0, z0 + CH / 2 - 0.02), (CD - 0.08, CW - 0.10, CH - 0.10), prod_m))
    n = 5
    for i in range(n):
        y = (i - (n - 1) / 2) * (CW - 0.26) / (n - 1)
        cart.append(ball((xf + 0.07, y, z0 + 0.215), pr, prod_m, 6, 4))
    if top_open:                        # copete de fruta arriba
        for ix, x in enumerate((CX - 0.16, CX, CX + 0.16)):
            for j in range(5):
                y = (j - 2) * 0.15 + (0.05 if ix == 1 else 0.0)
                if abs(y) > CW / 2 - 0.1:
                    continue
                cart.append(ball((x, y, z0 + CH - 0.03), pr, prod_m, 8, 5))
        for x in (CX - 0.08, CX + 0.08):
            for y in (-0.17, 0.0, 0.17):
                cart.append(ball((x, y + (0.08 if x > CX else 0), z0 + CH + 0.08), pr, prod_m, 8, 5))

Z0 = 0.09
crate(Z0, M_LIME, 0.080, False, M_WOOD2)
crate(Z0 + CH + 0.01, M_ORANGE, 0.092, False, M_WOOD2)
crate(Z0 + 2 * (CH + 0.01), M_TOMATO, 0.092, True, M_WOOD2)

diablito = join(cart, "diablero_diablito")
TM = Matrix.Translation(AXLE) @ Matrix.Rotation(TILT, 4, 'Y') @ Matrix.Translation(-AXLE)
diablito.data.transform(TM)

# ------------------------------------------------------------------ señor (sin cara)
grips = [TM @ V((0, s * RAIL_Y, GRIP_Z)) for s in (-1, 1)]
gmid = (grips[0] + grips[1]) / 2
t = V((-math.sin(LEAN), 0, math.cos(LEAN)))        # eje del torso (hacia adelante y arriba)
Sc = gmid + V((0.58, 0, 0.20))                     # centro de hombros
body = []
# torso con camiseta de tirantes, faja y cadera
body.append(box(Sc - t * 0.30, (0.42, 0.80, 0.66), M_SHIRT, t.to_track_quat('Z', 'X'), bevel=0.10, seg=2))
body.append(box(Sc - t * 0.66, (0.46, 0.82, 0.17), M_FAJA, t.to_track_quat('Z', 'X'), bevel=0.05, seg=2))
body.append(box(Sc - t * 0.80, (0.42, 0.72, 0.22), M_PANTS, t.to_track_quat('Z', 'X'), bevel=0.07, seg=2))
P = Sc - t * 0.86                                  # centro de cadera
# cuello, cabeza lisa y gorra con visera hacia adelante
body.append(tube(Sc - t * 0.05, Sc + t * 0.18, 0.095, M_SKIN, 10))
Hc = Sc + t * 0.36 + V((-0.03, 0, 0))
body.append(ball(Hc, 0.245, M_SKIN, 14, 8))
bm = bmesh.new()
bmesh.ops.create_uvsphere(bm, u_segments=14, v_segments=8, radius=0.265)
bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < -0.04], context='VERTS')
me = bpy.data.meshes.new("gorra")
bm.to_mesh(me); bm.free()
cap = bpy.data.objects.new("gorra", me)
scn.collection.objects.link(cap)
cap.location = Hc + V((0.01, 0, 0.0))
cap.rotation_euler = (0, -LEAN * 0.6, 0)
_apply(cap)
me.materials.append(M_CAP)
s_ = cap.modifiers.new("grosor", 'SOLIDIFY'); s_.thickness = 0.02
bpy.context.view_layer.objects.active = cap; cap.select_set(True)
bpy.ops.object.modifier_apply(modifier="grosor"); cap.select_set(False)
body.append(cap)
# visera: disco plano, mitad metido en la gorra
bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.20, depth=0.035, location=Hc + V((-0.19, 0, -0.015)),
                                    rotation=(0, math.radians(10), 0))
vis = bpy.context.active_object
vis.scale = (1.0, 1.05, 1.0)
_apply(vis); vis.data.materials.append(M_CAP); body.append(vis)
body.append(ball(Hc + V((-0.07, 0, 0.255)), 0.04, M_CAP, 8, 4))   # botón de la gorra

# brazos al puño del diablito
for k, s in enumerate((-1, 1)):
    Sh = Sc + V((0, s * 0.39, 0)) - t * 0.04
    G = grips[k]
    E = (Sh + G) / 2 + V((0.02, s * 0.07, -0.10))
    body.append(ball(Sh, 0.135, M_SKIN, 10, 6))
    body.append(tube(Sh, E, 0.095, M_SKIN))
    body.append(ball(E, 0.09, M_SKIN, 8, 5))
    body.append(tube(E, G, 0.085, M_SKIN))
    body.append(ball(G + V((-0.01, 0, 0.02)), 0.115, M_SKIN, 10, 6))

# piernas corriendo: la izquierda (+Y) adelante pisando, la derecha (-Y) atrás pateando
legs = [
    (+1, P + V((-0.34, 0, -0.44)), None),
    (-1, P + V((0.24, 0, -0.48)), V((0.32, 0, -0.14))),
]
for s, K, back in legs:
    Hp = P + V((0, s * 0.20, 0))
    K = K + V((0, s * 0.21, 0))
    if back is None:
        A = V((K.x + 0.10, K.y, 0.15))
    else:
        A = K + back
    body.append(ball(Hp, 0.14, M_PANTS, 10, 6))
    body.append(tube(Hp, K, 0.135, M_PANTS))
    body.append(ball(K, 0.125, M_PANTS, 10, 6))
    body.append(tube(K, A, 0.115, M_PANTS))
    if back is None:
        body.append(obox(A + V((-0.08, 0, -0.065)), V((-1, 0, 0)), (0.36, 0.19, 0.15), M_SHOE, bevel=0.05, seg=2))
    else:
        sh = (A - K).normalized()
        toe = V((sh.z, 0, -sh.x))
        if toe.z > 0:
            toe = -toe
        body.append(obox(A + toe * 0.09, toe, (0.36, 0.19, 0.15), M_SHOE, bevel=0.05, seg=2))

cuerpo = join(body, "diablero_cuerpo")

# ------------------------------------------------------------------ centrar, sombreado, exportar
objs = [cuerpo, diablito]
pts = [v.co for o in objs for v in o.data.vertices]
mn = V((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
mx = V((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
off = V((-(mn.x + mx.x) / 2, -(mn.y + mx.y) / 2, -mn.z))
for o in objs:
    o.data.transform(Matrix.Translation(off))
    bpy.ops.object.select_all(action='DESELECT')
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(40))
size = mx - mn
tris = sum(len(p.vertices) - 2 for o in objs for p in o.data.polygons)
print("TAMANO (x largo, y ancho, z alto): %.2f %.2f %.2f" % tuple(size))
print("TRIANGULOS:", tris, {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs})
print("EJE RUEDAS (tras centrar):", tuple(round(c, 3) for c in (AXLE + off)))

out = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "diablero.glb")
bpy.ops.object.select_all(action='DESELECT')
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=False, export_apply=True)
print("EXPORTADO", out, os.path.getsize(out), "bytes")

# ------------------------------------------------------------------ vista previa opcional
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
if "--preview" in argv:
    pdir = argv[argv.index("--preview") + 1]
    os.makedirs(pdir, exist_ok=True)
    felt = mat("Pano", (0.05, 0.42, 0.22))
    bpy.ops.mesh.primitive_plane_add(size=14, location=(0, 0, 0))
    bpy.context.active_object.data.materials.append(felt)
    ball((-2.4, 1.6, 0.58), 0.58, mat("Canica", (0.95, 0.85, 0.15)), 24, 12)
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_WORKBENCH'
    sh = sc.display.shading
    sh.light = 'STUDIO'
    sh.color_type = 'MATERIAL'
    sh.show_object_outline = True
    sh.object_outline_color = (0.0, 0.0, 0.0)
    sh.show_shadows = True
    sc.render.resolution_x = 900
    sc.render.resolution_y = 900
    cd = bpy.data.cameras.new("cam"); cd.lens = 90
    cam = bpy.data.objects.new("cam", cd); sc.collection.objects.link(cam); sc.camera = cam
    for name, loc, tgt in (("top", (0.0, -2.2, 13.0), (0, 0, 0.6)), ("34", (-7.5, -7.5, 5.0), (0, 0, 0.9))):
        cam.location = loc
        cam.rotation_mode = 'QUATERNION'
        cam.rotation_quaternion = (V(tgt) - V(loc)).to_track_quat('-Z', 'Y')
        sc.render.filepath = os.path.join(pdir, "prev_diablero_%s.png" % name)
        bpy.ops.render.render(write_still=True)
        print("RENDER", sc.render.filepath)
