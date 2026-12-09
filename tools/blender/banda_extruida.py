import bpy, bmesh, math, sys
from mathutils import Vector

OUT = sys.argv[sys.argv.index("--") + 1]

for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)

# ---------- materiales toon (Shader to RGB -> rampa dura -> emisión) ----------
def toon(name, base, shadow=None):
    shadow = shadow or tuple(c * 0.55 for c in base)
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    dif = nt.nodes.new("ShaderNodeBsdfDiffuse")
    s2r = nt.nodes.new("ShaderNodeShaderToRGB")
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.interpolation = "CONSTANT"
    shadow = tuple(c ** 2.2 for c in shadow); base = tuple(c ** 2.2 for c in base)
    ramp.color_ramp.elements[0].color = (*shadow, 1)
    ramp.color_ramp.elements[1].position = 0.28
    ramp.color_ramp.elements[1].color = (*base, 1)
    em = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(dif.outputs[0], s2r.inputs[0])
    nt.links.new(s2r.outputs[0], ramp.inputs[0])
    nt.links.new(ramp.outputs[0], em.inputs[0])
    nt.links.new(em.outputs[0], out.inputs[0])
    return m

def flat(name, col):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs[0].default_value = (*[c ** 2.2 for c in col], 1)
    nt.links.new(em.outputs[0], out.inputs[0])
    return m

INK = flat("Tinta", (0.035, 0.02, 0.05))
INK.use_backface_culling = True
M_WOOD = toon("Banda_madera", (0.42, 0.24, 0.2), (0.24, 0.12, 0.1))
M_CUSH = toon("Banda_coj\u00edn", (0.36, 0.24, 0.5), (0.2, 0.12, 0.3))
M_FELT = toon("Pa\u00f1o", (0.45, 0.31, 0.62), (0.3, 0.2, 0.45))
M_HOLE = flat("Hoyo", (0.04, 0.02, 0.05))
M_BRASS = toon("Lat\u00f3n", (0.95, 0.74, 0.3), (0.6, 0.4, 0.15))

def ink_outline(obj, t=0.07):
    obj.data.materials.append(INK)
    mod = obj.modifiers.new("Contorno_tinta", "SOLIDIFY")
    mod.thickness = t
    mod.offset = 1
    mod.use_flip_normals = True
    mod.use_rim = False
    mod.material_offset = len(obj.data.materials) - 1

# ---------- contorno de la mesa (hex_plano del juego) con esquinas redondeadas ----------
W, H = 9.45, 19.25
tw = W * 0.5
poly = [Vector((-tw, -H)), Vector((tw, -H)), Vector((W, 0)), Vector((tw, H)), Vector((-tw, H)), Vector((-W, 0))]

def fillet(pts, r, segs=10):
    out = []
    n = len(pts)
    for i in range(n):
        p0, p1, p2 = pts[i - 1], pts[i], pts[(i + 1) % n]
        a = (p0 - p1).normalized()
        b = (p2 - p1).normalized()
        ang = math.acos(max(-1, min(1, a.dot(b))))
        d = r / math.tan(ang / 2)
        s = p1 + a * d
        e = p1 + b * d
        bis = (a + b).normalized()
        c = p1 + bis * (r / math.sin(ang / 2))
        a0 = math.atan2(s.y - c.y, s.x - c.x)
        a1 = math.atan2(e.y - c.y, e.x - c.x)
        da = (a1 - a0 + math.pi) % (2 * math.pi) - math.pi
        for k in range(segs + 1):
            t = a0 + da * k / segs
            out.append(c + Vector((math.cos(t), math.sin(t))) * r)
    return out

path_pts = fillet(poly, 1.8)

def make_path(name, pts):
    cd = bpy.data.curves.new(name, "CURVE")
    cd.dimensions = "3D"
    cd.twist_mode = "Z_UP"
    sp = cd.splines.new("POLY")
    sp.points.add(len(pts) - 1)
    for i, p in enumerate(pts):
        sp.points[i].co = (p.x, p.y, 0, 1)
    sp.use_cyclic_u = True
    ob = bpy.data.objects.new(name, cd)
    bpy.context.scene.collection.objects.link(ob)
    return ob

def make_profile(name, pts):
    cd = bpy.data.curves.new(name, "CURVE")
    cd.dimensions = "2D"
    sp = cd.splines.new("POLY")
    sp.points.add(len(pts) - 1)
    for i, (x, y) in enumerate(pts):
        sp.points[i].co = (x, y, 0, 1)
    sp.use_cyclic_u = True
    ob = bpy.data.objects.new(name, cd)
    bpy.context.scene.collection.objects.link(ob)
    return ob

