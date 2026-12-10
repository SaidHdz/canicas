# Genera assets/models/ovni_gato.glb (Blender 5.x, en fondo):
#   blender -b -P assets/models/src/ovni_gato_gen.py
#   blender -b -P assets/models/src/ovni_gato_gen.py -- --preview C:/carpeta   (además renderiza 3 PNG de vista previa)
# Gatito alien verde (mascota chibi, cara de sueño/tristeza) asomado por la escotilla de un platillo volador.
# Estilo caricatura 2D: TODOS los materiales son unlit (KHR_materials_unlit) y el sombreado va pintado a 2 tonos
# (material claro + material "_Sombra" con corte duro por un plano), con contorno negro grueso de casco invertido.
# Origen en el centro del platillo (~2.0 m de ancho). La cara del gato mira hacia -Y de Blender (= +Z en Godot).
# Objetos (todos con origen en el centro del platillo):
#   ovni_casco     platillo, escotilla, aro del borde, ventanitas
#   ovni_luces_a   6 focos amarillos del aro          (Luz_Amarilla)
#   ovni_luces_b   6 focos crema, alternados           (Luz_Crema)
#   ovni_rayo      emisor corto de abajo               (Rayo_Teal)
#   ovni_haz       cono del rayo tractor, transparente con degradado por color de vértice (Haz_Teal)
#   ovni_gato      el gatito
#   ovni_contorno  contorno negro (Contorno, backface culling)
import bpy, bmesh, math, os, sys
from mathutils import Vector as V, Matrix
from mathutils.bvhtree import BVHTree

HEAD = V((0.0, 0.0, 0.93))          # centro de la cabeza
HEAD_R = V((0.58, 0.49, 0.47))      # radios de la cabeza (ancho ~1.25 con cachetes)
TILT = math.radians(-38)            # cara hacia arriba, para la cámara a ~65°
LIGHT = V((-0.35, -0.30, 1.0)).normalized()   # luz pintada: arriba, un poco izquierda y al frente
OUTLINE = 0.045

bpy.ops.wm.read_factory_settings(use_empty=True)
scn = bpy.context.scene

def lin(hexs):
    h = hexs.lstrip('#')
    c = [int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c)

def unlit(name, hexs, alpha=None, tex=None, cull=False):
    """Material plano: Emission en rayos de cámara (lo que el exportador glTF reconoce como KHR_materials_unlit)."""
    rgb = lin(hexs)
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new('ShaderNodeOutputMaterial')
    em = nt.nodes.new('ShaderNodeEmission')
    em.inputs['Color'].default_value = (*rgb, 1.0)
    em.inputs['Strength'].default_value = 1.0
    lp = nt.nodes.new('ShaderNodeLightPath')
    dif = nt.nodes.new('ShaderNodeBsdfDiffuse')          # solo para rayos que no son de cámara (sombras del preview)
    dif.inputs['Color'].default_value = (*rgb, 1.0)
    mix = nt.nodes.new('ShaderNodeMixShader')
    nt.links.new(lp.outputs['Is Camera Ray'], mix.inputs[0])
    nt.links.new(dif.outputs[0], mix.inputs[1])
    nt.links.new(em.outputs[0], mix.inputs[2])
    last = mix
    if tex is not None or alpha is not None:
        tr = nt.nodes.new('ShaderNodeBsdfTransparent')
        mixa = nt.nodes.new('ShaderNodeMixShader')
        nt.links.new(tr.outputs[0], mixa.inputs[1])
        nt.links.new(mix.outputs[0], mixa.inputs[2])
        if tex is not None:
            ti = nt.nodes.new('ShaderNodeTexImage')
            ti.image = tex
            ti.interpolation = 'Linear'
            nt.links.new(ti.outputs['Color'], em.inputs['Color'])
            nt.links.new(ti.outputs['Alpha'], mixa.inputs[0])
        else:
            mixa.inputs[0].default_value = alpha
        m.surface_render_method = 'BLENDED'
        last = mixa
    nt.links.new(last.outputs[0], out.inputs['Surface'])
    m.use_backface_culling = cull
    m.diffuse_color = (*rgb, 1.0)
    return m

