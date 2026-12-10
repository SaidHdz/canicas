# Genera assets/models/tentaculo.glb (Blender 5.x, en fondo):
#   blender -b -P assets/models/src/tentaculo_gen.py [-- --prev CARPETA]
# Tentáculo caricatura que sale de la buchaca: sube ~1.6 y se arquea hacia +X de Blender
# (punta a ~2.0 en horizontal, con un rizo al final). Ventosas en el lado de adentro.
# Origen: centro de la base a z = -0.3 (la base se hunde en el hoyo). Un solo objeto "tentaculo".
import bpy, bmesh, math, os, sys
from mathutils import Vector

R_BASE = 0.35   # radio en la base
R_TIP = 0.06    # radio en la punta
N_SEG = 16      # lados del tubo
N_RING = 46     # anillos a lo largo
Z0 = -0.3

# eje central (plano XZ), puntos por los que pasa (Catmull-Rom)
CTRL = [
    (0.00, 0, Z0),
    (0.00, 0, 0.35),
    (0.06, 0, 0.95),
    (0.28, 0, 1.42),
    (0.72, 0, 1.68),
    (1.25, 0, 1.66),
    (1.70, 0, 1.40),
    (1.98, 0.02, 1.00),
    (2.06, 0.14, 0.66),
    (1.98, 0.38, 0.46),
    (1.76, 0.46, 0.42),
    (1.62, 0.32, 0.44),
]

bpy.ops.wm.read_factory_settings(use_empty=True)
scn = bpy.context.scene

def lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

def mat(name, srgb):
    rgb = tuple(lin(c) for c in srgb)   # colores pensados en sRGB
    m = bpy.data.materials.new(name)
    try:
        m.use_nodes = True
    except Exception:
        pass
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*rgb, 1.0)
    b.inputs["Roughness"].default_value = 0.6
    m.diffuse_color = (*rgb, 1.0)   # para las vistas previas en Workbench
    return m

M_TOP = mat("Tentaculo", (0.53, 0.22, 0.86))     # violeta
M_BELLY = mat("Panza", (0.98, 0.60, 0.88))       # rosa lila
M_SUCK = mat("Ventosa", (1.0, 0.90, 0.96))       # ventosa pálida

# ---------- eje central ----------
P = [Vector(c) for c in CTRL]
def catmull(p0, p1, p2, p3, t):
    t2 = t * t; t3 = t2 * t
    return 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)

dense = []
ext = [P[0] - (P[1] - P[0])] + P + [P[-1] + (P[-1] - P[-2])]
for i in range(1, len(ext) - 2):
    for k in range(40):
        dense.append(catmull(ext[i - 1], ext[i], ext[i + 1], ext[i + 2], k / 40))
dense.append(P[-1].copy())
acc = [0.0]
for i in range(1, len(dense)):
    acc.append(acc[-1] + (dense[i] - dense[i - 1]).length)
L = acc[-1]

def at_len(s):
    s = max(0.0, min(L, s))
    for i in range(1, len(acc)):
        if acc[i] >= s:
            f = (s - acc[i - 1]) / max(1e-9, acc[i] - acc[i - 1])
            return dense[i - 1].lerp(dense[i], f)
    return dense[-1].copy()

def radius(t):
    # cuerpo gordito que se adelgaza; un poco de "cuello" cerca de la base
    return R_TIP + (R_BASE - R_TIP) * (1.0 - t) ** 0.8

Y = Vector((0, 1, 0))
def tangent(s):
    return (at_len(s + 0.02) - at_len(s - 0.02)).normalized()

# marco a lo largo del eje: N apunta al lado de adentro de la curva (transporte
# paralelo que se va girando suave hacia la dirección de curvatura)
FR = []
STEPS = 400
Nc = Vector((1, 0, 0))
for k in range(STEPS + 1):
    s = L * k / STEPS
    T = tangent(s)
    kv = tangent(s + 0.12) - tangent(s - 0.12)
    kv = kv - T * kv.dot(T)
    if kv.length > 1e-4:
        a = min(1.0, kv.length * 0.6)
        Nc = Nc.lerp(kv.normalized(), a * 0.25)
    Nc = (Nc - T * Nc.dot(T)).normalized()
    FR.append((T, Nc.copy()))

