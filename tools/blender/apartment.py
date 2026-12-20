"""
druk — apartment scenario builder
Generates the first playable space (a small Japanese apartment) from the
floorplan in reference/floorplan.png.

Run:
    blender --background --python tools/blender/apartment.py

Output:
    assets/models/apartment.glb

Coordinate convention:
    Blender X = plan east, Blender Y = -plan south (so glTF/Godot +Z is south),
    Blender Z = up. 1 unit = 1 metre.
Plan was traced from the reference image at 0.0105 m/px.
"""

import bpy
import math
import os

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "models", "apartment.glb")

WALL_H = 2.4
EXT_T = 0.16
INT_T = 0.09

# ---------------------------------------------------------------------------
# cleanup
# ---------------------------------------------------------------------------

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.unit_settings.system = "METRIC"
scene.unit_settings.scale_length = 1.0


def collection(name):
    c = bpy.data.collections.get(name)
    if c is None:
        c = bpy.data.collections.new(name)
        scene.collection.children.link(c)
    return c


COL_FLOORS = collection("Floors")
COL_WALLS = collection("Walls")
COL_FIXTURES = collection("Fixtures")
COL_DOORS = collection("Doors")
COL_WINDOWS = collection("Windows")
COL_BALCONY = collection("Balcony")
COL_EXTERIOR = collection("Exterior")

# ---------------------------------------------------------------------------
# materials
# ---------------------------------------------------------------------------

_mats = {}


def mat(name, rgb, alpha=1.0, rough=0.85, metal=0.0):
    if name in _mats:
        return _mats[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.use_backface_culling = False
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if alpha < 1.0:
        bsdf.inputs["Alpha"].default_value = alpha
        m.blend_method = "BLEND"
        m.use_transparency_overlap = False
    _mats[name] = m
    return m


M_WALL = mat("wall_plaster", (0.82, 0.80, 0.76))
M_WALL_EXT = mat("wall_exterior", (0.52, 0.50, 0.47))
M_TRIM = mat("trim_dark", (0.20, 0.17, 0.14))
M_WOOD = mat("wood_dark", (0.40, 0.27, 0.16))
M_WOOD_LT = mat("wood_light", (0.62, 0.48, 0.32))
M_DOOR = mat("door_panel", (0.47, 0.35, 0.23))
M_SLIDE = mat("sliding_panel", (0.58, 0.48, 0.36))
M_GLASS = mat("glass", (0.62, 0.74, 0.80), alpha=0.35, rough=0.15)
M_WHITE = mat("fixture_white", (0.88, 0.88, 0.86), rough=0.4)
M_CERAMIC = mat("fixture_ceramic", (0.90, 0.92, 0.92), rough=0.25)
M_STEEL = mat("steel", (0.55, 0.57, 0.58), rough=0.35, metal=0.7)
M_DARK = mat("dark_plastic", (0.10, 0.10, 0.11), rough=0.6)
M_FAUCET = mat("faucet", (0.72, 0.73, 0.72), rough=0.25, metal=0.9)

F_FLOOR_ROOM = mat("floor_room", (0.80, 0.71, 0.58))
F_FLOOR_CLOSET = mat("floor_closet", (0.60, 0.57, 0.66))
F_FLOOR_WET = mat("floor_wet", (0.68, 0.78, 0.82), rough=0.4)
F_FLOOR_LDK = mat("floor_ldk", (0.86, 0.80, 0.65))
F_FLOOR_HALL = mat("floor_hall", (0.73, 0.64, 0.51))
F_FLOOR_GENKAN = mat("floor_genkan", (0.46, 0.46, 0.47), rough=0.6)
F_FLOOR_BALCONY = mat("floor_balcony", (0.50, 0.50, 0.48), rough=0.9)
F_FLOOR_OUTSIDE = mat("floor_outside", (0.36, 0.36, 0.36), rough=0.9)
F_STREET = mat("floor_street", (0.30, 0.30, 0.31), rough=0.95)

# ---------------------------------------------------------------------------
# primitives
# ---------------------------------------------------------------------------


def _link(obj, coll):
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    coll.objects.link(obj)


def box(name, x0, x1, z0, z1, y0, y1, material, coll):
    """Axis-aligned box. x/z are plan coords, y is height (up)."""
    cx, cz, cy = (x0 + x1) / 2, (z0 + z1) / 2, (y0 + y1) / 2
    sx, sz, sy = abs(x1 - x0), abs(z1 - z0), abs(y1 - y0)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(cx, -cz, cy))
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = (sx, sz, sy)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(material)
    _link(obj, coll)
    return obj