# paleta (sRGB)
M_TOP = unlit("Ovni_Verde", "#B9CC63")
M_TOP_S = unlit("Ovni_Verde_Sombra", "#829A3E")
M_RIM = unlit("Ovni_Borde", "#5C7A2C")
M_RIM_S = unlit("Ovni_Borde_Sombra", "#3B521C")
M_UNDER = unlit("Ovni_Abajo", "#2E3F1A")
M_HOLE = unlit("Ovni_Hueco", "#18220F")
M_WIN = unlit("Ovni_Ventana", "#1F4743")
M_LUZ_A = unlit("Luz_Amarilla", "#FFD43B")
M_LUZ_B = unlit("Luz_Crema", "#FFF4CC")
M_RAYO = unlit("Rayo_Teal", "#7DFFE3")
# degradado del haz en una textura chiquita (Godot no usa el color de vértice como albedo al importar)
HAZ_IMG = bpy.data.images.new("haz_degradado", 4, 64, alpha=True)
HAZ_IMG.file_format = 'PNG'
_px = []
for _j in range(64):                     # fila 0 = abajo (v=0) -> transparente; fila 63 = arriba -> 0.55
    _a = 0.55 * (_j / 63.0) ** 1.4
    _px += [0x7D / 255, 1.0, 0xE3 / 255, _a] * 4
HAZ_IMG.pixels = _px
HAZ_IMG.pack()
M_HAZ = unlit("Haz_Teal", "#7DFFE3", tex=HAZ_IMG, cull=True)
M_CAT = unlit("Gato_Verde", "#97EA3A")
M_CAT_S = unlit("Gato_Verde_Sombra", "#5DB12A")
M_ANT = unlit("Gato_Antena", "#EEFF80")
M_ANT_S = unlit("Gato_Antena_Sombra", "#B9D84A")
M_EYE = unlit("Ojo_Negro", "#13241A")
M_SPARK = unlit("Ojo_Brillo", "#FFFFFF")
M_NOSE = unlit("Nariz_Rosa", "#FF8FB3")
M_INK = unlit("Contorno", "#000000", cull=True)
NO_INK = (M_EYE, M_SPARK, M_NOSE, M_WIN, M_HOLE)    # calcomanías / huecos sin contorno

# ------------------------------------------------------------------ utilidades
def new_obj(name, bm, mats):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me)
    scn.collection.objects.link(o)
    for m in mats:
        me.materials.append(m)
    return o

def sphere_bm(seg, rings):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=1.0)
    return bm

def blob(c, radii, mats, seg=16, rings=10, mtx=None):
    """Elipsoide; mats = [claro] o [claro, sombra]."""
    bm = sphere_bm(seg, rings)
    bmesh.ops.scale(bm, vec=V(radii), verts=bm.verts)
    if mtx is not None:
        bmesh.ops.transform(bm, matrix=mtx, verts=bm.verts)
    bmesh.ops.translate(bm, vec=V(c), verts=bm.verts)
    return new_obj("p", bm, mats)

def tube(a, b, r, mats, verts=10):
    a = V(a); b = V(b); d = b - a
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=verts, radius1=r, radius2=r, depth=d.length)
    q = d.to_track_quat('Z', 'Y').to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=Matrix.Translation((a + b) / 2) @ q, verts=bm.verts)
    return new_obj("p", bm, mats)

def cone(base, tip, r, mats, verts=12):
    base = V(base); tip = V(tip); d = tip - base
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=verts, radius1=r, radius2=0.0, depth=d.length)
    q = d.to_track_quat('Z', 'Y').to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=Matrix.Translation((base + tip) / 2) @ q, verts=bm.verts)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    return new_obj("p", bm, mats)

def torus(z, R, r, mats, zs=1.0, maj=48, mnr=12):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, major_segments=maj, minor_segments=mnr)
    o = bpy.context.active_object
    o.data.transform(Matrix.Translation((0, 0, z)) @ Matrix.Diagonal((1, 1, zs, 1)))
    for m in mats:
        o.data.materials.append(m)
    return o

def revolve(name, pts, segmats, mats, steps=48):
    """Sólido de revolución en Z; pts = [(r, z)], segmats[i] = índice de material del tramo pts[i]→pts[i+1]."""
    bm = bmesh.new()
    vs = [bm.verts.new((r, 0.0, z)) for r, z in pts]
    es = [bm.edges.new((vs[i], vs[i + 1])) for i in range(len(vs) - 1)]
    bmesh.ops.spin(bm, geom=vs + es, cent=(0, 0, 0), axis=(0, 0, 1), angle=2 * math.pi, steps=steps, use_merge=True)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mids = [((pts[i][0] + pts[i + 1][0]) / 2, (pts[i][1] + pts[i + 1][1]) / 2) for i in range(len(pts) - 1)]
    for f in bm.faces:
        c = f.calc_center_median()
        rc, zc = math.hypot(c.x, c.y), c.z
        k = min(range(len(mids)), key=lambda i: (mids[i][0] - rc) ** 2 + (mids[i][1] - zc) ** 2)
        f.material_index = segmats[k]
    return new_obj(name, bm, mats)

