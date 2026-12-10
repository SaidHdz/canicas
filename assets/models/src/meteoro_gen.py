# Genera assets/models/meteoro.glb (Blender 5.x, en fondo):
#   blender -b -P assets/models/src/meteoro_gen.py
#   blender -b -P assets/models/src/meteoro_gen.py -- --preview C:/ruta/prev.png [--top]   (además renderiza)
# Meteorito caricatura: roca grumosa ("meteoro_roca") + grietas/charcos de lava ("meteoro_lava").
# Origen en el centro de la roca, ~1.2 m de diámetro. Semilla fija: siempre sale igual.
import bpy, bmesh, math, os, sys, random
from mathutils import Vector

SEED = 7
R = 0.6          # radio base (diámetro ~1.2)
LAVA_UP = 0.012  # cuánto sobresale la lava de la roca

rng = random.Random(SEED)
bpy.ops.wm.read_factory_settings(use_empty=True)
scn = bpy.context.scene

def mat(name, rgb, rough=0.8, emit=None, strength=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*rgb, 1.0)
    b.inputs["Roughness"].default_value = rough
    if emit:
        b.inputs["Emission Color"].default_value = (*emit, 1.0)
        b.inputs["Emission Strength"].default_value = strength
    return m

M_ROCA = mat("Roca", (0.13, 0.085, 0.06), 0.8)
M_LAVA = mat("Lava", (0.85, 0.2, 0.02), 0.5, emit=(1.0, 0.13, 0.0), strength=3.0)

def rand_dir():
    while True:
        v = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)))
        if 0.1 < v.length <= 1.0:
            return v.normalized()

# ---------- roca: icoesfera deformada con bultos y cráteres ----------
bm = bmesh.new()
bmesh.ops.create_icosphere(bm, subdivisions=4, radius=1.0)

lumps = [(rand_dir(), rng.uniform(0.4, 0.8), rng.uniform(0.08, 0.18) * rng.choice((1, 1, -0.6))) for _ in range(9)]
craters = []
for _ in range(3):
    d = rand_dir()
    if d.z < 0.15:         # que los cráteres (con lava) se vean desde arriba
        d.z = abs(d.z) + 0.3; d.normalize()
    craters.append((d, rng.uniform(0.3, 0.38), 0.15))

def radius_at(n):
    r = 1.0
    for d, w, a in lumps:
        ang = n.angle(d)
        r += a * math.exp(-(ang / w) ** 2)
    for d, w, a in craters:
        ang = n.angle(d)
        t = ang / w
        r -= a * math.exp(-t ** 4)          # fondo plano
        r += 0.035 * math.exp(-((t - 1.15) / 0.25) ** 2)  # borde del cráter
    return r

for v in bm.verts:
    n = v.co.normalized()
    v.co = n * radius_at(n) * R
    v.co.z *= 0.88                          # un poco achatada: más "piedra"

# simplificar a facetas grandes estilo low poly
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
me_r = bpy.data.meshes.new("meteoro_roca")
bm.to_mesh(me_r); bm.free()
roca = bpy.data.objects.new("meteoro_roca", me_r)
scn.collection.objects.link(roca)
me_r.materials.append(M_ROCA)
dec = roca.modifiers.new("dec", 'DECIMATE')
dec.ratio = 0.36
bpy.context.view_layer.objects.active = roca
roca.select_set(True)
bpy.ops.object.modifier_apply(modifier="dec")
roca.select_set(False)

# ---------- lava: regiones de caras copiadas, reducidas y levantadas ----------
bm = bmesh.new()
bm.from_mesh(me_r)
bm.faces.ensure_lookup_table()
bm.normal_update()

def faces_near(d, ang):
    return {f.index for f in bm.faces if f.calc_center_median().normalized().angle(d) < ang}

def crack_walk(start, steps):
    """camino de caras vecinas en una dirección más o menos recta"""
    f = bm.faces[start]
    path = [f.index]
    heading = None
    for _ in range(steps):
        c = f.calc_center_median()
        opts = []
        for e in f.edges:
            for g in e.link_faces:
                if g.index not in path:
                    opts.append(g)
        if not opts:
            break
        if heading is None:
            g = rng.choice(opts)
        else:
            g = max(opts, key=lambda g: (g.calc_center_median() - c).normalized().dot(heading) + rng.uniform(0, 0.6))
        heading = (g.calc_center_median() - c).normalized()
        path.append(g.index)
        f = g
    return set(path)

regions = []
for d, w, a in craters:                      # charcos dentro de los cráteres
    regions.append(faces_near(d, w * 0.72))
used = set().union(*regions)
tries = 0
while len(regions) < len(craters) + 6 and tries < 200:   # grietas
    tries += 1
    s = rng.randrange(len(bm.faces))
    fc = bm.faces[s].calc_center_median().normalized()
    if s in used or fc.z < -0.4:
        continue
    if any(bm.faces[i].calc_center_median().normalized().angle(fc) < 0.55 for i in used):
        continue
    reg = crack_walk(s, rng.randint(6, 10))
    regions.append(reg)
    used |= reg

lb = bmesh.new()
for reg in regions:
    vmap = {}
    new_faces = []
    for fi in reg:
        f = bm.faces[fi]
        vs = []
        for v in f.verts:
            if v.index not in vmap:
                vmap[v.index] = lb.verts.new(v.co + v.normal * LAVA_UP)
            vs.append(vmap[v.index])
        new_faces.append(lb.faces.new(vs))
    # reducir un poco el borde para que se vea roca alrededor
    res = bmesh.ops.inset_region(lb, faces=new_faces, thickness=0.014, depth=0.0, use_even_offset=True)
    bmesh.ops.delete(lb, geom=res["faces"], context='FACES')
bm.free()
loose = [v for v in lb.verts if not v.link_faces]
bmesh.ops.delete(lb, geom=loose, context='VERTS')
me_l = bpy.data.meshes.new("meteoro_lava")
lb.to_mesh(me_l); lb.free()
lava = bpy.data.objects.new("meteoro_lava", me_l)
scn.collection.objects.link(lava)
me_l.materials.append(M_LAVA)

for o in (roca, lava):
    for p in o.data.polygons:
        p.use_smooth = False                 # facetas planas, estilo caricatura

def tris(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)
print("TRIS roca", tris(roca), "lava", tris(lava))

out = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "meteoro.glb")
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=False, export_apply=True)
print("EXPORTADO", out, os.path.getsize(out), "bytes")

# ---------- vista previa opcional ----------
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
if "--preview" in argv:
    png = argv[argv.index("--preview") + 1]
    try:
        scn.render.engine = 'BLENDER_EEVEE'
    except TypeError:
        scn.render.engine = 'BLENDER_EEVEE_NEXT'
    scn.render.resolution_x = scn.render.resolution_y = 640
    scn.render.film_transparent = False
    scn.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("w"); scn.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.10, 0.32, 0.20, 1)  # paño de billar
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.8
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scn.collection.objects.link(cam); scn.camera = cam
    cam.location = (0.001, 0, 4.4) if "--top" in argv else (2.2, -2.2, 2.4)
    cam.rotation_euler = (Vector((0, 0, 0)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
    cam.data.lens = 60
    sun = bpy.data.objects.new("sol", bpy.data.lights.new("sol", 'SUN'))
    sun.data.energy = 3.0
    sun.rotation_euler = (math.radians(40), math.radians(15), math.radians(30))
    scn.collection.objects.link(sun)
    scn.render.filepath = png
    bpy.ops.render.render(write_still=True)
    print("PREVIEW", png)