def cyl(name, x, z, y0, y1, radius, material, coll, verts=12):
    bpy.ops.mesh.primitive_cylinder_add(
        vertices=verts, radius=radius, depth=abs(y1 - y0),
        location=(x, -z, (y0 + y1) / 2),
    )
    obj = bpy.context.active_object
    obj.name = name
    obj.data.materials.append(material)
    _link(obj, coll)
    return obj


# ---------------------------------------------------------------------------
# plan coordinates (metres)
# ---------------------------------------------------------------------------

# X grid (west -> east)
X_L = 0.0
X_ROOM_E = 2.47      # room | closet
X_WASH_W = 2.70      # LDK main | washroom/hall
X_CLOSET_E = 3.62    # closet | bath, hall | storage
X_KITCHEN_E = 4.22   # LDK kitchen extension / genkan east boundary
X_STEP = 4.48        # washroom | WC
X_R = 5.38           # east outer wall (bath/WC)

# Z grid (north -> south)
Z_N = 0.0
Z_BATH_S = 1.50
Z_CLOSET_S = 1.61
Z_WC_N = 1.76
Z_ROOM_S = 2.32
Z_WC_S = 2.97
Z_WASH_S = 3.39
Z_KITCHEN_N = 3.39
Z_KITCHEN_S = 5.86
Z_HALL_N = 5.86
Z_STORAGE_S = 6.49
Z_HALL_S = 6.80
Z_GENKAN_S = 7.59
Z_LDK_S = 7.96
Z_BALCONY_S = 8.76
Z_OUTSIDE_S = 9.11

# ---------------------------------------------------------------------------
# floors
# ---------------------------------------------------------------------------

FLOOR_T = 0.10

# 洋室 3.7
box("floor_room", 0.07, X_ROOM_E, 0.07, Z_ROOM_S, -FLOOR_T, 0.0, F_FLOOR_ROOM, COL_FLOORS)
# クローク
box("floor_closet", X_ROOM_E, X_CLOSET_E, 0.07, Z_CLOSET_S, -FLOOR_T, 0.0, F_FLOOR_CLOSET, COL_FLOORS)
# 浴室
box("floor_bath", X_CLOSET_E, X_R, 0.07, Z_CLOSET_S, -FLOOR_T, 0.0, F_FLOOR_WET, COL_FLOORS)
# 洗面
box("floor_washroom", X_WASH_W, X_STEP, Z_CLOSET_S, Z_WASH_S, -FLOOR_T, 0.0, F_FLOOR_WET, COL_FLOORS)
# small filler for the enclosed cavity behind the room/closet/washroom walls
box("floor_wash_cavity", X_ROOM_E, X_WASH_W, Z_CLOSET_S, Z_ROOM_S, -FLOOR_T, 0.0, F_FLOOR_WET, COL_FLOORS)
# WC (extends under the duct strip so there is no void)
box("floor_wc", X_STEP, X_R, Z_CLOSET_S, Z_WC_S, -FLOOR_T, 0.0, F_FLOOR_WET, COL_FLOORS)
# LDK main (west strip)
box("floor_ldk", 0.07, X_WASH_W, Z_ROOM_S, Z_LDK_S, -FLOOR_T, 0.0, F_FLOOR_LDK, COL_FLOORS)
# LDK kitchen extension
box("floor_kitchen", X_WASH_W, X_KITCHEN_E, Z_KITCHEN_N, Z_KITCHEN_S, -FLOOR_T, 0.0, F_FLOOR_LDK, COL_FLOORS)
# ホール
box("floor_hall", X_WASH_W, X_CLOSET_E, Z_HALL_N, Z_HALL_S, -FLOOR_T, 0.0, F_FLOOR_HALL, COL_FLOORS)
# 収納 (extended to the genkan wall so the dead corner has floor)
box("floor_storage", X_CLOSET_E, X_KITCHEN_E, Z_HALL_N, Z_HALL_S, -FLOOR_T, 0.0, F_FLOOR_HALL, COL_FLOORS)
# 玄関 (flush with interior floor for smooth traversal)
box("floor_genkan", X_WASH_W, X_KITCHEN_E, Z_HALL_S, Z_GENKAN_S, -FLOOR_T, 0.0, F_FLOOR_GENKAN, COL_FLOORS)

