# Genera assets/models/porteria.glb (Blender 5.x, en fondo):
#   blender -b -P assets/models/src/porteria_gen.py
# Origen: centro de la boca, a ras del piso. La red se va hacia +Y de Blender (-Z en Godot).
import bpy, bmesh, math, os

GW = 3.1      # x de los postes
HT = 1.6      # altura del travesaño
DP = 2.0      # fondo de la red
HB = 0.9      # altura de la barra de atrás
PR = 0.17     # radio de los postes

bpy.ops.wm.read_factory_settings(use_empty=True)
scn = bpy.context.scene

def mat(name, rgb, alpha=1.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*rgb, alpha)
    b.inputs["Roughness"].default_value = 0.6
    if alpha < 1.0:
        b.inputs["Alpha"].default_value = alpha
    return m

M_POST = mat("Poste", (0.97, 0.97, 0.95))
M_STRIPE = mat("Franja", (0.86, 0.12, 0.14))
M_NET = mat("Red", (0.93, 0.93, 0.90))
M_FRAME = mat("Marco", (0.75, 0.75, 0.72))

def tube(name, a, b, r, m, verts=12):
    a = mathutils.Vector(a); b = mathutils.Vector(b)
    d = b - a
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=d.length, location=(a + b) / 2)
    o = bpy.context.active_object
    o.name = name
    o.rotation_mode = 'QUATERNION'
    o.rotation_quaternion = d.to_track_quat('Z', 'Y')
    o.data.materials.append(m)
    return o

import mathutils
parts = []
# postes y travesaño con franjas rojas (como portería de barrio)
for sx in (-1, 1):
    parts.append(tube("poste", (sx * GW, 0, 0), (sx * GW, 0, HT), PR, M_POST))
    for k in range(3):
        z0 = 0.15 + k * 0.5
        parts.append(tube("franja", (sx * GW, 0, z0), (sx * GW, 0, z0 + 0.2), PR + 0.012, M_STRIPE))
parts.append(tube("travesano", (-GW - PR, 0, HT), (GW + PR, 0, HT), PR, M_POST))
for k in range(-2, 3):
    x0 = k * 1.25
    parts.append(tube("franja", (x0 - 0.12, 0, HT), (x0 + 0.12, 0, HT), PR + 0.012, M_STRIPE))
# marco de atrás (delgado)
fr = 0.05
for sx in (-1, 1):
    parts.append(tube("marco", (sx * GW, DP, 0), (sx * GW, DP, HB), fr, M_FRAME, 8))
    parts.append(tube("marco", (sx * GW, 0, HT), (sx * GW, DP, HB), fr, M_FRAME, 8))
    parts.append(tube("marco", (sx * GW, 0, 0.02), (sx * GW, DP, 0.02), fr, M_FRAME, 8))
parts.append(tube("marco", (-GW, DP, HB), (GW, DP, HB), fr, M_FRAME, 8))

# red: superficies cuadriculadas convertidas en hilos (wireframe)
def net_quad(name, p0, p1, p2, p3, nu, nv):
    bm = bmesh.new()
    vs = []
    for j in range(nv + 1):
        row = []
        for i in range(nu + 1):
            u = i / nu; v = j / nv
            a = p0.lerp(p1, u); b = p3.lerp(p2, u)
            row.append(bm.verts.new(a.lerp(b, v)))
        vs.append(row)
    for j in range(nv):
        for i in range(nu):
            bm.faces.new((vs[j][i], vs[j][i + 1], vs[j + 1][i + 1], vs[j + 1][i]))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me)
    scn.collection.objects.link(o)
    me.materials.append(M_NET)
    w = o.modifiers.new("hilos", 'WIREFRAME')
    w.thickness = 0.035
    w.use_even_offset = True
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.modifier_apply(modifier="hilos")
    o.select_set(False)
    return o

V = mathutils.Vector
cell = 0.42
top = net_quad("red_techo", V((-GW, 0, HT)), V((GW, 0, HT)), V((GW, DP, HB)), V((-GW, DP, HB)),
    int(2 * GW / cell), int(math.hypot(DP, HT - HB) / cell))
back = net_quad("red_fondo", V((-GW, DP, HB)), V((GW, DP, HB)), V((GW, DP, 0)), V((-GW, DP, 0)),
    int(2 * GW / cell), max(2, int(HB / cell)))
sides = []
for sx in (-1, 1):
    # lado: trapecio (boca alta, fondo bajo)
    sides.append(net_quad("red_lado", V((sx * GW, 0, HT)), V((sx * GW, DP, HB)), V((sx * GW, DP, 0)), V((sx * GW, 0, 0)),
        int(DP / cell), int(HT / cell)))

# juntar en dos objetos: "porteria_marco" (postes) y "porteria_red"
def join(objs, name):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    for o in objs:
        bpy.context.view_layer.objects.active = o
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    o = bpy.context.active_object
    o.name = name
    bpy.ops.object.shade_smooth()
    return o

join(parts, "porteria_marco")
join([top, back] + sides, "porteria_red")

out = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "porteria.glb")
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=False, export_apply=True)
print("EXPORTADO", out)