def split_shade(o, co, no, dark=1):
    """Corte duro de sombra: caras del lado -no del plano (co, no) usan el material 'dark'."""
    bm = bmesh.new(); bm.from_mesh(o.data)
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=co, plane_no=no, dist=1e-5)
    for f in bm.faces:
        f.material_index = dark if (f.calc_center_median() - co).dot(no) < 0 else 0
    bm.to_mesh(o.data); bm.free()

def sweep(ctrl, r, mats, n_seg=10, per=4):
    """Tubo continuo y suave por una polilínea (Catmull-Rom), con tapas."""
    P = [ctrl[0]] + list(ctrl) + [ctrl[-1]]
    path = []
    for i in range(1, len(P) - 2):
        p0, p1, p2, p3 = P[i - 1], P[i], P[i + 1], P[i + 2]
        for k in range(per):
            t = k / per
            path.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                               + (-p0 + 3 * p1 - 3 * p2 + p3) * t ** 3))
    path.append(ctrl[-1])
    bm = bmesh.new()
    rings = []
    for i, p in enumerate(path):
        tg = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        B = basis(tg, V((0, 1, 0)))
        rings.append([bm.verts.new(p + (B.col[0] * math.cos(a) + B.col[1] * math.sin(a)) * r)
                      for a in (2 * math.pi * k / n_seg for k in range(n_seg))])
    for a, b in zip(rings, rings[1:]):
        for k in range(n_seg):
            bm.faces.new((a[k], a[(k + 1) % n_seg], b[(k + 1) % n_seg], b[k]))
    bm.faces.new(rings[0][::-1]); bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return new_obj("p", bm, mats)

def join(objs, name):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    o = bpy.context.active_object
    o.name = name; o.data.name = name
    return o

def basis(n, up=V((0, 0, 1))):
    n = n.normalized()
    x = up.cross(n)
    if x.length < 1e-4:
        x = V((1, 0, 0))
    x.normalize()
    y = n.cross(x).normalized()
    return Matrix((x, y, n)).transposed()

# ------------------------------------------------------------------ platillo
PTS = [(0.0, 0.17), (0.39, 0.17), (0.40, 0.31), (0.50, 0.36), (0.62, 0.345), (0.74, 0.30), (0.84, 0.235),
       (0.92, 0.155), (0.98, 0.07), (1.0, 0.0), (0.97, -0.07), (0.86, -0.14), (0.66, -0.20), (0.42, -0.23), (0.0, -0.23)]
SEGM = [0, 0, 1, 1, 1, 1, 2, 2, 2, 3, 3, 3, 3, 3]
hull = [revolve("platillo", PTS, SEGM, [M_HOLE, M_TOP, M_TOP_S, M_UNDER], 36)]
RIM_R, RIM_r, RIM_ZS = 0.975, 0.085, 1.1
rim = torus(0.0, RIM_R, RIM_r, [M_RIM, M_RIM_S], RIM_ZS, 36, 10)
split_shade(rim, V((0, 0, 0.0)), V((0, 0, 1)))
hull.append(rim)
hatch = torus(0.335, 0.435, 0.065, [M_RIM, M_RIM_S], 1.0, 28, 8)
split_shade(hatch, V((0, 0, 0.335)), V((0, 0.35, 1)).normalized())
hull.append(hatch)

def top_surface(r):
    """Altura y normal del techo del platillo a radio r (sobre el perfil)."""
    for (r0, z0), (r1, z1) in zip(PTS[3:10], PTS[4:10]):
        if r0 <= r <= r1:
            t = (r - r0) / (r1 - r0)
            n2 = V((z0 - z1, r1 - r0)).normalized()     # normal del tramo en (r, z)
            return z0 + (z1 - z0) * t, n2
    raise ValueError(r)