def frame(s):
    k = int(round(max(0.0, min(L, s)) / L * STEPS))
    T, N = FR[k]
    return T, N, T.cross(N).normalized()

rings = []   # (centro, N adentro, B lado, radio, t, T)
for j in range(N_RING + 1):
    t = j / N_RING
    s = t * L
    T, N, B = frame(s)
    rings.append((at_len(s), N, B, radius(t), t, T))

BELLY_ANG = math.radians(92)    # franja rosa: un poquito se asoma desde arriba
FLAT = 0.86                     # panza un poco aplanada
WIDE = 1.10                     # un poco más ancho de lado: se lee mejor desde arriba

bm = bmesh.new()
def ring_pt(c, N, B, r, a):
    ca = math.cos(a)
    rr = r * (FLAT if ca > 0 else 1.0) if abs(ca) > 0 else r
    return c + N * (math.cos(a) * rr) + B * (math.sin(a) * r * WIDE)

angs = [2 * math.pi * i / N_SEG for i in range(N_SEG)]
vrings = []
for (c, N, B, r, t, T) in rings:
    vrings.append([bm.verts.new(ring_pt(c, N, B, r, a)) for a in angs])

def face(vs, mi, smooth=True):
    f = bm.faces.new(vs)
    f.material_index = mi
    f.smooth = smooth
    return f

def side_mat(a_mid):
    d = math.atan2(math.sin(a_mid), math.cos(a_mid))
    return 1 if abs(d) < BELLY_ANG else 0

for j in range(N_RING):
    for i in range(N_SEG):
        i2 = (i + 1) % N_SEG
        a_mid = (angs[i] + (angs[i2] if i2 else 2 * math.pi)) / 2
        face((vrings[j][i], vrings[j][i2], vrings[j + 1][i2], vrings[j + 1][i]), side_mat(a_mid))

# punta redondeada (media esfera chiquita)
c, N, B, r, t, T = rings[-1]
prev = vrings[-1]
for k in (1, 2):
    ang = k * math.pi / 6
    cc = c + T * (r * math.sin(ang))
    rr = r * math.cos(ang)
    cur = [bm.verts.new(ring_pt(cc, N, B, rr, a)) for a in angs]
    for i in range(N_SEG):
        i2 = (i + 1) % N_SEG
        a_mid = (angs[i] + (angs[i2] if i2 else 2 * math.pi)) / 2
        face((prev[i], prev[i2], cur[i2], cur[i]), side_mat(a_mid))
    prev = cur
tip = bm.verts.new(c + T * r)
for i in range(N_SEG):
    i2 = (i + 1) % N_SEG
    a_mid = (angs[i] + (angs[i2] if i2 else 2 * math.pi)) / 2
    face((prev[i], prev[i2], tip), side_mat(a_mid))

# tapa de abajo (queda dentro del hoyo)
bot = bm.verts.new(rings[0][0])
for i in range(N_SEG):
    i2 = (i + 1) % N_SEG
    face((vrings[0][i2], vrings[0][i], bot), 0)