# ---------------------------------------------------------------------------
# walls
# ---------------------------------------------------------------------------


def wall_x(name, x0, x1, z, thick, material, coll, openings=None, h=WALL_H):
    """Wall running along X at plan-z. openings: [(x0, x1, sill, head)]."""
    openings = sorted(openings or [])
    cur = x0
    idx = 0
    for (a, b, sill, head) in openings:
        a = max(a, x0)
        b = min(b, x1)
        if a > cur:
            box(f"{name}_{idx}", cur, a, z - thick / 2, z + thick / 2, 0.0, h, material, coll)
            idx += 1
        if sill > 0:
            box(f"{name}_{idx}_sill", a, b, z - thick / 2, z + thick / 2, 0.0, sill, material, coll)
            idx += 1
        if head < h:
            box(f"{name}_{idx}_head", a, b, z - thick / 2, z + thick / 2, head, h, material, coll)
            idx += 1
        cur = b
    if cur < x1:
        box(f"{name}_{idx}", cur, x1, z - thick / 2, z + thick / 2, 0.0, h, material, coll)


def wall_z(name, z0, z1, x, thick, material, coll, openings=None, h=WALL_H):
    """Wall running along Z at plan-x. openings: [(z0, z1, sill, head)]."""
    openings = sorted(openings or [])
    cur = z0
    idx = 0
    for (a, b, sill, head) in openings:
        a = max(a, z0)
        b = min(b, z1)
        if a > cur:
            box(f"{name}_{idx}", x - thick / 2, x + thick / 2, cur, a, 0.0, h, material, coll)
            idx += 1
        if sill > 0:
            box(f"{name}_{idx}_sill", x - thick / 2, x + thick / 2, a, b, 0.0, sill, material, coll)
            idx += 1
        if head < h:
            box(f"{name}_{idx}_head", x - thick / 2, x + thick / 2, a, b, head, h, material, coll)
            idx += 1
        cur = b
    if cur < z1:
        box(f"{name}_{idx}", x - thick / 2, x + thick / 2, cur, z1, 0.0, h, material, coll)


# --- exterior perimeter (clockwise from NW) ---
# North wall: room window + bath window
wall_x("ext_north", X_L, X_R, Z_N, EXT_T, M_WALL_EXT, COL_WALLS, [
    (0.65, 1.85, 0.95, 2.05),   # 洋室 window
    (4.05, 4.95, 1.25, 2.05),   # 浴室 window
])
# East wall of bath + WC
wall_z("ext_east_upper", Z_N, Z_WC_S, X_R, EXT_T, M_WALL_EXT, COL_WALLS)
# Step under WC to washroom
wall_x("ext_step_wc", X_STEP, X_R, Z_WC_S, EXT_T, M_WALL_EXT, COL_WALLS)
# East wall of washroom strip (below WC)
wall_z("ext_east_wash", Z_WC_S, Z_WASH_S, X_STEP, EXT_T, M_WALL_EXT, COL_WALLS)
# Step to kitchen wall
wall_x("ext_step_kitchen", X_KITCHEN_E, X_STEP, Z_WASH_S, EXT_T, M_WALL_EXT, COL_WALLS)
# East wall of kitchen/storage/hall/genkan
wall_z("ext_east_lower", Z_KITCHEN_N, Z_GENKAN_S, X_KITCHEN_E, EXT_T, M_WALL_EXT, COL_WALLS, [
    (4.15, 5.05, 0.95, 2.05),   # kitchen window
])
# Genkan front wall (front door)
wall_x("ext_genkan_front", X_WASH_W, X_KITCHEN_E, Z_GENKAN_S, EXT_T, M_WALL_EXT, COL_WALLS, [
    (2.92, 3.78, 0.0, 2.05),    # front door
])
# West wall of genkan (short return up to LDK south wall)
wall_z("ext_genkan_west", Z_GENKAN_S, Z_LDK_S, X_WASH_W, EXT_T, M_WALL_EXT, COL_WALLS)
# LDK south wall (balcony sliding door)
wall_x("ext_south_ldk", X_L, X_WASH_W, Z_LDK_S, EXT_T, M_WALL_EXT, COL_WALLS, [
    (0.80, 2.05, 0.05, 2.10),   # balcony sliding door
])
# West wall (LDK window)
wall_z("ext_west", Z_N, Z_LDK_S, X_L, EXT_T, M_WALL_EXT, COL_WALLS, [
    (2.85, 4.15, 0.95, 2.05),   # LDK window
])