for k in range(6):                               # ventanitas ovaladas alrededor de la escotilla
    a = math.radians(k * 60)
    rr = 0.70
    z, n2 = top_surface(rr)
    radial = V((math.cos(a), math.sin(a), 0))
    n = (radial * n2.x + V((0, 0, n2.y))).normalized()
    B = basis(n, V((0, 0, 1)) if abs(n.z) < 0.99 else V((0, 1, 0)))
    # en la base: X = tangente horizontal (a lo largo del aro), Y = hacia el centro/arriba
    hull.append(blob(radial * rr + V((0, 0, z)) - n * 0.012, (0.10, 0.065, 0.03), [M_WIN], 10, 6, B.to_4x4()))
casco = join(hull, "ovni_casco")

luces = ([], [])
N_LUCES = 12
for i in range(N_LUCES):
    a = (i + 0.5) * 2 * math.pi / N_LUCES
    el = math.radians(30)
    rr = RIM_R + RIM_r * math.cos(el)
    zz = RIM_r * RIM_ZS * math.sin(el)
    n = V((math.cos(a) * math.cos(el), math.sin(a) * math.cos(el), math.sin(el) / RIM_ZS)).normalized()
    c = V((math.cos(a) * rr, math.sin(a) * rr, zz)) - n * 0.015
    luces[i % 2].append(blob(c, (0.075, 0.075, 0.055), [M_LUZ_A if i % 2 == 0 else M_LUZ_B], 10, 6, basis(n).to_4x4()))
luz_a = join(luces[0], "ovni_luces_a")
luz_b = join(luces[1], "ovni_luces_b")

rayo = revolve("ovni_rayo", [(0.32, -0.22), (0.29, -0.30), (0.21, -0.35), (0.0, -0.355)], [0, 0, 0], [M_RAYO], 32)

# haz: cono abierto, alfa por vértice de 0.55 (arriba) a 0 (abajo)
bm = bmesh.new()
RINGS, SEGS = 7, 32
Z0, Z1, R0, R1 = -0.34, -1.75, 0.22, 0.78
rows = []
for j in range(RINGS):
    t = j / (RINGS - 1)
    z = Z0 + (Z1 - Z0) * t
    r = R0 + (R1 - R0) * t
    rows.append([bm.verts.new((r * math.cos(2 * math.pi * i / SEGS), r * math.sin(2 * math.pi * i / SEGS), z)) for i in range(SEGS)])
for j in range(RINGS - 1):
    for i in range(SEGS):
        i2 = (i + 1) % SEGS
        bm.faces.new((rows[j][i], rows[j + 1][i], rows[j + 1][i2], rows[j][i2]))
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
for f in bm.faces:               # normales hacia afuera
    if f.normal.dot(V((f.calc_center_median().x, f.calc_center_median().y, 0))) < 0:
        f.normal_flip()
uvl = bm.loops.layers.uv.new("UVMap")
for f in bm.faces:
    for lo in f.loops:
        co = lo.vert.co
        lo[uvl].uv = ((math.atan2(co.y, co.x) / (2 * math.pi)) % 1.0, 1.0 - (co.z - Z0) / (Z1 - Z0))
haz = new_obj("ovni_haz", bm, [M_HAZ])

# ------------------------------------------------------------------ gatito: cabeza en coordenadas locales (centro 0, cara a -Y)
hb = sphere_bm(28, 16)
for v in hb.verts:
    x, y, z = v.co
    wide = 1.0 + 0.10 * (-z) - 0.04 * z * z        # más ancha en los cachetes (abajo), tipo frijol/huevo
    v.co = V((x * HEAD_R.x * wide, y * HEAD_R.y * (1.0 + 0.04 * (-z)), z * HEAD_R.z * (0.93 if z < 0 else 1.0)))
bvh = BVHTree.FromBMesh(hb)

def surf(d, push=0.0):
    d = V(d).normalized()
    hit, nor, _, _ = bvh.ray_cast(d * 3.0, -d)
    return hit + nor * push, nor

def decal(center_dir, poly2d, mats, push, tangent_up=V((0, 0, 1))):
    """Calcomanía plana proyectada sobre la cabeza. poly2d = contorno [(u, v)] en el plano tangente."""
    c, n = surf(center_dir)
    B = basis(n, tangent_up)
    tx, ty = B.col[0], B.col[1]
    cu = sum(p[0] for p in poly2d) / len(poly2d)
    cv = sum(p[1] for p in poly2d) / len(poly2d)
    bm = bmesh.new()
    rings = []
    for s in (1.0, 0.66, 0.33):
        ring = []
        for u, v in poly2d:
            uu, vv = cu + (u - cu) * s, cv + (v - cv) * s
            p = c + tx * uu + ty * vv
            hit, nor, _, _ = bvh.ray_cast(p + n * 1.0, -n)
            ring.append(bm.verts.new(hit + nor * push))
        rings.append(ring)
    hit, nor, _, _ = bvh.ray_cast(c + tx * cu + ty * cv + n * 1.0, -n)
    mid = bm.verts.new(hit + nor * push)
    N = len(poly2d)
    for a, b in zip(rings, rings[1:]):
        for i in range(N):
            bm.faces.new((a[i], a[(i + 1) % N], b[(i + 1) % N], b[i]))
    for i in range(N):
        bm.faces.new((rings[-1][i], rings[-1][(i + 1) % N], mid))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for f in bm.faces:
        if f.normal.dot(n) < 0:
            f.normal_flip()
    return new_obj("decal", bm, mats)

