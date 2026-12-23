# Benelli M1 (.blend без материалов) -> assets/weapons/shotgun.glb. Ствол вдоль -Z, рукоять в нуле.
# blender -b --factory-startup --disable-autoexec _source/weapons/benelli.blend -P tools/build_shotgun.py -- <куда>
import bpy, sys, math, mathutils
out = sys.argv[-1]
parts = {"Cylinder": "steel", "Cylinder.001": "steel", "Cylinder.002": "brass", "Plane": "wood", "Plane.001": "receiver",
         "Plane.002": "wood", "Plane.003": "steel", "Plane.004": "steel", "Plane.005": "steel"}
colors = {"steel": ((0.035, 0.037, 0.042), 0.34, 1.0), "receiver": ((0.02, 0.021, 0.024), 0.42, 0.9), "brass": ((0.8, 0.55, 0.2), 0.3, 1.0), "wood": ((0.16, 0.065, 0.028), 0.42, 0.0)}
mats = {}
for n, (c, r, m) in colors.items():
    mat = bpy.data.materials.new(n); mat.use_nodes = True
    b = mat.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*c, 1); b.inputs["Roughness"].default_value = r; b.inputs["Metallic"].default_value = m
    mats[n] = mat
s = 1.02 / 4.66
fix = mathutils.Matrix.Scale(s, 4) @ mathutils.Matrix.Rotation(-math.pi / 2, 4, 'Z') @ mathutils.Matrix.Translation((-1.0, 0, -0.02))
dg = bpy.context.evaluated_depsgraph_get()
made = []
for name, kind in parts.items():
    o = bpy.data.objects[name]
    me = bpy.data.meshes.new_from_object(o.evaluated_get(dg)); me.transform(fix @ o.matrix_world)
    me.materials.clear(); me.materials.append(mats[kind])
    n = bpy.data.objects.new(kind + "_" + name.replace(".", ""), me); bpy.context.scene.collection.objects.link(n); made.append(n)
bpy.ops.object.select_all(action='DESELECT')
for o in made:
    o.select_set(True); bpy.context.view_layer.objects.active = o
    m = o.modifiers.new("b", 'BEVEL'); m.width = 0.0012; m.segments = 2; m.limit_method = 'ANGLE'; m.harden_normals = True
bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.smart_project(angle_limit=1.15); bpy.ops.object.mode_set(mode='OBJECT')
bpy.ops.object.shade_smooth()
bpy.ops.export_scene.gltf(filepath=out, use_selection=True, export_apply=True, export_yup=True)
print("SHOTGUN ok", [tuple(round(x, 2) for x in o.dimensions) for o in made][:3])