# --- interior partitions ---
# 洋室 east wall (room | closet), closet sliding opening
wall_z("int_room_east", Z_N, Z_ROOM_S, X_ROOM_E, INT_T, M_WALL, COL_WALLS, [
    (0.35, 1.45, 0.0, 2.05),    # closet sliding doors
])
# 洋室 south wall (room | LDK), sliding opening
wall_x("int_room_south", X_L, X_WASH_W, Z_ROOM_S, INT_T, M_WALL, COL_WALLS, [
    (0.55, 1.95, 0.0, 2.05),    # room sliding doors
])
# closet | bath
wall_z("int_closet_east", Z_N, Z_CLOSET_S, X_CLOSET_E, INT_T, M_WALL, COL_WALLS)
# bath south wall (bath | washroom/WC), bath door
wall_x("int_bath_south", X_CLOSET_E, X_R, Z_BATH_S, INT_T, M_WALL, COL_WALLS, [
    (3.80, 4.40, 0.0, 2.0),     # bath door
])
# closet south wall
wall_x("int_closet_south", X_ROOM_E, X_CLOSET_E, Z_CLOSET_S, INT_T, M_WALL, COL_WALLS)
# washroom west wall (LDK | washroom)
wall_z("int_wash_west", Z_CLOSET_S, Z_WASH_S, X_WASH_W, INT_T, M_WALL, COL_WALLS)
# washroom | WC wall with WC door (shifted north so it clears the toilet)
wall_z("int_wc_west", Z_BATH_S, Z_WC_S, X_STEP, INT_T, M_WALL, COL_WALLS, [
    (1.88, 2.48, 0.0, 2.0),     # WC door
])
# duct wall between bath and WC
wall_x("int_wc_north", X_STEP, X_R, Z_WC_N, INT_T, M_WALL, COL_WALLS)
# washroom south wall (washroom | LDK/kitchen), door on the west side
wall_x("int_wash_south", X_WASH_W, X_STEP, Z_WASH_S, INT_T, M_WALL, COL_WALLS, [
    (2.85, 3.50, 0.0, 2.0),     # washroom door
])
# LDK | hall wall with doorway
wall_z("int_hall_west", Z_HALL_N, Z_HALL_S, X_WASH_W, INT_T, M_WALL, COL_WALLS, [
    (5.96, 6.62, 0.0, 2.05),    # hall opening
])
# hall | storage wall with storage door
wall_z("int_storage_west", Z_HALL_N, Z_HALL_S, X_CLOSET_E, INT_T, M_WALL, COL_WALLS, [
    (5.98, 6.42, 0.0, 2.0),     # storage door
])
# storage south wall
wall_x("int_storage_south", X_CLOSET_E, X_KITCHEN_E, Z_STORAGE_S, INT_T, M_WALL, COL_WALLS)
# hall | genkan wall with passage
wall_x("int_genkan_north", X_WASH_W, X_KITCHEN_E, Z_HALL_S, INT_T, M_WALL, COL_WALLS, [
    (2.86, 3.62, 0.0, 2.05),    # hall-genkan opening
])
# genkan west wall (LDK | genkan)
wall_z("int_genkan_west", Z_HALL_S, Z_GENKAN_S, X_WASH_W, INT_T, M_WALL, COL_WALLS)

# ---------------------------------------------------------------------------
# windows / glazing
# ---------------------------------------------------------------------------


def window_x(name, x0, x1, z, sill, head, coll=COL_WINDOWS):
    """Glazed opening in an X-running wall."""
    box(f"{name}_glass", x0, x1, z - 0.015, z + 0.015, sill, head, M_GLASS, coll)
    box(f"{name}_frame_top", x0, x1, z - 0.04, z + 0.04, head - 0.05, head, M_TRIM, coll)
    box(f"{name}_frame_bot", x0, x1, z - 0.04, z + 0.04, sill, sill + 0.05, M_TRIM, coll)
    box(f"{name}_frame_l", x0, x0 + 0.05, z - 0.04, z + 0.04, sill, head, M_TRIM, coll)
    box(f"{name}_frame_r", x1 - 0.05, x1, z - 0.04, z + 0.04, sill, head, M_TRIM, coll)
    mid = (x0 + x1) / 2
    box(f"{name}_mullion", mid - 0.025, mid + 0.025, z - 0.04, z + 0.04, sill, head, M_TRIM, coll)