def dir_az_el(az, el):
    az, el = math.radians(az), math.radians(el)
    return V((math.sin(az) * math.cos(el), -math.cos(az) * math.cos(el), math.sin(el)))

head_parts = [new_obj("cabeza", hb, [M_CAT, M_CAT_S])]

# ojos almendrados, párpado a media asta, caídos hacia afuera
EW, NPT = 0.36, 14
for s in (-1, 1):
    poly = []
    for i in range(NPT + 1):                      # párpado (arriba), de adentro hacia afuera
        t = i / NPT
        base = 0.04 + (-0.075 - 0.04) * t
        poly.append(((-EW / 2 + EW * t) * s, base + 0.03 * math.sin(math.pi * t)))
    for i in range(NPT - 1, 0, -1):               # curva de abajo, de afuera hacia adentro
        t = i / NPT
        base = 0.04 + (-0.075 - 0.04) * t
        poly.append(((-EW / 2 + EW * t) * s, base - 0.175 * math.sin(math.pi * t) ** 0.85))
    if s < 0:
        poly.reverse()
    d = dir_az_el(s * 31, 9)
    head_parts.append(decal(d, poly, [M_EYE], 0.010))
    # brillito: círculo chico arriba hacia adentro
    circ = [(-s * 0.035 + 0.038 * math.cos(2 * math.pi * k / 12), -0.03 + 0.038 * math.sin(2 * math.pi * k / 12)) for k in range(12)]
    head_parts.append(decal(d, circ, [M_SPARK], 0.018))

# naricita: triangulito redondeado
nose = []
for k in range(12):
    a = 2 * math.pi * k / 12 + math.pi / 2
    rr = 0.045 * (1.0 - 0.22 * math.cos(3 * (a - math.pi / 2)))
    nose.append((rr * math.cos(a) * 1.2, rr * math.sin(a) * 0.8))
nose.reverse()
head_parts.append(decal(dir_az_el(0, -12), nose, [M_NOSE], 0.010))

# orejas chicas puntiagudas
for s in (-1, 1):
    c, n = surf(V((s * 0.62, 0.08, 0.78)))
    ax = (n + V((s * 0.20, 0.05, 0.35))).normalized()
    head_parts.append(cone(c - ax * 0.06, c + ax * 0.27, 0.165, [M_CAT, M_CAT_S], 12))

# antenas con bolita
for s in (-1, 1):
    c, n = surf(V((s * 0.20, 0.18, 1.0)))
    pts = [c - n * 0.02, c + V((s * 0.02, 0.01, 0.13)), c + V((s * 0.07, 0.03, 0.25)), c + V((s * 0.15, 0.05, 0.34))]
    head_parts.append(sweep(pts, 0.032, [M_ANT, M_ANT_S]))
    knob = blob(pts[-1], (0.092, 0.092, 0.092), [M_ANT, M_ANT_S], 16, 10)
    head_parts.append(knob)

M_HEAD = Matrix.Translation(HEAD) @ Matrix.Rotation(TILT, 4, 'X')
for o in head_parts:
    o.data.transform(M_HEAD)

# sombra pintada de la cabeza (plano en coordenadas de mundo)
head_parts[0].data.update()
split_shade(head_parts[0], HEAD - LIGHT * 0.20, LIGHT)
for o in head_parts[1:]:
    if len(o.data.materials) == 2:
        bb = [o.matrix_world @ v.co for v in o.data.vertices]
        cen = sum(bb, V()) / len(bb)
        if o.data.materials[0] == M_ANT:
            split_shade(o, cen - LIGHT * 0.03, LIGHT)
        else:
            split_shade(o, HEAD - LIGHT * 0.20, LIGHT)