# Perfil de la banda (x = hacia afuera, y = alto), cara interior en x=0.
# Cojín bajito por dentro + marco de madera más alto por fuera.
PROF_WOOD = [(0.28, 0.0), (0.28, 0.42), (0.36, 0.5), (1.62, 0.5), (1.72, 0.4), (1.72, 0.0)]
# Ladrillo (corte), con orillas achaflanadas; se repite a lo largo del contorno
PROF_BRICK = [(0.36, 0.3), (0.36, 1.02), (0.46, 1.14), (1.52, 1.14), (1.64, 1.02), (1.64, 0.3)]
BRICK_LEN = 1.7
BRICK_GAP = 0.12
PROF_CUSH = [(0.0, 0.0), (0.0, 0.42), (0.06, 0.56), (0.18, 0.64), (0.34, 0.64), (0.34, 0.0)]

def sweep(name, prof_pts, mat, sign):
    prof = make_profile(name + "_perfil", [(x * sign, y) for x, y in prof_pts])
    prof.location = (0, 0, -30)  # fuera de cámara; se edita en modo edición
    path = make_path(name, path_pts)
    path.data.bevel_mode = "OBJECT"
    path.data.bevel_object = prof
    path.data.use_fill_caps = False
    path.data.materials.append(mat)
    return path, prof

# orientación: probamos y volteamos si la banda quedó hacia adentro
wood, wprof = sweep("Banda_madera", PROF_WOOD, M_WOOD, 1)
bpy.context.view_layer.update()
dg = bpy.context.evaluated_depsgraph_get()
me = wood.evaluated_get(dg).to_mesh()
maxx = max(abs(v.co.x) for v in me.vertices)
wood.evaluated_get(dg).to_mesh_clear()
sign = 1 if maxx > W + 0.5 else -1
if sign < 0:
    for o in (wood, wprof):
        bpy.data.objects.remove(o, do_unlink=True)
    wood, wprof = sweep("Banda_madera", PROF_WOOD, M_WOOD, -1)
cush, cprof = sweep("Banda_cojin", PROF_CUSH, M_CUSH, sign)

# contorno de tinta: convertimos una COPIA a malla para el casco invertido (la curva queda editable)
# ---------- ladrillos que siguen la curva (fusión: base continua + bloques rancios) ----------
import random
random.seed(7)
M_BRICK = [toon("Ladrillo_a", (0.85, 0.42, 0.3), (0.55, 0.22, 0.16)),
           toon("Ladrillo_b", (0.78, 0.36, 0.26), (0.48, 0.18, 0.13)),
           toon("Ladrillo_c", (0.9, 0.5, 0.36), (0.6, 0.28, 0.2))]
closed = path_pts + [path_pts[0]]
acc = [0.0]
for i in range(1, len(closed)):
    acc.append(acc[-1] + (closed[i] - closed[i - 1]).length)
total = acc[-1]

def at(sv):
    for i in range(1, len(acc)):
        if acc[i] >= sv:
            t = (sv - acc[i - 1]) / max(1e-6, acc[i] - acc[i - 1])
            return closed[i - 1].lerp(closed[i], t)
    return closed[-1]

def sub_path(s0, s1):
    pts = [at(s0)]
    for i in range(len(acc)):
        if s0 < acc[i] < s1:
            pts.append(closed[i])
    pts.append(at(s1))
    return pts

nb = max(3, round(total / BRICK_LEN))
step = total / nb
bprof = make_profile("Ladrillo_perfil", [(x * sign, y) for x, y in PROF_BRICK])
bprof.location = (0, 0, -30)
bricks = []
for k in range(nb):
    s0 = k * step + BRICK_GAP * 0.5
    s1 = (k + 1) * step - BRICK_GAP * 0.5
    cd = bpy.data.curves.new("lad", "CURVE")
    cd.dimensions = "3D"
    cd.twist_mode = "Z_UP"
    sp = cd.splines.new("POLY")
    pts = sub_path(s0, s1)
    sp.points.add(len(pts) - 1)
    for i, p in enumerate(pts):
        sp.points[i].co = (p.x, p.y, 0, 1)
    cd.bevel_mode = "OBJECT"
    cd.bevel_object = bprof
    cd.use_fill_caps = True
    ob = bpy.data.objects.new("Ladrillo_%d" % k, cd)
    bpy.context.scene.collection.objects.link(ob)
    # lo rancio: cada ladrillo con su altura, hundimiento y tono
    ob.scale.z = random.uniform(0.86, 1.16) if k % 2 else random.uniform(0.95, 1.05)
    ob.location.z = random.uniform(-0.05, 0.04)
    cd.materials.append(M_BRICK[random.randrange(3)])
    bricks.append(ob)
# todos los ladrillos en UNA malla (así iría al juego: un solo objeto por mesa)
bpy.ops.object.select_all(action="DESELECT")
for b in bricks:
    b.select_set(True)
bpy.context.view_layer.objects.active = bricks[0]
bpy.ops.object.convert(target="MESH")
bpy.ops.object.join()
brick_obj = bpy.context.object
brick_obj.name = "Ladrillos"
ink_outline(brick_obj, 0.06)

for src in (wood, cush):
    dg = bpy.context.evaluated_depsgraph_get()
    m = bpy.data.meshes.new_from_object(src.evaluated_get(dg))
    m.materials.clear()
    ob = bpy.data.objects.new(src.name + "_tinta", m)
    bpy.context.scene.collection.objects.link(ob)
    ob.data.materials.append(INK)
    mod = ob.modifiers.new("Contorno_tinta", "SOLIDIFY")
    mod.thickness = 0.07
    mod.offset = 1
    mod.use_flip_normals = True
    mod.use_rim = False