def window_z(name, z0, z1, x, sill, head, coll=COL_WINDOWS):
    """Glazed opening in a Z-running wall."""
    box(f"{name}_glass", x - 0.015, x + 0.015, z0, z1, sill, head, M_GLASS, coll)
    box(f"{name}_frame_top", x - 0.04, x + 0.04, z0, z1, head - 0.05, head, M_TRIM, coll)
    box(f"{name}_frame_bot", x - 0.04, x + 0.04, z0, z1, sill, sill + 0.05, M_TRIM, coll)
    box(f"{name}_frame_n", x - 0.04, x + 0.04, z0, z0 + 0.05, sill, head, M_TRIM, coll)
    box(f"{name}_frame_s", x - 0.04, x + 0.04, z1 - 0.05, z1, sill, head, M_TRIM, coll)
    mid = (z0 + z1) / 2
    box(f"{name}_mullion", x - 0.04, x + 0.04, mid - 0.025, mid + 0.025, sill, head, M_TRIM, coll)


window_x("win_room", 0.65, 1.85, Z_N, 0.95, 2.05)
window_x("win_bath", 4.05, 4.95, Z_N, 1.25, 2.05)
window_z("win_ldk_west", 2.85, 4.15, X_L, 0.95, 2.05)
window_z("win_kitchen", 4.15, 5.05, X_KITCHEN_E, 0.95, 2.05)

# balcony sliding door (glass)
window_x("balcony_door_glass", 0.80, 2.05, Z_LDK_S, 0.05, 2.10)
box("balcony_door_frame_l", 0.80, 0.86, Z_LDK_S - 0.05, Z_LDK_S + 0.05, 0.05, 2.10, M_SLIDE, COL_DOORS)
box("balcony_door_frame_r", 1.99, 2.05, Z_LDK_S - 0.05, Z_LDK_S + 0.05, 0.05, 2.10, M_SLIDE, COL_DOORS)
box("balcony_door_mullion", 1.40, 1.46, Z_LDK_S - 0.05, Z_LDK_S + 0.05, 0.05, 2.10, M_SLIDE, COL_DOORS)

# ---------------------------------------------------------------------------
# doors / sliding doors
# ---------------------------------------------------------------------------

# 洋室 sliding doors (two panels, slightly apart)
box("slide_room_a", 0.55, 1.28, Z_ROOM_S - 0.035, Z_ROOM_S, 0.0, 2.05, M_SLIDE, COL_DOORS)
box("slide_room_b", 1.22, 1.95, Z_ROOM_S, Z_ROOM_S + 0.035, 0.0, 2.05, M_SLIDE, COL_DOORS)
box("slide_room_trim", 0.55, 1.95, Z_ROOM_S - 0.05, Z_ROOM_S + 0.05, 2.05, 2.12, M_TRIM, COL_DOORS)

# closet sliding doors: four narrow panels, two per side, stacking into wall
box("slide_closet_a", X_ROOM_E - 0.035, X_ROOM_E, 0.35, 0.63, 0.0, 2.05, M_SLIDE, COL_DOORS)
box("slide_closet_b", X_ROOM_E, X_ROOM_E + 0.035, 0.62, 0.90, 0.0, 2.05, M_SLIDE, COL_DOORS)
box("slide_closet_c", X_ROOM_E - 0.035, X_ROOM_E, 0.90, 1.18, 0.0, 2.05, M_SLIDE, COL_DOORS)
box("slide_closet_d", X_ROOM_E, X_ROOM_E + 0.035, 1.17, 1.45, 0.0, 2.05, M_SLIDE, COL_DOORS)

# bath door (closed, simple panel)
box("door_bath", 3.80, 4.40, Z_BATH_S - 0.03, Z_BATH_S + 0.03, 0.0, 2.0, M_DOOR, COL_DOORS)
box("door_bath_handle", 4.32, 4.38, Z_BATH_S - 0.07, Z_BATH_S - 0.03, 0.95, 1.05, M_STEEL, COL_DOORS)