# ---------- ventosas: dos filas alternadas en los flancos de adentro ----------
SUCK_ANG = math.radians(56)
NS = 12
def sucker(center, n, size):
    n = n.normalized()
    u = n.orthogonal().normalized()
    v = n.cross(u)
    h = size * 0.32
    # perfil: base hundida, borde gordito, labio, copa hacia adentro, fondo
    prof = [(-0.5, 0.95), (0.55, 1.0), (1.0, 0.82), (0.85, 0.55), (0.25, 0.42)]
    mats = [2, 2, 2, 1]
    rings_ = []
    for (hz, rr) in prof:
        rg = []
        for k in range(NS):
            a = 2 * math.pi * k / NS
            d = u * math.cos(a) + v * math.sin(a)
            rg.append(bm.verts.new(center + n * (h * hz) + d * (size * rr)))
        rings_.append(rg)
    mid = bm.verts.new(center + n * (h * 0.15))
    for q in range(len(rings_) - 1):
        for k in range(NS):
            k2 = (k + 1) % NS
            face((rings_[q][k], rings_[q][k2], rings_[q + 1][k2], rings_[q + 1][k]), mats[q], q < 2)
    for k in range(NS):
        k2 = (k + 1) % NS
        face((rings_[-1][k], rings_[-1][k2], mid), 1, False)

t = 0.12
row = 0
while t < 0.94:
    s = t * L
    T, N, B = frame(s)
    c = at_len(s)
    r = radius(t)
    a = SUCK_ANG if row % 2 == 0 else -SUCK_ANG
    dirn = N * math.cos(a) + B * math.sin(a)
    surf = c + N * (math.cos(a) * r * FLAT) + B * (math.sin(a) * r * WIDE)
    size = max(0.04, r * 0.42)
    sucker(surf, dirn, size)
    # paso según el tamaño: ventosas grandes abajo, chiquitas en la punta
    t += max(0.03, size * 1.25 / L)
    row += 1

me = bpy.data.meshes.new("tentaculo")
bm.normal_update()
bm.to_mesh(me)
bm.free()
for m in (M_TOP, M_BELLY, M_SUCK):
    me.materials.append(m)
ob = bpy.data.objects.new("tentaculo", me)
scn.collection.objects.link(ob)
bpy.context.view_layer.objects.active = ob
ob.select_set(True)
print("TRIS", sum(len(p.vertices) - 2 for p in me.polygons))

out = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "tentaculo.glb")
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=False, export_apply=True)
print("EXPORTADO", out)

# ---------- vistas previas opcionales ----------
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
if "--prev" in argv:
    outdir = argv[argv.index("--prev") + 1]
    w = bpy.data.worlds.new("w"); w.color = (0.13, 0.42, 0.30); scn.world = w
    # buchaca y mesa de referencia
    bpy.ops.mesh.primitive_plane_add(size=8, location=(1, 0, 0))
    tbl = bpy.context.active_object
    mt = mat("mesa", (0.10, 0.45, 0.28)); tbl.data.materials.append(mt)
    bpy.ops.mesh.primitive_cylinder_add(radius=1.1, depth=0.02, location=(0, 0, 0.005))
    hole = bpy.context.active_object
    mh = mat("hoyo", (0.03, 0.03, 0.04)); hole.data.materials.append(mh)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.58, location=(2.6, 1.2, 0.58))
    mb = bpy.context.active_object
    mb.data.materials.append(mat("canica", (0.95, 0.75, 0.15)))
    bpy.ops.object.shade_smooth()
    scn.render.engine = 'BLENDER_WORKBENCH'
    scn.view_settings.view_transform = 'Standard'
    sh = scn.display.shading
    sh.light = 'STUDIO'; sh.color_type = 'MATERIAL'
    sh.show_shadows = True; sh.show_cavity = False
    scn.render.resolution_x = 900; scn.render.resolution_y = 900
    cd = bpy.data.cameras.new("cam"); cam = bpy.data.objects.new("cam", cd)
    scn.collection.objects.link(cam); scn.camera = cam
    def shoot(loc, look, fname, lens=50):
        cam.location = loc
        cd.lens = lens
        d = Vector(look) - Vector(loc)
        cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
        scn.render.filepath = os.path.join(outdir, fname)
        bpy.ops.render.render(write_still=True)
    shoot((1.2, -1.6, 11.0), (1.2, 0.3, 0.0), "prev_tentaculo_top.png", 55)
    shoot((5.0, -5.2, 3.6), (1.0, 0, 0.8), "prev_tentaculo_34.png", 45)
    print("PREVIEWS", outdir)
