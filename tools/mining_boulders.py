"""Build paired rock halves with a shared, non-planar fracture perimeter."""
import random

import bpy
import bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree

# Across the top, down the front, along the bottom and up the far side.
SEAM = [
    (0.11, 0.28, 1.68), (0.02, -0.13, 1.71), (0.10, -0.51, 1.6),
    (-0.07, -0.80, 1.36), (-0.03, -0.96, 1.16), (-0.18, -1.04, 0.94),
    (-0.04, -1.09, 0.67), (-0.1, -1.07, 0.49), (0.09, -1.01, 0.23),
    (0.03, -0.83, -0.18), (0.13, -0.1, -0.24), (-0.04, 0.71, -0.20),
    (-0.12, 0.97, 0.24), (0.01, 1.08, 0.48), (-0.12, 1.05, 0.80),
    (0.08, 0.97, 1.06), (-0.06, 0.91, 1.30), (0.13, 0.65, 1.53),
]


def mesh_object(name, triangles, material, parent):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([p for tri, _ in triangles for p in tri], [],
                     [(i, i+1, i+2) for i in range(0, 3*len(triangles), 3)])
    mesh.materials.append(material)
    colors = mesh.color_attributes.new(name="Mineral", type="FLOAT_COLOR", domain="POINT")
    for i, (_, color) in enumerate(triangles):
        for j in range(3):
            colors.data[3*i+j].color = (*color, 1)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.parent = parent
    return obj


def surface_line(tris, surface, path, direction, width, color):
    # Subdivide across facet edges so narrow fissures follow the actual rock.
    normal = Vector(direction).normalized()
    def project(p):
        hit = surface.ray_cast(p + normal * 3, -normal)[0]
        return hit + normal * 0.006 if hit is not None else None

    for k, (p, q) in enumerate(zip(path, path[1:])):
        p, q = Vector(p), Vector(q)
        across = normal.cross(q-p).normalized()
        previous = None
        for j in range(11):
            center = p.lerp(q, j/10)
            radius = width * (1 - (k+j/10)/(len(path)-1))
            a, b = project(center-across*radius), project(center+across*radius)
            if a is None or b is None:
                previous = None
                continue
            if previous:
                c, d = previous
                tris.extend([((c,a,b),color), ((c,b,d),color)])
            previous = (a,b)


def lump(triangles, rng, center, size, tint):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=1, radius=1.0)
    for v in bm.verts:
        v.co = Vector(center) + Vector([a*b for a,b in zip(v.co,size)]) * rng.uniform(.87,1.12)
    for f in bm.faces:
        triangles.append((tuple(v.co.copy() for v in f.verts), Vector(tint)*rng.uniform(.71,1.22)))
    bm.free()


def build_boulder(kind):
    root = bpy.data.objects.new(kind+"_node", None)
    bpy.context.collection.objects.link(root)
    material = bpy.data.materials.new(kind+"_facets")
    material.use_nodes = True
    nodes = material.node_tree.nodes
    colors = nodes.new("ShaderNodeVertexColor")
    colors.layer_name = "Mineral"
    colors.location = (-450, 140)
    shader = nodes.get("Principled BSDF")
    shader.inputs["Roughness"].default_value = 0.84
    material.node_tree.links.new(colors.outputs[0], shader.inputs["Base Color"])
    material.use_backface_culling = True
    for side, suffix in ((-1,"left"),(1,"right")):
        rng = random.Random(42+side)
        rings = [list(map(Vector, SEAM))]
        for x, scale in [(0.68,0.98), (1.1,0.76), (1.36,0.43)]:
            ring = []
            for _, y, z in SEAM:
                shift = rng.uniform(-0.044,0.044)
                ring.append(Vector((side*(x+shift), y*scale + rng.uniform(-.045,.045),
                                    .66+(z-.66)*scale+shift-.11*side*x)))
            rings.append(ring)
        rock = []
        def facet(p,q,r,inside=False):
            value = rng.uniform(.083,.098) if inside else rng.uniform(.21,.28)
            rock.append(((p,q,r) if side==1 else (r,q,p), (value*.91,value,value*1.12)))

        for inner, outer in zip(rings,rings[1:]):
            for j in range(len(SEAM)):
                facet(inner[j-1],inner[j],outer[j])
                facet(inner[j-1],outer[j],outer[j-1])
        for j in range(len(SEAM)):
            facet(rings[-1][j-1],rings[-1][j],Vector((side*1.45,0,.58)))
            facet(rings[0][j],rings[0][j-1],Vector((0,0,.74)),True)
        if side > 0:
            lump(rock,rng,(1.01,-.54,.375),(.64,.59,.59),(.22,.25,.29))
        else:
            lump(rock,rng,(-1.12,.47,.31),(.48,.48,.54),(.22,.25,.29))
        obj = mesh_object(kind+"_"+suffix,rock,material,root)
        surface = BVHTree.FromPolygons([v.co for v in obj.data.vertices],
                                       [p.vertices[:] for p in obj.data.polygons])
        cracks = []
        for index, sign in [(4,-1),(6,-1),(14,1),(16,1)]:
            x,y,z = SEAM[index]
            slope = .22 if (index==4 or index==14) else -.16
            path = [(x+side*.012,y,z),(side*.26,y,z+slope*.32),(side*.4,y,z+slope),
                    (side*.58,y,z+slope*.84),(side*.85,y,z+slope*1.55)]
            surface_line(cracks,surface,path,(0,sign,0),.022,(.012,.015,.022))
        mesh_object(kind+"_cracks_"+suffix,cracks,material,obj)
    return root