# WC door (closed)
box("door_wc", X_STEP - 0.03, X_STEP + 0.03, 1.88, 2.48, 0.0, 2.0, M_DOOR, COL_DOORS)
box("door_wc_handle", X_STEP - 0.07, X_STEP - 0.03, 2.34, 2.40, 0.95, 1.05, M_STEEL, COL_DOORS)

# storage door (closed)
box("door_storage", X_CLOSET_E - 0.03, X_CLOSET_E + 0.03, 5.98, 6.42, 0.0, 2.0, M_DOOR, COL_DOORS)
box("door_storage_handle", X_CLOSET_E - 0.07, X_CLOSET_E - 0.03, 6.32, 6.38, 0.95, 1.05, M_STEEL, COL_DOORS)

# front door (slightly ajar: rotated panel hinged at the west jamb)
pivot_x, pivot_z = 2.92, Z_GENKAN_S
angle = math.radians(-18.0)
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 0))
front = bpy.context.active_object
front.name = "door_front"
front.scale = (0.86, 0.05, 2.03)
bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
front.location = (pivot_x + 0.43 * math.cos(angle), -(pivot_z + 0.43 * math.sin(angle)), 1.015)
front.rotation_euler[2] = -angle
front.data.materials.append(M_DOOR)
_link(front, COL_DOORS)
# door frame
box("front_frame_l", 2.86, 2.92, Z_GENKAN_S - 0.06, Z_GENKAN_S + 0.06, 0.0, 2.10, M_TRIM, COL_DOORS)
box("front_frame_r", 3.78, 3.84, Z_GENKAN_S - 0.06, Z_GENKAN_S + 0.06, 0.0, 2.10, M_TRIM, COL_DOORS)
box("front_frame_top", 2.86, 3.84, Z_GENKAN_S - 0.06, Z_GENKAN_S + 0.06, 2.05, 2.12, M_TRIM, COL_DOORS)
# (front step removed: entry tiles are flush with the genkan floor)

# ---------------------------------------------------------------------------
# fixtures & furniture
# ---------------------------------------------------------------------------

# --- 浴室 (bath): bathtub along the north wall ---
box("tub_body", 3.95, 5.15, 0.12, 0.82, 0.0, 0.55, M_WHITE, COL_FIXTURES)
box("tub_inner", 4.08, 5.02, 0.22, 0.72, 0.48, 0.56, mat("tub_water", (0.36, 0.52, 0.58), rough=0.2), COL_FIXTURES)
box("tub_apron", 3.95, 5.15, 0.80, 0.84, 0.0, 0.55, M_CERAMIC, COL_FIXTURES)
# shower head / tap on wall
cyl("bath_tap", 4.5, 0.18, 0.0, 0.95, 0.03, M_FAUCET, COL_FIXTURES, 8)

# --- WC ---
# toilet against the south wall, facing north (clear of the door on the west)
box("wc_tank", 4.70, 5.14, 2.62, 2.86, 0.45, 0.85, M_CERAMIC, COL_FIXTURES)
cyl("wc_bowl", 4.92, 2.35, 0.0, 0.42, 0.19, M_CERAMIC, COL_FIXTURES, 12)
box("wc_seat_top", 4.75, 5.09, 2.16, 2.54, 0.40, 0.45, M_WHITE, COL_FIXTURES)

# --- 洗面 (washroom): washing machine + vanity ---
box("washing_machine", 2.82, 3.42, 1.72, 2.32, 0.0, 0.88, M_WHITE, COL_FIXTURES)
box("washing_machine_lid", 2.88, 3.36, 1.78, 2.26, 0.88, 0.90, M_STEEL, COL_FIXTURES)
box("vanity", 3.58, 4.42, 2.94, 3.33, 0.0, 0.82, M_WHITE, COL_FIXTURES)
box("vanity_top", 3.56, 4.44, 2.92, 3.34, 0.80, 0.86, M_CERAMIC, COL_FIXTURES)
cyl("basin", 4.00, 3.14, 0.86, 0.90, 0.20, mat("basin_inner", (0.55, 0.62, 0.64), rough=0.3), COL_FIXTURES, 14)
cyl("vanity_faucet", 4.00, 3.28, 0.86, 1.06, 0.02, M_FAUCET, COL_FIXTURES, 8)
# mirror mounted flat on the solid wall above the vanity
box("mirror", 3.66, 4.34, 3.325, 3.345, 1.10, 1.85, mat("mirror", (0.65, 0.72, 0.76), rough=0.1, metal=0.6), COL_FIXTURES)