# cuerpecito dentro de la escotilla y patitas agarradas del borde
body = []
torso = blob((0, 0.02, 0.36), (0.31, 0.28, 0.24), [M_CAT, M_CAT_S], 18, 10)
split_shade(torso, V((0, 0.02, 0.36)) - LIGHT * 0.05, LIGHT)
body.append(torso)
for s in (-1, 1):
    pc = V((s * 0.26, -0.40, 0.385))
    paw = blob(pc, (0.105, 0.09, 0.07), [M_CAT, M_CAT_S], 14, 8)
    split_shade(paw, pc - LIGHT * 0.02, LIGHT)
    body.append(paw)
gato = join(head_parts + body, "ovni_gato")

# ------------------------------------------------------------------ contorno negro (casco invertido)
ink_parts = []
for o in (casco, luz_a, luz_b, rayo, gato):
    bm = bmesh.new(); bm.from_mesh(o.data)
    skip = {i for i, m_ in enumerate(o.data.materials) if m_ in NO_INK}
    if skip:
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index in skip], context='FACES')
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.normal_update()
    for v in bm.verts:
        v.co += v.normal * OUTLINE
    bmesh.ops.reverse_faces(bm, faces=bm.faces)
    for f in bm.faces:
        f.material_index = 0
    ink_parts.append(new_obj("ink", bm, [M_INK]))
contorno = join(ink_parts, "ovni_contorno")
while len(contorno.data.materials) > 1:
    contorno.data.materials.pop(index=1)
for p in contorno.data.polygons:
    p.material_index = 0

# ------------------------------------------------------------------ exportar
objs = [casco, luz_a, luz_b, rayo, haz, gato, contorno]
for o in objs:
    for p in o.data.polygons:
        p.use_smooth = True
tri = {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs}
pts = [v.co for o in objs if o is not haz for v in o.data.vertices]
mn = V((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
mx = V((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
print("TAMANO sin haz (x, y, z):", tuple(round(c, 3) for c in (mx - mn)), "z %.3f .. %.3f" % (mn.z, mx.z))
print("TRIANGULOS:", sum(tri.values()), tri)

out = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "ovni_gato.glb")
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=False, export_apply=True)
print("EXPORTADO", out, os.path.getsize(out), "bytes")

# ------------------------------------------------------------------ vista previa opcional
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
if "--preview" in argv:
    pdir = argv[argv.index("--preview") + 1]
    os.makedirs(pdir, exist_ok=True)
    bpy.ops.mesh.primitive_plane_add(size=30, location=(0, 0, -1.9))
    felt = bpy.data.materials.new("Pano"); felt.diffuse_color = (*lin("#1E8A4C"), 1)
    felt.use_nodes = True
    felt.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*lin("#1E8A4C"), 1)
    felt.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1.0
    bpy.context.active_object.data.materials.append(felt)
    try:
        scn.render.engine = 'BLENDER_EEVEE'
    except TypeError:
        scn.render.engine = 'BLENDER_EEVEE_NEXT'
    scn.view_settings.view_transform = 'Standard'
    w = bpy.data.worlds.new("w"); scn.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (1, 1, 1, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.6
    sun = bpy.data.objects.new("sol", bpy.data.lights.new("sol", 'SUN'))
    sun.data.energy = 3.0
    sun.data.angle = math.radians(12)
    sun.rotation_euler = (math.radians(20), math.radians(-12), 0)
    scn.collection.objects.link(sun)
    cd = bpy.data.cameras.new("cam"); cd.lens = 70
    cam = bpy.data.objects.new("cam", cd); scn.collection.objects.link(cam); scn.camera = cam
    tgt = V((0, 0, 0.35))
    e = math.radians(65)
    shots = (("ovni_prev_1.png", tgt + V((3.6, -4.6, 2.6)), 800),
             ("ovni_prev_2.png", tgt + V((0.0, -math.cos(e), math.sin(e))) * 7.0, 800),
             ("ovni_prev_3_150px.png", tgt + V((0.0, -math.cos(e), math.sin(e))) * 7.0, 150))
    for fname, loc, res in shots:
        scn.render.resolution_x = scn.render.resolution_y = res
        cam.location = loc
        cam.rotation_mode = 'QUATERNION'
        cam.rotation_quaternion = (tgt - V(loc)).to_track_quat('-Z', 'Y')
        scn.render.filepath = os.path.join(pdir, fname)
        bpy.ops.render.render(write_still=True)
        print("RENDER", scn.render.filepath)