# ---------- paño ----------
bm = bmesh.new()
vs = [bm.verts.new((p.x, p.y, 0)) for p in path_pts]
bm.faces.new(vs)
felt_me = bpy.data.meshes.new("Pa\u00f1o")
bm.to_mesh(felt_me)
bm.free()
felt = bpy.data.objects.new("Pa\u00f1o", felt_me)
felt.data.materials.append(M_FELT)
bpy.context.scene.collection.objects.link(felt)

# ---------- hoyos (a 1.4 de la banda, como en el juego) con aro de latón ----------
ctr = Vector((0, 0))
for i, v in enumerate(poly):
    pk = v - v.normalized() * 2.0
    bpy.ops.mesh.primitive_cylinder_add(radius=1.1, depth=0.05, location=(pk.x, pk.y, 0.03), vertices=32)
    h = bpy.context.object
    h.name = "Hoyo_%d" % i
    h.data.materials.append(M_HOLE)
    bpy.ops.mesh.primitive_torus_add(major_radius=1.18, minor_radius=0.16, location=(pk.x, pk.y, 0.06),
                                     major_segments=32, minor_segments=8)
    t = bpy.context.object
    t.name = "Aro_%d" % i
    t.scale.z = 0.5
    t.data.materials.append(M_BRASS)
    ink_outline(t, 0.05)

# ---------- canicas para escala (radio 0.58) ----------
cols = [(0.9, 0.25, 0.3), (0.25, 0.5, 0.95), (0.95, 0.8, 0.25), (0.3, 0.8, 0.45), (0.95, 0.95, 0.95)]
spots = [(0, 6), (1.3, 0.2), (-1.4, -0.5), (0.1, -1.2), (-2.5, -9), (3, 12), (-4, 3)]
for i, (x, y) in enumerate(spots):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.58, location=(x, y, 0.58), segments=24, ring_count=12)
    s = bpy.context.object
    bpy.ops.object.shade_smooth()
    s.name = "Canica_%d" % i
    s.data.materials.append(toon("Canica_%d" % i, cols[i % len(cols)]))
    ink_outline(s, 0.06)

# ---------- piso a cuadros ----------
bpy.ops.mesh.primitive_plane_add(size=120, location=(0, 0, -0.02))
fl = bpy.context.object
fl.name = "Piso"
fm = bpy.data.materials.new("Piso_cuadros")
fm.use_nodes = True
nt = fm.node_tree
for n in list(nt.nodes):
    nt.nodes.remove(n)
o = nt.nodes.new("ShaderNodeOutputMaterial")
e = nt.nodes.new("ShaderNodeEmission")
c = nt.nodes.new("ShaderNodeTexChecker")
c.inputs["Scale"].default_value = 40
c.inputs["Color1"].default_value = (0.03, 0.015, 0.04, 1)
c.inputs["Color2"].default_value = (0.05, 0.025, 0.065, 1)
nt.links.new(c.outputs[0], e.inputs[0])
nt.links.new(e.outputs[0], o.inputs[0])
fl.data.materials.append(fm)

# ---------- luz y cámaras ----------
sun = bpy.data.lights.new("Sol", "SUN")
sun.energy = 3
so = bpy.data.objects.new("Sol", sun)
so.rotation_euler = (math.radians(55), math.radians(-30), math.radians(40))
bpy.context.scene.collection.objects.link(so)

def cam(name, loc, rot, ortho, scale=0):
    cd = bpy.data.cameras.new(name)
    if ortho:
        cd.type = "ORTHO"
        cd.ortho_scale = scale
    else:
        cd.lens = 35
    co = bpy.data.objects.new(name, cd)
    co.location = loc
    co.rotation_euler = [math.radians(a) for a in rot]
    bpy.context.scene.collection.objects.link(co)
    return co

c_full = cam("Camara_juego", (0, -30, 38), (38, 0, 0), True, 46)
c_close = cam("Camara_esquina", (14, -22, 9), (68, 0, 33), False)

sc = bpy.context.scene
for eng in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
    try:
        sc.render.engine = eng
        break
    except Exception:
        pass
sc.view_settings.view_transform = "Standard"
sc.world = bpy.data.worlds.new("Mundo")
sc.world.color = (0.1, 0.06, 0.12)

sc.render.resolution_x, sc.render.resolution_y = 720, 1280
sc.camera = c_full
sc.render.filepath = OUT + "/banda_extruida_vista_juego.png"
bpy.ops.render.render(write_still=True)
sc.render.resolution_x, sc.render.resolution_y = 1280, 720
sc.camera = c_close
sc.render.filepath = OUT + "/banda_extruida_esquina.png"
bpy.ops.render.render(write_still=True)
sc.camera = c_full
bpy.ops.wm.save_as_mainfile(filepath=OUT + "/banda_extruida.blend")
print("LISTO sign", sign)