# --- LDK kitchen: L-shaped counter along the south/east of the kitchen nook ---
box("kitchen_counter", X_WASH_W + 0.02, X_KITCHEN_E - 0.02, 5.20, 5.82, 0.0, 0.86, M_WOOD_LT, COL_FIXTURES)
box("kitchen_top", X_WASH_W + 0.02, X_KITCHEN_E - 0.02, 5.18, 5.84, 0.86, 0.92, M_CERAMIC, COL_FIXTURES)
# sink
box("kitchen_sink", 2.80, 3.40, 5.34, 5.72, 0.90, 0.94, mat("sink_inner", (0.60, 0.64, 0.66), rough=0.3, metal=0.4), COL_FIXTURES)
cyl("kitchen_faucet", 3.10, 5.76, 0.92, 1.14, 0.02, M_FAUCET, COL_FIXTURES, 8)
# stove
box("stove_top", 3.60, 4.12, 5.32, 5.74, 0.92, 0.96, M_DARK, COL_FIXTURES)
cyl("stove_burner_a", 3.74, 5.53, 0.96, 0.98, 0.10, M_STEEL, COL_FIXTURES, 12)
cyl("stove_burner_b", 3.98, 5.53, 0.96, 0.98, 0.10, M_STEEL, COL_FIXTURES, 12)
# fridge in kitchen nook (north-east corner)
box("fridge", 3.72, 4.14, 3.50, 4.14, 0.0, 1.65, M_WHITE, COL_FIXTURES)
box("fridge_handle", 3.68, 3.70, 3.62, 3.66, 0.85, 1.35, M_STEEL, COL_FIXTURES)

# LDK low table (chabudai) + cushions
box("table_top", 1.15, 1.95, 4.35, 5.05, 0.32, 0.36, M_WOOD, COL_FIXTURES)
for i, (lx, lz) in enumerate([(1.20, 4.40), (1.85, 4.40), (1.20, 4.95), (1.85, 4.95)]):
    box(f"table_leg_{i}", lx, lx + 0.05, lz, lz + 0.05, 0.0, 0.32, M_WOOD, COL_FIXTURES)
for i, (cx, cz) in enumerate([(0.90, 4.35), (2.15, 4.40)]):
    box(f"cushion_{i}", cx, cx + 0.42, cz, cz + 0.42, 0.0, 0.07, mat(f"cushion_{i}", (0.45, 0.36, 0.30)), COL_FIXTURES)

# 洋室: futon / low bed + small desk
box("futon", 0.25, 2.05, 0.20, 1.65, 0.0, 0.12, mat("futon", (0.62, 0.64, 0.55)), COL_FIXTURES)
box("futon_pillow", 0.35, 0.75, 0.30, 0.62, 0.12, 0.20, M_WHITE, COL_FIXTURES)
box("desk_room", 1.95, 2.42, 1.70, 2.25, 0.68, 0.74, M_WOOD_LT, COL_FIXTURES)
box("desk_room_leg_a", 1.97, 2.01, 1.72, 1.76, 0.0, 0.68, M_WOOD, COL_FIXTURES)
box("desk_room_leg_b", 2.36, 2.40, 2.19, 2.23, 0.0, 0.68, M_WOOD, COL_FIXTURES)

# クローク: rod + shelf
box("closet_shelf", 2.55, 3.57, 0.10, 0.55, 1.70, 1.74, M_WOOD_LT, COL_FIXTURES)
box("closet_rod_bar", 2.58, 3.56, 1.13, 1.17, 1.53, 1.57, M_STEEL, COL_FIXTURES)

# 玄関: shoe cabinet (getabako)
box("getabako", 3.86, 4.13, 6.92, 7.50, 0.0, 0.95, M_WOOD_LT, COL_FIXTURES)
box("getabako_top", 3.84, 4.14, 6.90, 7.52, 0.95, 0.99, M_WOOD, COL_FIXTURES)
# shoe pair by the door
box("shoes_a", 3.10, 3.24, 7.22, 7.46, 0.0, 0.07, M_DARK, COL_FIXTURES)
box("shoes_b", 3.27, 3.41, 7.22, 7.46, 0.0, 0.07, M_DARK, COL_FIXTURES)

