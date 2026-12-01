import bpy
import bmesh
import math
from mathutils import Vector

# ---- settings ---------------------------------------------------------------
SPACING = 2.0                        # distance between grid lines
LINE_WIDTH = 0.08                    # thickness of each line
GRID_OFFSET = Vector((0.0, 0.0, 0.0))  # shift the grid (object local space)
AXES = (True, True, True)            # which axes get lines (X, Y, Z planes)
USE_WORLD_SCALE = True               # keep spacing/width in world units if the object is scaled
LINE_COLOR = (0.55, 1.0, 0.55, 1.0)
BASE_COLOR = (0.0, 0.0, 0.0, 1.0)
MAX_CUTS = 400                       # safety limit, each cut is a pass over the mesh

# ---- setup ------------------------------------------------------------------
obj = bpy.context.active_object
assert obj is not None and obj.type == 'MESH', "Select a mesh object first"
if obj.mode != 'OBJECT':
    bpy.ops.object.mode_set(mode='OBJECT')

me = obj.data
scale = obj.scale if USE_WORLD_SCALE else Vector((1.0, 1.0, 1.0))
spacing = [SPACING / abs(scale[i]) for i in range(3)]
half = [0.5 * LINE_WIDTH / abs(scale[i]) for i in range(3)]

# ---- cut the mesh along each line's two edges -------------------------------
bm = bmesh.new()
bm.from_mesh(me)

cuts = []
for axis in range(3):
    if not AXES[axis]:
        continue
    coords = [v.co[axis] - GRID_OFFSET[axis] for v in bm.verts]
    lo, hi = min(coords), max(coords)
    k_min = math.floor((lo - half[axis]) / spacing[axis])
    k_max = math.ceil((hi + half[axis]) / spacing[axis])
    for k in range(k_min, k_max + 1):
        for sign in (-1.0, 1.0):
            c = k * spacing[axis] + sign * half[axis]
            if lo < c < hi:
                cuts.append((axis, c + GRID_OFFSET[axis]))

assert len(cuts) <= MAX_CUTS, f"{len(cuts)} cuts needed, raise SPACING or MAX_CUTS"
print(f"Grid: {len(cuts)} cuts")

for axis, c in cuts:
    plane_co = Vector((0.0, 0.0, 0.0))
    plane_co[axis] = c
    plane_no = Vector((0.0, 0.0, 0.0))
    plane_no[axis] = 1.0
    bmesh.ops.bisect_plane(
        bm,
        geom=bm.verts[:] + bm.edges[:] + bm.faces[:],
        dist=1e-6,
        plane_co=plane_co,
        plane_no=plane_no,
    )

bm.to_mesh(me)
bm.free()
me.update()

# ---- recreate the color attribute per face corner ---------------------------
name, data_type = "Col", 'FLOAT_COLOR'
existing = me.color_attributes.active_color
if existing is not None:
    name, data_type = existing.name, existing.data_type
    me.color_attributes.remove(existing)

attr = me.color_attributes.new(name=name, type=data_type, domain='CORNER')

def in_band(value, axis):
    s = spacing[axis]
    d = abs(((value + 0.5 * s) % s) - 0.5 * s)  # distance to nearest line center
    return d <= half[axis]

colors = [0.0] * (len(me.loops) * 4)
for poly in me.polygons:
    c = poly.center
    on_line = any(AXES[a] and in_band(c[a] - GRID_OFFSET[a], a) for a in range(3))
    rgba = LINE_COLOR if on_line else BASE_COLOR
    for li in range(poly.loop_start, poly.loop_start + poly.loop_total):
        colors[4 * li:4 * li + 4] = rgba

attr.data.foreach_set("color", colors)

try:
    me.color_attributes.active_color = attr
    me.color_attributes.render_color_index = me.color_attributes.find(name)
except Exception:
    pass

me.update()
print("Done")