# storage shelves
box("storage_shelf_a", 3.68, 4.18, 5.92, 6.42, 1.10, 1.14, M_WOOD_LT, COL_FIXTURES)
box("storage_shelf_b", 3.68, 4.18, 5.92, 6.42, 0.55, 0.59, M_WOOD_LT, COL_FIXTURES)

# ---------------------------------------------------------------------------
# balcony
# ---------------------------------------------------------------------------

box("balcony_floor", 0.07, X_WASH_W, Z_LDK_S + 0.08, Z_BALCONY_S, -0.10, 0.0, F_FLOOR_BALCONY, COL_BALCONY)
# railing: posts + top rail + slats
rail_h = 1.05
for i, x in enumerate([0.10, 0.72, 1.36, 2.00, 2.62]):
    box(f"balcony_post_{i}", x - 0.025, x + 0.025, Z_BALCONY_S - 0.05, Z_BALCONY_S, 0.0, rail_h, M_STEEL, COL_BALCONY)
box("balcony_rail_top", 0.07, X_WASH_W, Z_BALCONY_S - 0.06, Z_BALCONY_S, rail_h - 0.05, rail_h, M_STEEL, COL_BALCONY)
box("balcony_rail_mid", 0.07, X_WASH_W, Z_BALCONY_S - 0.04, Z_BALCONY_S - 0.01, 0.48, 0.52, M_STEEL, COL_BALCONY)
# side rails
for i, x in enumerate([0.08, 2.60]):
    box(f"balcony_side_post_{i}", x - 0.025, x + 0.025, Z_LDK_S + 0.10, Z_BALCONY_S, 0.0, rail_h, M_STEEL, COL_BALCONY)
    box(f"balcony_side_top_{i}", x - 0.03, x + 0.03, Z_LDK_S + 0.10, Z_BALCONY_S, rail_h - 0.05, rail_h, M_STEEL, COL_BALCONY)

# ---------------------------------------------------------------------------
# exterior ground (entry tiles + hint of street)
# ---------------------------------------------------------------------------

box("ground_entry", X_WASH_W - 0.04, X_KITCHEN_E + 0.10, Z_GENKAN_S, Z_OUTSIDE_S, -0.10, 0.0, F_FLOOR_OUTSIDE, COL_EXTERIOR)
# entry tile grid grooves (thin dark strips flush with the ground surface)
for i in range(1, 4):
    gx = X_WASH_W + (i * (X_KITCHEN_E - X_WASH_W) / 4)
    box(f"entry_groove_x_{i}", gx - 0.01, gx + 0.01, Z_GENKAN_S, Z_OUTSIDE_S, 0.0, 0.002, M_DARK, COL_EXTERIOR)
for i in range(1, 5):
    gz = Z_GENKAN_S + (i * (Z_OUTSIDE_S - Z_GENKAN_S) / 5)
    box(f"entry_groove_z_{i}", X_WASH_W - 0.04, X_KITCHEN_E + 0.10, gz - 0.01, gz + 0.01, 0.0, 0.002, M_DARK, COL_EXTERIOR)

# a strip of street in front of the building
box("street_strip", -2.0, 7.5, Z_OUTSIDE_S, Z_OUTSIDE_S + 2.6, -0.20, 0.0, F_STREET, COL_EXTERIOR)
# exterior building base plinth
box("plinth", X_L - 0.1, X_KITCHEN_E + 0.1, Z_N - 0.1, Z_LDK_S + 0.1, -0.25, -0.10,
    mat("plinth_concrete", (0.42, 0.41, 0.40), rough=0.95), COL_EXTERIOR)

# ---------------------------------------------------------------------------
# join per collection, export
# ---------------------------------------------------------------------------

for c in scene.collection.children:
    for o in list(c.objects):
        o.select_set(False)

bpy.ops.object.select_all(action="DESELECT")
for o in scene.objects:
    if o.type == "MESH":
        o.select_set(True)
        bpy.context.view_layer.objects.active = o

# keep objects separate for easy per-part editing in Godot, export scene
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.export_scene.gltf(
    filepath=OUT,
    export_format="GLB",
    use_selection=False,
    export_apply=True,
    export_yup=True,
    export_materials="EXPORT",
    export_cameras=False,
    export_lights=False,
)
print("WROTE", OUT)
