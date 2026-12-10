import argparse
import json
import math
import os
import struct
import sys
import tempfile
import zlib

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector


def parse_args() -> argparse.Namespace:
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1 :]
    else:
        argv = []

    parser = argparse.ArgumentParser(
        description="Render 3D Blender character animations into 2D pixel-art SpriteSheet PNGs."
    )
    parser.add_argument("--output", required=True, help="Output horizontal SpriteSheet PNG path.")
    parser.add_argument(
        "--frames",
        default="1",
        help="Frame selector: single ('1'), range ('1-6'), list ('1,4,7'), or 'auto'.",
    )
    parser.add_argument("--step", type=int, default=1, help="Frame step for range or 'auto'.")
    parser.add_argument("--size", type=int, default=96, help="Frame width/height in pixels.")
    parser.add_argument("--char-height", type=int, default=68, help="Target character height in pixels.")
    parser.add_argument("--bottom-margin", type=int, default=3, help="Bottom padding in pixels.")
    parser.add_argument(
        "--yaw",
        type=float,
        default=20.0,
        help="Camera yaw in degrees (0=side facing right, 20=3/4 right, 90=front).",
    )
    parser.add_argument(
        "--yaw-sweep",
        default="",
        help="Optional comma-separated yaw angles for multi-angle preview on frame 1.",
    )
    parser.add_argument("--outline", type=int, default=1, help="2D dark outline thickness in pixels.")
    parser.add_argument("--alpha-cutoff", type=float, default=0.5, help="Hard alpha cutoff (0..1).")
    parser.add_argument(
        "--color-levels",
        type=int,
        default=0,
        help="Optional per-channel quantization levels (0 disables quantization).",
    )
    parser.add_argument(
        "--preview-scale",
        type=int,
        default=0,
        help="If > 1, also saves a nearest-neighbor upscaled preview PNG.",
    )
    parser.add_argument(
        "--fbx",
        default="",
        help="Optional Mixamo FBX animation file to retarget onto the model armature.",
    )
    parser.add_argument(
        "--no-in-place",
        action="store_true",
        help="Keep horizontal X/Y root motion from FBX instead of locking in place.",
    )
    parser.add_argument(
        "--unlock-hair",
        action="store_true",
        help="Keep hair/tie Damped Track physics constraints enabled instead of locking them.",
    )
    parser.add_argument(
        "--keep-rim-light",
        action="store_true",
        help="Keep model rim-light shader nodes and 3D Solidify outlines instead of stripping them for pixel art.",
    )
    parser.add_argument(
        "--no-inner-outline",
        action="store_true",
        help="Disable depth-based inner outlines that separate limbs from the torso.",
    )
    parser.add_argument(
        "--inner-threshold",
        type=float,
        default=0.12,
        help="Depth jump (meters) that triggers an inner outline on the farther pixel.",
    )
    parser.add_argument(
        "--inner-darken",
        type=float,
        default=0.35,
        help="Brightness multiplier applied to inner outline pixels.",
    )
    parser.add_argument(
        "--target-frames",
        type=int,
        default=0,
        help="If > 0 with --fbx, evenly resample the animation loop into N frames using subframes.",
    )
    parser.add_argument(
        "--normal-output",
        default="",
        help="Optional output path for the OpenGL (+X right, +Y up, +Z out) normal map PNG.",
    )
    parser.add_argument(
        "--json-output",
        default="",
        help="Optional output path for the animation frame metadata JSON.",
    )
    parser.add_argument(
        "--trim",
        action="store_true",
        help="Trim transparent margins per frame and tightly shelf-pack into a compact atlas.",
    )
    parser.add_argument(
        "--atlas-max-width",
        type=int,
        default=512,
        help="Maximum atlas width in pixels when --trim is enabled.",
    )
    parser.add_argument(
        "--padding",
        type=int,
        default=1,
        help="Pixel padding between packed frames when --trim is enabled.",
    )
    parser.add_argument(
        "--trim-margin",
        type=int,
        default=0,
        help="Transparent pixel border preserved around each trimmed frame inside its rect.",
    )
    parser.add_argument(
        "--anim-name",
        default="run",
        help="Animation name written into --json-output.",
    )
    parser.add_argument(
        "--anim-fps",
        type=float,
        default=25.0,
        help="Playback FPS written into --json-output.",
    )
    parser.add_argument(
        "--no-loop",
        action="store_true",
        help="Mark animation as non-looping in --json-output.",
    )
    parser.add_argument(
        "--flip-x",
        action="store_true",
        help="Mirror rendered diffuse and normal maps horizontally (and invert normal X channel).",
    )
    parser.add_argument(
        "--max-hip-z",
        type=float,
        default=None,
        help="Optional upper clamp on vertical pelvis offset (meters) so airborne poses stay centered.",
    )
    parser.add_argument(
        "--frame-list",
        default="",
        help="Comma-separated float frame numbers (e.g. '21.0,21.6,22.5') for exact slicing/ping-pong loops.",
    )
    parser.add_argument(
        "--blend-to-fbx",
        default="",
        help="Optional second Mixamo FBX file to generate a smooth 3D skeletal slerp transition.",
    )
    parser.add_argument(
        "--blend-from-frame",
        type=float,
        default=1.0,
        help="Source FBX frame for pose-to-pose transition blending.",
    )
    parser.add_argument(
        "--blend-to-frame",
        type=float,
        default=1.0,
        help="Target (--blend-to-fbx) FBX frame for pose-to-pose transition blending.",
    )
    parser.add_argument(
        "--blend-frames",
        type=int,
        default=4,
        help="Number of intermediate transition frames to render when --blend-to-fbx is set.",
    )
    parser.add_argument(
        "--arm-abduction-deg",
        type=float,
        default=0.0,
        help="Outward upper-arm abduction offset in degrees to prevent arms/knives clipping wide skirts.",
    )
    parser.add_argument(
        "--blend-from-arm-abduction-deg",
        type=float,
        default=0.0,
        help="Outward upper-arm abduction offset in degrees applied to the source pose in --blend-to-fbx.",
    )
    parser.add_argument(
        "--blend-to-arm-abduction-deg",
        type=float,
        default=0.0,
        help="Outward upper-arm abduction offset in degrees applied to the target pose in --blend-to-fbx.",
    )
    parser.add_argument(
        "--hide-knives",
        action="store_true",
        help="Hide hand-held knife meshes (飞刀*) during rendering without modifying the .blend file.",
    )
    parser.add_argument(
        "--torso-pitch-deg",
        type=float,
        default=0.0,
        help="Forward torso pitch offset in degrees (positive tilts upper body forward) to fix backward lean.",
    )
    parser.add_argument(
        "--blend-from-torso-pitch-deg",
        type=float,
        default=0.0,
        help="Forward torso pitch offset in degrees applied to the source pose in --blend-to-fbx.",
    )
    parser.add_argument(
        "--blend-to-torso-pitch-deg",
        type=float,
        default=0.0,
        help="Forward torso pitch offset in degrees applied to the target pose in --blend-to-fbx.",
    )
    parser.add_argument(
        "--blend-to-frame-end",
        type=float,
        default=None,
        help="Optional end frame in --blend-to-fbx for time-advancing crossfade across --blend-frames.",
    )
    parser.add_argument(
        "--blend-alphas",
        type=str,
        default="",
        help="Optional comma-separated blend weights (0..1) matching --blend-frames.",
    )
    parser.add_argument(
        "--blend-via-fbx",
        type=str,
        default="",
        help="Optional middle FBX (e.g. walking.fbx) for 4-frame idle -> walk -> run crossfade.",
    )
    return parser.parse_args(argv)


def resolve_frames(scene: bpy.types.Scene, spec: str, step: int) -> list[int]:
    step = max(1, step)
    spec = spec.strip()
    if spec.lower() == "auto":
        return list(range(scene.frame_start, scene.frame_end + 1, step))
    if "," in spec:
        return [int(part.strip()) for part in spec.split(",") if part.strip()]
    if "-" in spec:
        start_s, end_s = spec.split("-", 1)
        return list(range(int(start_s.strip()), int(end_s.strip()) + 1, step))
    return [int(spec)]


def get_render_bounds(scene: bpy.types.Scene) -> tuple[Vector, Vector]:
    depsgraph = bpy.context.evaluated_depsgraph_get()
    mins = Vector((1e9, 1e9, 1e9))
    maxs = Vector((-1e9, -1e9, -1e9))
    found = False

    for obj in scene.objects:
        if obj.type != "MESH" or obj.hide_render:
            continue
        eval_obj = obj.evaluated_get(depsgraph)
        mesh = eval_obj.to_mesh()
        try:
            if len(mesh.vertices) == 0:
                continue
            mat = eval_obj.matrix_world
            for vert in mesh.vertices:
                w = mat @ vert.co
                mins.x = min(mins.x, w.x)
                mins.y = min(mins.y, w.y)
                mins.z = min(mins.z, w.z)
                maxs.x = max(maxs.x, w.x)
                maxs.y = max(maxs.y, w.y)
                maxs.z = max(maxs.z, w.z)
                found = True
        finally:
            eval_obj.to_mesh_clear()

    if not found:
        raise RuntimeError("No render-visible MESH objects found in scene.")
    return mins, maxs


def setup_render(scene: bpy.types.Scene, size: int) -> None:
    if "BLENDER_EEVEE_NEXT" in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items.keys():
        scene.render.engine = "BLENDER_EEVEE_NEXT"
    else:
        scene.render.engine = "BLENDER_EEVEE"

    scene.render.resolution_x = size
    scene.render.resolution_y = size
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = True
    scene.render.filter_size = 0.01
    if hasattr(scene.render, "use_antialiasing"):
        scene.render.use_antialiasing = False

    if hasattr(scene, "eevee"):
        if hasattr(scene.eevee, "taa_render_samples"):
            scene.eevee.taa_render_samples = 1
        if hasattr(scene.eevee, "use_taa_reprojection"):
            scene.eevee.use_taa_reprojection = False

    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.color_depth = "8"
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"


def _traces_to_rim(socket: bpy.types.NodeSocket, max_depth: int = 8) -> bool:
    """Walk upstream links to detect Fresnel/Layer Weight or rim-frame nodes."""
    visited: set[bpy.types.Node] = set()
    queue: list[tuple[bpy.types.Node, int]] = [
        (link.from_node, 1) for link in socket.links
    ]
    while queue:
        node, depth = queue.pop(0)
        if node in visited:
            continue
        visited.add(node)
        if node.type in ("LAYER_WEIGHT", "FRESNEL"):
            return True
        if node.parent is not None:
            lbl = node.parent.label.lower()
            if any(k in lbl for k in ("边缘光", "边缘过渡", "rim")):
                return True
        if depth >= max_depth:
            continue
        for inp in node.inputs:
            for link in inp.links:
                if link.from_node not in visited:
                    queue.append((link.from_node, depth + 1))
    return False


def _is_rim_shader_socket(socket: bpy.types.NodeSocket) -> bool:
    """Identify shader sockets driven by rim emission nodes."""
    if not socket.is_linked:
        return False
    src_node = socket.links[0].from_node
    if src_node.type != "EMISSION":
        return False
    if not src_node.inputs[0].is_linked:
        return True
    if src_node.parent is not None:
        lbl = src_node.parent.label.lower()
        if "边缘光" in lbl or "rim" in lbl:
            return True
    return False


def strip_pixel_edge_artifacts(scene: bpy.types.Scene) -> dict[str, int]:
    """Disable 3D Solidify outlines and grazing rim-light nodes at render time."""
    counts = {
        "solidify_mods": 0,
        "mix_shaders": 0,
        "principled_emissions": 0,
        "rim_mixes": 0,
    }
    materials: set[bpy.types.Material] = set()

    for obj in scene.objects:
        if obj.type != "MESH" or obj.hide_render:
            continue
        for mod in obj.modifiers:
            if mod.type == "SOLIDIFY" and mod.use_flip_normals:
                if mod.show_render or mod.show_viewport:
                    mod.show_render = False
                    mod.show_viewport = False
                    counts["solidify_mods"] += 1
        for slot in obj.material_slots:
            if slot.material is not None:
                materials.add(slot.material)

    for mat in materials:
        if not mat.use_nodes or mat.node_tree is None:
            continue
        nt = mat.node_tree
        for node in nt.nodes:
            if node.type == "MIX_SHADER":
                fac = node.inputs[0]
                if fac.is_linked and _traces_to_rim(fac):
                    keep_val = (
                        1.0
                        if _is_rim_shader_socket(node.inputs[1])
                        and not _is_rim_shader_socket(node.inputs[2])
                        else 0.0
                    )
                    for link in list(fac.links):
                        nt.links.remove(link)
                    fac.default_value = keep_val
                    counts["mix_shaders"] += 1
            elif node.type == "BSDF_PRINCIPLED":
                em_str = node.inputs.get("Emission Strength")
                if em_str is not None and em_str.is_linked and _traces_to_rim(em_str):
                    for link in list(em_str.links):
                        nt.links.remove(link)
                    em_str.default_value = 0.0
                    counts["principled_emissions"] += 1
            elif (
                node.type == "MIX"
                and node.data_type == "RGBA"
                and node.blend_type in ("SOFT_LIGHT", "LIGHTEN", "SCREEN", "ADD")
            ):
                fac = node.inputs[0]
                if fac.is_linked and _traces_to_rim(fac):
                    for link in list(fac.links):
                        nt.links.remove(link)
                    fac.default_value = 0.0
                    counts["rim_mixes"] += 1

    return counts


def position_camera(
    cam_obj: bpy.types.Object,
    center_xy: tuple[float, float],
    min_z: float,
    char_h: float,
    size: int,
    target_px_h: int,
    bottom_margin: int,
    yaw_deg: float,
) -> None:
    ortho_scale = char_h * (float(size) / float(max(1, target_px_h)))
    px_world = ortho_scale / float(size)
    cam_z = (min_z - float(bottom_margin) * px_world) + ortho_scale * 0.5
    rad = math.radians(yaw_deg)
    cam_dir = Vector((-math.cos(rad), -math.sin(rad), 0.0))
    target = Vector((center_xy[0], center_xy[1], cam_z))
    cam_pos = target + cam_dir * 5.0

    cam_obj.data.type = "ORTHO"
    cam_obj.data.ortho_scale = ortho_scale
    cam_obj.data.clip_start = 0.05
    cam_obj.data.clip_end = 50.0
    cam_obj.location = cam_pos
    cam_obj.rotation_euler = (target - cam_pos).to_track_quat("-Z", "Y").to_euler()


def ensure_key_light(scene: bpy.types.Scene) -> bpy.types.Object | None:
    has_light = any(obj.type == "LIGHT" and not obj.hide_render for obj in scene.objects)
    if has_light:
        return None
    light_data = bpy.data.lights.new(name="PixelKeyLight", type="SUN")
    light_data.energy = 2.5
    light_obj = bpy.data.objects.new(name="PixelKeyLight", object_data=light_data)
    scene.collection.objects.link(light_obj)
    light_obj.rotation_euler = (math.radians(45.0), 0.0, math.radians(-35.0))
    return light_obj


def despeckle_mask(mask: np.ndarray, min_pixels: int = 4) -> np.ndarray:
    h, w = mask.shape
    visited = np.zeros_like(mask, dtype=bool)
    cleaned = mask.copy()
    ys, xs = np.nonzero(mask)
    for sy, sx in zip(ys.tolist(), xs.tolist()):
        if visited[sy, sx]:
            continue
        stack = [(sy, sx)]
        component = []
        visited[sy, sx] = True
        while stack:
            cy, cx = stack.pop()
            component.append((cy, cx))
            for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
                if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and not visited[ny, nx]:
                    visited[ny, nx] = True
                    stack.append((ny, nx))
        if len(component) < min_pixels:
            for cy, cx in component:
                cleaned[cy, cx] = False
    return cleaned


def _render_exr_with_override(
    scene: bpy.types.Scene,
    override_mat: bpy.types.Material,
    exr_path: str,
    size: int,
) -> np.ndarray:
    """Temporarily assign override_mat to every renderable mesh slot and render 32-bit EXR."""
    saved_slots: list[tuple[bpy.types.Object, list[bpy.types.Material | None], bool]] = []
    for obj in scene.objects:
        if obj.type != "MESH" or obj.hide_render or obj.data is None:
            continue
        had_empty = len(obj.data.materials) == 0
        if had_empty:
            obj.data.materials.append(override_mat)
            saved_slots.append((obj, [], True))
        else:
            orig = [slot.material for slot in obj.material_slots]
            for slot in obj.material_slots:
                slot.material = override_mat
            saved_slots.append((obj, orig, False))

    img_settings = scene.render.image_settings
    prev = (img_settings.file_format, img_settings.color_mode, img_settings.color_depth, scene.render.filepath)
    img_settings.file_format = "OPEN_EXR"
    img_settings.color_mode = "RGBA"
    img_settings.color_depth = "32"
    scene.render.filepath = exr_path
    try:
        bpy.ops.render.render(write_still=True)
    finally:
        for obj, orig, had_empty in saved_slots:
            if had_empty:
                obj.data.materials.clear()
            else:
                for slot, mat in zip(obj.material_slots, orig):
                    slot.material = mat
        img_settings.file_format, img_settings.color_mode, img_settings.color_depth = prev[0], prev[1], prev[2]
        scene.render.filepath = prev[3]

    img = bpy.data.images.load(exr_path, check_existing=False)
    try:
        arr = np.empty(size * size * 4, dtype=np.float32)
        img.pixels.foreach_get(arr)
    finally:
        bpy.data.images.remove(img)
    return arr.reshape((size, size, 4)).copy()


def render_depth_array(scene: bpy.types.Scene, exr_path: str, size: int) -> np.ndarray:
    """Render camera-distance as a flat emission pass and return a (size,size) float array."""
    mat = bpy.data.materials.get("PixelDepthMat")
    if mat is None:
        mat = bpy.data.materials.new("PixelDepthMat")
        mat.use_nodes = True
        nt = mat.node_tree
        nt.nodes.clear()
        cam_data = nt.nodes.new("ShaderNodeCameraData")
        comb = nt.nodes.new("ShaderNodeCombineXYZ")
        emi = nt.nodes.new("ShaderNodeEmission")
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        nt.links.new(cam_data.outputs["View Distance"], comb.inputs[0])
        nt.links.new(cam_data.outputs["View Distance"], comb.inputs[1])
        nt.links.new(cam_data.outputs["View Distance"], comb.inputs[2])
        nt.links.new(comb.outputs["Vector"], emi.inputs["Color"])
        nt.links.new(emi.outputs["Emission"], out.inputs["Surface"])

    return _render_exr_with_override(scene, mat, exr_path, size)[:, :, 0].copy()


def render_normal_array(scene: bpy.types.Scene, exr_path: str, size: int) -> np.ndarray:
    """Render camera-space surface normals (+X right, +Y up, +Z out) as linear float32."""
    mat = bpy.data.materials.get("PixelNormalMat")
    if mat is None:
        mat = bpy.data.materials.new("PixelNormalMat")
        mat.use_nodes = True
        nt = mat.node_tree
        nt.nodes.clear()
        geom = nt.nodes.new("ShaderNodeNewGeometry")
        xform = nt.nodes.new("ShaderNodeVectorTransform")
        xform.vector_type = "NORMAL"
        xform.convert_from = "WORLD"
        xform.convert_to = "CAMERA"
        sep = nt.nodes.new("ShaderNodeSeparateXYZ")
        comb = nt.nodes.new("ShaderNodeCombineColor")
        comb.mode = "RGB"
        nt.links.new(geom.outputs["Normal"], xform.inputs["Vector"])
        nt.links.new(xform.outputs["Vector"], sep.inputs["Vector"])
        # Camera space in Blender shader nodes has +X right, +Y up, -Z toward camera.
        # Negate Z and bias [-1, 1] -> [0, 1] so EEVEE never clamps negative normal components.
        for idx, (ax, scale_val) in enumerate((("X", 0.5), ("Y", 0.5), ("Z", -0.5))):
            ma = nt.nodes.new("ShaderNodeMath")
            ma.operation = "MULTIPLY_ADD"
            ma.inputs[1].default_value = scale_val
            ma.inputs[2].default_value = 0.5
            nt.links.new(sep.outputs[ax], ma.inputs[0])
            nt.links.new(ma.outputs["Value"], comb.inputs[idx])
        emi = nt.nodes.new("ShaderNodeEmission")
        emi.inputs["Strength"].default_value = 1.0
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        nt.links.new(comb.outputs["Color"], emi.inputs["Color"])
        nt.links.new(emi.outputs["Emission"], out.inputs["Surface"])

    encoded = _render_exr_with_override(scene, mat, exr_path, size)[:, :, :3]
    return encoded * 2.0 - 1.0


def write_rgba8_png(rgba_top_down_u8: np.ndarray, out_path: str) -> None:
    """Write a bit-exact linear RGBA8 PNG without any color-space gamma transforms."""
    h, w, c = rgba_top_down_u8.shape
    if c != 4 or rgba_top_down_u8.dtype != np.uint8:
        raise ValueError("write_rgba8_png expects (H, W, 4) uint8 array.")
    os.makedirs(os.path.dirname(os.path.abspath(out_path)), exist_ok=True)

    def _chunk(tag: bytes, payload: bytes) -> bytes:
        crc = zlib.crc32(tag + payload) & 0xFFFFFFFF
        return struct.pack(">I", len(payload)) + tag + payload + struct.pack(">I", crc)

    raw_rows = bytearray()
    for y in range(h):
        raw_rows.append(0)
        raw_rows.extend(rgba_top_down_u8[y].tobytes())

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)
    idat = zlib.compress(bytes(raw_rows), level=6)
    png_bytes = b"\x89PNG\r\n\x1a\n" + _chunk(b"IHDR", ihdr) + _chunk(b"IDAT", idat) + _chunk(b"IEND", b"")
    with open(os.path.abspath(out_path), "wb") as f:
        f.write(png_bytes)


def pack_trimmed_frames(
    diffuse_frames_u8: list[np.ndarray],
    normal_frames_u8: list[np.ndarray] | None,
    source_size: int,
    max_width: int,
    padding: int,
    trim_margin: int = 0,
) -> tuple[np.ndarray, np.ndarray | None, list[dict]]:
    """Trim transparent margins and shelf-pack top-down uint8 frames into a compact atlas."""
    pad = max(0, padding)
    tm = max(0, trim_margin)
    max_w = max(source_size, max_width)
    entries: list[dict] = []
    half = source_size * 0.5

    for idx, img in enumerate(diffuse_frames_u8):
        ys, xs = np.nonzero(img[:, :, 3] > 0)
        if len(xs) == 0:
            x0, y0, w, h = source_size // 2, source_size // 2, 1, 1
        else:
            x0 = max(0, int(xs.min()) - tm)
            x1 = min(source_size - 1, int(xs.max()) + tm)
            y0 = max(0, int(ys.min()) - tm)
            y1 = min(source_size - 1, int(ys.max()) + tm)
            w, h = x1 - x0 + 1, y1 - y0 + 1
        offset = [
            round((x0 + w * 0.5) - half, 2),
            round((y0 + h * 0.5) - half, 2),
        ]
        entries.append(
            {
                "index": idx,
                "trim_box": [x0, y0, w, h],
                "offset": offset,
                "w": w,
                "h": h,
            }
        )

    cur_x = 0
    cur_y = 0
    shelf_h = 0
    used_w = 1
    for entry in entries:
        w, h = entry["w"], entry["h"]
        if cur_x > 0 and cur_x + w > max_w:
            cur_x = 0
            cur_y += shelf_h + pad
            shelf_h = 0
        entry["ax"] = cur_x
        entry["ay"] = cur_y
        used_w = max(used_w, cur_x + w)
        cur_x += w + pad
        shelf_h = max(shelf_h, h)
    atlas_w = used_w
    atlas_h = max(1, cur_y + shelf_h)

    diffuse_atlas = np.zeros((atlas_h, atlas_w, 4), dtype=np.uint8)
    normal_atlas = None
    if normal_frames_u8 is not None:
        normal_atlas = np.zeros((atlas_h, atlas_w, 4), dtype=np.uint8)
        normal_atlas[:, :, :3] = (128, 128, 255)

    frames_meta: list[dict] = []
    for idx, entry in enumerate(entries):
        x0, y0, w, h = entry["trim_box"]
        ax, ay = entry["ax"], entry["ay"]
        diffuse_atlas[ay : ay + h, ax : ax + w] = diffuse_frames_u8[idx][y0 : y0 + h, x0 : x0 + w]
        if normal_atlas is not None and normal_frames_u8 is not None:
            normal_atlas[ay : ay + h, ax : ax + w] = normal_frames_u8[idx][y0 : y0 + h, x0 : x0 + w]
        frames_meta.append(
            {
                "index": idx,
                "rect": [ax, ay, w, h],
                "trim_box": [x0, y0, w, h],
                "offset": entry["offset"],
            }
        )

    return diffuse_atlas, normal_atlas, frames_meta


def apply_inner_outline(
    rgba: np.ndarray,
    mask: np.ndarray,
    depth: np.ndarray,
    threshold: float,
    darken: float,
) -> int:
    """Darken pixels sitting right behind a nearer part so limbs read against the torso."""
    h, w = mask.shape
    pad_d = np.pad(depth, 1, mode="edge")
    pad_m = np.pad(mask, 1, mode="constant", constant_values=False)
    edge = np.zeros_like(mask)
    for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
        nd = pad_d[1 + dy : 1 + dy + h, 1 + dx : 1 + dx + w]
        nm = pad_m[1 + dy : 1 + dy + h, 1 + dx : 1 + dx + w]
        edge |= nm & (nd < depth - threshold)
    edge &= mask
    rgba[edge, :3] *= darken
    return int(edge.sum())


def postprocess_frame(
    png_path: str,
    size: int,
    alpha_cutoff: float,
    color_levels: int,
    outline: int,
    depth: np.ndarray | None = None,
    normal_vec: np.ndarray | None = None,
    inner_threshold: float = 0.12,
    inner_darken: float = 0.35,
) -> tuple[np.ndarray, np.ndarray | None]:
    img = bpy.data.images.load(png_path, check_existing=False)
    try:
        arr = np.empty(size * size * 4, dtype=np.float32)
        img.pixels.foreach_get(arr)
        rgba = arr.reshape((size, size, 4))
    finally:
        bpy.data.images.remove(img)

    mask = despeckle_mask(rgba[:, :, 3] >= alpha_cutoff, min_pixels=4)
    rgba[:, :, 3] = np.where(mask, 1.0, 0.0)
    rgba[~mask, :3] = 0.0

    if depth is not None:
        apply_inner_outline(rgba, mask, depth, inner_threshold, inner_darken)

    if color_levels > 0:
        levels = float(color_levels)
        rgba[mask, :3] = np.clip(
            np.floor(rgba[mask, :3] * levels + 0.5) / levels, 0.0, 1.0
        )

    border_accum = np.zeros_like(mask)
    filled = mask.copy()
    if outline > 0:
        ink = np.array([0.078, 0.071, 0.114, 1.0], dtype=np.float32)
        for _ in range(outline):
            dilated = filled.copy()
            dilated[1:, :] |= filled[:-1, :]
            dilated[:-1, :] |= filled[1:, :]
            dilated[:, 1:] |= filled[:, :-1]
            dilated[:, :-1] |= filled[:, 1:]
            border = dilated & (~filled)
            rgba[border] = ink
            border_accum |= border
            filled = dilated

    normal_rgba = None
    if normal_vec is not None:
        normal_rgba = np.zeros((size, size, 4), dtype=np.float32)
        normal_rgba[:, :, 0] = 0.5
        normal_rgba[:, :, 1] = 0.5
        normal_rgba[:, :, 2] = 1.0

        vecs = normal_vec.copy()
        vecs[:, :, 2] = np.maximum(vecs[:, :, 2], 0.05)
        lens = np.linalg.norm(vecs, axis=-1, keepdims=True)
        valid = mask & (lens[:, :, 0] > 1e-4)
        normed = np.zeros_like(vecs)
        normed[:, :, 2] = 1.0
        normed[valid] = vecs[valid] / lens[valid]

        normal_rgba[mask, :3] = np.clip(normed[mask] * 0.5 + 0.5, 0.0, 1.0)
        normal_rgba[filled, 3] = 1.0
        normal_rgba[border_accum, :3] = (0.5, 0.5, 1.0)

    return rgba, normal_rgba


def save_rgba_png(rgba: np.ndarray, out_path: str) -> None:
    h, w, _ = rgba.shape
    os.makedirs(os.path.dirname(os.path.abspath(out_path)), exist_ok=True)
    img = bpy.data.images.new("PixelSheetOut", width=w, height=h, alpha=True)
    try:
        img.colorspace_settings.name = "sRGB"
        img.pixels.foreach_set(rgba.ravel())
        img.filepath_raw = os.path.abspath(out_path)
        img.file_format = "PNG"
        img.save()
    finally:
        bpy.data.images.remove(img)


MIXAMO_TO_MMD_MAP = [
    ("Hips", ("腰", "グルーブ"), False),
    ("Spine", ("上半身",), False),
    ("Spine2", ("上半身2",), False),
    ("Neck", ("首",), False),
    ("Head", ("頭",), False),
    ("LeftShoulder", ("肩.L", "左肩"), False),
    ("LeftArm", ("腕.L", "左腕"), True),
    ("LeftForeArm", ("ひじ.L", "左ひじ"), True),
    ("LeftHand", ("手首.L", "左手首"), True),
    ("RightShoulder", ("肩.R", "右肩"), False),
    ("RightArm", ("腕.R", "右腕"), True),
    ("RightForeArm", ("ひじ.R", "右ひじ"), True),
    ("RightHand", ("手首.R", "右手首"), True),
    ("LeftUpLeg", ("足.L", "左足D", "左足"), False),
    ("LeftLeg", ("ひざ.L", "左ひざD", "左ひざ"), False),
    ("LeftFoot", ("足首.L", "左足首D", "左足首"), False),
    ("RightUpLeg", ("足.R", "右足D", "右足"), False),
    ("RightLeg", ("ひざ.R", "右ひざD", "右ひざ"), False),
    ("RightFoot", ("足首.R", "右足首D", "右足首"), False),
]


def lock_hair_constraints(arm: bpy.types.Object) -> int:
    locked = 0
    for pb in arm.pose.bones:
        low = pb.name.lower()
        if not (low.startswith("hair") or low.startswith("tie") or "髪" in pb.name or "发" in pb.name):
            continue
        for con in pb.constraints:
            if con.type in ("DAMPED_TRACK", "TRACK_TO", "COPY_ROTATION", "COPY_TRANSFORMS", "IK"):
                con.mute = True
                locked += 1
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = Quaternion()
        pb.location = Vector((0.0, 0.0, 0.0))
    return locked


def find_primary_armature(scene: bpy.types.Scene) -> bpy.types.Object | None:
    for preferred_name in ("标准骨骼与刚体_arm1", "Sakuya_Armature"):
        preferred = scene.objects.get(preferred_name)
        if preferred is not None and preferred.type == "ARMATURE":
            return preferred
    for obj in scene.objects:
        if obj.type == "ARMATURE":
            return obj
    return None


def find_fbx_bone_name(arm_data: bpy.types.Armature, short_name: str) -> str | None:
    if short_name in arm_data.bones:
        return short_name
    prefixed = f"mixamorig:{short_name}"
    if prefixed in arm_data.bones:
        return prefixed
    for bone in arm_data.bones:
        if bone.name.endswith(f":{short_name}") or bone.name == short_name:
            return bone.name
    return None


def prepare_mixamo_retarget(
    scene: bpy.types.Scene,
    dst_arm: bpy.types.Object,
    fbx_path: str,
    lock_xy: bool,
) -> dict:
    before_objs = set(scene.objects)
    bpy.ops.import_scene.fbx(filepath=fbx_path, automatic_bone_orientation=True)
    imported_objs = [obj for obj in scene.objects if obj not in before_objs]

    fbx_arm = None
    for obj in imported_objs:
        if obj.type == "ARMATURE":
            fbx_arm = obj
        elif obj.type == "MESH":
            obj.hide_render = True
            obj.hide_viewport = True

    if fbx_arm is None:
        raise RuntimeError(f"No Armature found inside FBX: {fbx_path}")

    # 禁用腿部 MMD IK 约束，使重定向后的大腿/小腿/脚踝 FK 旋转直接生效。
    for bone_name in ("ひざ.L", "足首.L", "つま先.L", "ひざ.R", "足首.R", "つま先.R"):
        pb = dst_arm.pose.bones.get(bone_name)
        if pb is None:
            continue
        for con in pb.constraints:
            if con.type in ("IK", "DAMPED_TRACK", "LIMIT_ROTATION"):
                con.mute = True

    mappings = []
    for short_src, dst_candidates, align_arm in MIXAMO_TO_MMD_MAP:
        src_name = find_fbx_bone_name(fbx_arm.data, short_src)
        dst_name = next((cand for cand in dst_candidates if cand in dst_arm.data.bones), None)
        if src_name is None or dst_name is None:
            continue
        src_bone = fbx_arm.data.bones[src_name]
        dst_bone = dst_arm.data.bones[dst_name]

        r_src_rest = (fbx_arm.matrix_world @ src_bone.matrix_local).to_3x3().normalized()
        r_dst_rest = (dst_arm.matrix_world @ dst_bone.matrix_local).to_3x3().normalized()

        if align_arm:
            v_src = (
                (fbx_arm.matrix_world @ src_bone.tail_local)
                - (fbx_arm.matrix_world @ src_bone.head_local)
            ).normalized()
            v_dst = (
                (dst_arm.matrix_world @ dst_bone.tail_local)
                - (dst_arm.matrix_world @ dst_bone.head_local)
            ).normalized()
            r_align = v_dst.rotation_difference(v_src).to_matrix()
        else:
            r_align = Matrix.Identity(3)

        mappings.append((src_name, dst_name, r_src_rest, r_dst_rest, r_align))

    src_hips_name = find_fbx_bone_name(fbx_arm.data, "Hips")
    src_hips_rest_pos = (
        (fbx_arm.matrix_world @ fbx_arm.data.bones[src_hips_name].head_local).copy()
        if src_hips_name
        else Vector((0.0, 0.0, 1.0))
    )
    dst_hips_bone = (
        dst_arm.data.bones.get("腰")
        or dst_arm.data.bones.get("下半身")
        or dst_arm.data.bones.get("グルーブ")
    )
    dst_hips_z = (
        (dst_arm.matrix_world @ dst_hips_bone.head_local).z
        if dst_hips_bone
        else 0.85
    )
    hip_scale = dst_hips_z / max(src_hips_rest_pos.z, 0.01)

    groove_name = "グルーブ" if "グルーブ" in dst_arm.pose.bones else ("センター" if "センター" in dst_arm.pose.bones else None)
    groove_rest_rot = (
        (dst_arm.matrix_world @ dst_arm.data.bones[groove_name].matrix_local).to_3x3().normalized()
        if groove_name
        else Matrix.Identity(3)
    )

    frame_range = (1, 1)
    if fbx_arm.animation_data and fbx_arm.animation_data.action:
        r0, r1 = fbx_arm.animation_data.action.frame_range
        frame_range = (int(round(r0)), int(round(r1)))

    return {
        "fbx_arm": fbx_arm,
        "imported_objs": imported_objs,
        "mappings": mappings,
        "src_hips_name": src_hips_name,
        "src_hips_rest_pos": src_hips_rest_pos,
        "hip_scale": hip_scale,
        "groove_name": groove_name,
        "groove_rest_rot": groove_rest_rot,
        "lock_xy": lock_xy,
        "frame_range": frame_range,
    }


def apply_arm_abduction(dst_arm: bpy.types.Object, deg_abd: float) -> None:
    """Rotate left/right upper arms outward around world Y to avoid wide-skirt clipping."""
    if abs(deg_abd) <= 1e-4:
        return
    arm_w = dst_arm.matrix_world.to_3x3().normalized()
    rad = math.radians(deg_abd)
    for bname, sign in (("腕.L", -1.0), ("左腕", -1.0), ("腕.R", 1.0), ("右腕", 1.0)):
        pb = dst_arm.pose.bones.get(bname)
        if pb is None:
            continue
        q_world = Quaternion(Vector((0.0, sign, 0.0)), rad).to_matrix()
        r_cur_pose = (arm_w @ pb.matrix.to_3x3()).normalized()
        r_cur_basis = pb.matrix_basis.to_3x3().normalized()
        r_no_basis = r_cur_pose @ r_cur_basis.inverted()
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = (r_no_basis.inverted() @ (q_world @ r_cur_pose)).to_quaternion()
    bpy.context.view_layer.update()


def apply_torso_pitch(dst_arm: bpy.types.Object, deg_fwd: float) -> None:
    """Tilt upper torso forward around world +X (positive rotates +Z toward -Y forward)."""
    if abs(deg_fwd) <= 1e-4:
        return
    pb = dst_arm.pose.bones.get("上半身")
    if pb is None:
        return
    arm_w = dst_arm.matrix_world.to_3x3().normalized()
    q_world = Quaternion(Vector((1.0, 0.0, 0.0)), math.radians(deg_fwd)).to_matrix()
    r_cur_pose = (arm_w @ pb.matrix.to_3x3()).normalized()
    r_cur_basis = pb.matrix_basis.to_3x3().normalized()
    r_no_basis = r_cur_pose @ r_cur_basis.inverted()
    pb.rotation_mode = "QUATERNION"
    pb.rotation_quaternion = (r_no_basis.inverted() @ (q_world @ r_cur_pose)).to_quaternion()
    bpy.context.view_layer.update()


def apply_retargeted_frame(
    scene: bpy.types.Scene,
    dst_arm: bpy.types.Object,
    retarget_ctx: dict,
    frame: float,
    max_hip_z: float | None = None,
    arm_abduction_deg: float = 0.0,
    torso_pitch_deg: float = 0.0,
) -> None:
    fbx_arm = retarget_ctx["fbx_arm"]
    groove_name = retarget_ctx["groove_name"]

    for _src_name, dst_name, _r_s, _r_d, _r_a in retarget_ctx["mappings"]:
        pb = dst_arm.pose.bones[dst_name]
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = Quaternion()
    if groove_name:
        dst_arm.pose.bones[groove_name].location = Vector((0.0, 0.0, 0.0))

    f_int = int(math.floor(frame))
    sub = max(0.0, float(frame) - f_int)
    scene.frame_set(f_int, subframe=sub)
    bpy.context.view_layer.update()

    if groove_name and retarget_ctx["src_hips_name"]:
        src_hips_pb = fbx_arm.pose.bones[retarget_ctx["src_hips_name"]]
        src_hips_world = fbx_arm.matrix_world @ src_hips_pb.head
        delta_world = (src_hips_world - retarget_ctx["src_hips_rest_pos"]) * retarget_ctx["hip_scale"]
        if retarget_ctx["lock_xy"]:
            delta_world.x = 0.0
            delta_world.y = 0.0
        if max_hip_z is not None:
            delta_world.z = min(delta_world.z, max_hip_z)
        dst_arm.pose.bones[groove_name].location = retarget_ctx["groove_rest_rot"].inverted() @ delta_world
        bpy.context.view_layer.update()

    for src_name, dst_name, r_src_rest, r_dst_rest, r_align in retarget_ctx["mappings"]:
        src_pb = fbx_arm.pose.bones[src_name]
        dst_pb = dst_arm.pose.bones[dst_name]
        r_src_pose = (fbx_arm.matrix_world @ src_pb.matrix).to_3x3().normalized()
        delta_world = r_src_pose @ r_src_rest.inverted()
        r_dst_target = delta_world @ r_align @ r_dst_rest

        r_cur_pose = (dst_arm.matrix_world @ dst_pb.matrix).to_3x3().normalized()
        r_cur_basis = dst_pb.matrix_basis.to_3x3().normalized()
        r_no_basis = r_cur_pose @ r_cur_basis.inverted()

        dst_pb.rotation_mode = "QUATERNION"
        dst_pb.rotation_quaternion = (r_no_basis.inverted() @ r_dst_target).to_quaternion()
        bpy.context.view_layer.update()

    apply_torso_pitch(dst_arm, torso_pitch_deg)
    apply_arm_abduction(dst_arm, arm_abduction_deg)
    apply_skirt_bone_follow(dst_arm)


def capture_retargeted_pose(
    scene: bpy.types.Scene,
    dst_arm: bpy.types.Object,
    retarget_ctx: dict,
    frame: float,
    max_hip_z: float | None = None,
    arm_abduction_deg: float = 0.0,
    torso_pitch_deg: float = 0.0,
) -> dict:
    """Apply retargeted pose at frame and snapshot pelvis location and mapped bone rotations."""
    apply_retargeted_frame(
        scene,
        dst_arm,
        retarget_ctx,
        frame,
        max_hip_z=max_hip_z,
        arm_abduction_deg=arm_abduction_deg,
        torso_pitch_deg=torso_pitch_deg,
    )
    groove_name = retarget_ctx["groove_name"]
    groove_loc = (
        dst_arm.pose.bones[groove_name].location.copy()
        if groove_name and groove_name in dst_arm.pose.bones
        else Vector((0.0, 0.0, 0.0))
    )
    rotations = {}
    for _src_name, dst_name, _r_s, _r_d, _r_a in retarget_ctx["mappings"]:
        rotations[dst_name] = dst_arm.pose.bones[dst_name].rotation_quaternion.copy()
    return {"groove": groove_loc, "rotations": rotations}


def apply_blended_pose(
    dst_arm: bpy.types.Object,
    groove_name: str | None,
    pose_a: dict,
    pose_b: dict,
    alpha: float,
) -> None:
    """Slerp between two captured 3D skeletal poses and update skirt follow bones."""
    if groove_name and groove_name in dst_arm.pose.bones:
        dst_arm.pose.bones[groove_name].location = pose_a["groove"].lerp(pose_b["groove"], alpha)
    rot_a: dict = pose_a["rotations"]
    rot_b: dict = pose_b["rotations"]
    for dst_name, qa in rot_a.items():
        pb = dst_arm.pose.bones.get(dst_name)
        if pb is None:
            continue
        qb = rot_b.get(dst_name, qa).copy()
        if qa.dot(qb) < 0.0:
            qb = -qb
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = qa.slerp(qb, alpha)
    bpy.context.view_layer.update()
    apply_skirt_bone_follow(dst_arm)


def apply_skirt_bone_follow(dst_arm: bpy.types.Object) -> None:
    """Rotate radial skirt and apron root bones outward cleanly when thighs lift."""
    skirt_roots = []
    for pb in dst_arm.pose.bones:
        if pb.name.startswith("裙_0_") or pb.name.startswith("围裙_0_"):
            skirt_roots.append(pb)
        elif (
            "スカート" in pb.name
            and pb.parent is not None
            and pb.parent.name in ("スカートセンター", "下半身")
            and (pb.name.endswith("１") or pb.name.endswith("1"))
        ):
            skirt_roots.append(pb)
    if not skirt_roots:
        return

    for pb in skirt_roots:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = Quaternion()
    bpy.context.view_layer.update()

    pelvis_pb = (
        dst_arm.pose.bones.get("スカートセンター")
        or dst_arm.pose.bones.get("下半身")
        or dst_arm.pose.bones.get("腰")
    )
    if pelvis_pb is None:
        return
    arm_world = dst_arm.matrix_world
    pelvis_pos = arm_world @ pelvis_pb.head

    thigh_dirs: list[Vector] = []
    for candidates in (("足.L", "左足D", "左足"), ("足.R", "右足D", "右足")):
        th_pb = next((dst_arm.pose.bones.get(c) for c in candidates if c in dst_arm.pose.bones), None)
        if th_pb is not None:
            d = (arm_world @ th_pb.tail) - (arm_world @ th_pb.head)
            if d.length > 1e-4:
                thigh_dirs.append(d.normalized())
    if not thigh_dirs:
        return

    for pb in skirt_roots:
        head_w = arm_world @ pb.head
        tail_w = arm_world @ pb.tail
        rad_xy = Vector((head_w.x - pelvis_pos.x, head_w.y - pelvis_pos.y, 0.0))
        if rad_xy.length < 1e-4:
            continue
        u_rad = rad_xy.normalized()

        v_raw = (arm_world @ pb.children[0].head) - head_w if pb.children else tail_w - head_w
        if v_raw.length < 1e-4:
            continue
        v_rest = v_raw.normalized()
        theta_rest = math.atan2(
            max(0.0, v_rest.x * u_rad.x + v_rest.y * u_rad.y),
            max(-v_rest.z, 0.05),
        )

        theta_needed = 0.0
        for v_th in thigh_dirs:
            th_xy = Vector((v_th.x, v_th.y, 0.0))
            if th_xy.length <= 0.05:
                continue
            align = max(0.0, th_xy.normalized().dot(u_rad))
            if align <= 0.15:
                continue
            th_rad = max(0.0, v_th.x * u_rad.x + v_th.y * u_rad.y)
            theta_th = math.atan2(th_rad, max(-v_th.z, 0.15))
            theta_needed = max(theta_needed, (theta_th + 0.28) * (align ** 1.15))

        delta = min(max(0.0, theta_needed - theta_rest), math.radians(60.0))
        if delta <= 0.01:
            continue

        axis = u_rad.cross(Vector((0.0, 0.0, 1.0)))
        if axis.length < 1e-4:
            continue
        axis.normalize()
        q_test = Quaternion(axis, delta)
        if (q_test @ Vector((0.0, 0.0, -1.0))).dot(u_rad) < 0.0:
            axis = -axis

        q_world = Quaternion(axis, delta).to_matrix()
        r_cur_pose = (arm_world @ pb.matrix).to_3x3().normalized()
        r_cur_basis = pb.matrix_basis.to_3x3().normalized()
        r_no_basis = r_cur_pose @ r_cur_basis.inverted()
        r_target = q_world @ r_cur_pose
        pb.rotation_quaternion = (r_no_basis.inverted() @ r_target).to_quaternion()

    bpy.context.view_layer.update()


def main() -> None:
    args = parse_args()
    scene = bpy.context.scene
    yaws = (
        [float(y.strip()) for y in args.yaw_sweep.split(",") if y.strip()]
        if args.yaw_sweep.strip()
        else []
    )

    dst_arm = find_primary_armature(scene)
    if args.hide_knives:
        hidden_knives = 0
        for obj in scene.objects:
            if obj.type == "MESH" and ("飞刀" in obj.name or "knife" in obj.name.lower()):
                obj.hide_render = True
                obj.hide_viewport = True
                hidden_knives += 1
        print(f"HIDDEN KNIFE MESHES: {hidden_knives}")
    if dst_arm is not None and not args.unlock_hair:
        locked_count = lock_hair_constraints(dst_arm)
        print(f"LOCKED HAIR/TIE CONSTRAINTS: {locked_count}")

    retarget_ctx = None
    retarget_ctx_b = None
    if args.fbx.strip():
        if dst_arm is None:
            raise RuntimeError("No target Armature found in blend file.")
        retarget_ctx = prepare_mixamo_retarget(
            scene,
            dst_arm,
            args.fbx.strip(),
            lock_xy=not args.no_in_place,
        )
        if args.blend_to_fbx.strip():
            retarget_ctx_b = prepare_mixamo_retarget(
                scene,
                dst_arm,
                args.blend_to_fbx.strip(),
                lock_xy=not args.no_in_place,
            )
        if args.frame_list.strip():
            frames = [float(part.strip()) for part in args.frame_list.split(",") if part.strip()]
        elif args.target_frames > 0:
            f0, f1 = retarget_ctx["frame_range"]
            span = float(f1 - f0) if (f1 - f0 >= 2) else float(f1 - f0 + 1)
            frames = [float(f0) + span * float(i) / float(args.target_frames) for i in range(args.target_frames)]
        elif args.frames.strip().lower() == "auto":
            f0, f1 = retarget_ctx["frame_range"]
            end_f = f1 - 1 if (f1 - f0 >= 2) else f1
            frames = [float(f) for f in range(f0, end_f + 1, max(1, args.step))]
        else:
            frames = [float(f) for f in resolve_frames(scene, args.frames, args.step)]
    else:
        if args.frame_list.strip():
            frames = [float(part.strip()) for part in args.frame_list.split(",") if part.strip()]
        else:
            frames = [float(f) for f in resolve_frames(scene, args.frames, args.step)]

    # 始终以角色原始站姿包围盒锚定正交相机，确保不同动作序列帧的缩放与脚底基线完全一致。
    f0_int = int(math.floor(frames[0]))
    f0_sub = max(0.0, float(frames[0]) - f0_int)
    scene.frame_set(f0_int, subframe=f0_sub)
    bpy.context.view_layer.update()
    mins, maxs = get_render_bounds(scene)
    char_h = max(0.01, maxs.z - mins.z)
    center_xy = ((mins.x + maxs.x) * 0.5, (mins.y + maxs.y) * 0.5)

    blend_poses: list[tuple[dict, dict, float]] = []
    if retarget_ctx is not None and retarget_ctx_b is not None:
        pose_a = capture_retargeted_pose(
            scene,
            dst_arm,
            retarget_ctx,
            args.blend_from_frame,
            max_hip_z=args.max_hip_z,
            arm_abduction_deg=args.blend_from_arm_abduction_deg,
            torso_pitch_deg=args.blend_from_torso_pitch_deg,
        )
        n_blend = max(1, args.blend_frames)
        custom_alphas: list[float] | None = None
        if args.blend_alphas.strip():
            custom_alphas = [float(part.strip()) for part in args.blend_alphas.split(",") if part.strip()]
            if len(custom_alphas) != n_blend:
                raise ValueError(
                    f"--blend-alphas count ({len(custom_alphas)}) must equal --blend-frames ({n_blend})."
                )
        if args.blend_via_fbx.strip():
            retarget_ctx_mid = prepare_mixamo_retarget(
                scene,
                dst_arm,
                args.blend_via_fbx.strip(),
                lock_xy=not args.no_in_place,
            )
            pw7 = capture_retargeted_pose(scene, dst_arm, retarget_ctx_mid, 7.0, max_hip_z=args.max_hip_z)
            pw85 = capture_retargeted_pose(scene, dst_arm, retarget_ctx_mid, 8.5, max_hip_z=args.max_hip_z)
            pw10 = capture_retargeted_pose(scene, dst_arm, retarget_ctx_mid, 10.0, max_hip_z=args.max_hip_z)
            pr4 = capture_retargeted_pose(scene, dst_arm, retarget_ctx_b, 4.0, max_hip_z=args.max_hip_z)
            pr5 = capture_retargeted_pose(scene, dst_arm, retarget_ctx_b, 5.0, max_hip_z=args.max_hip_z)
            blend_poses.extend([
                (pose_a, pw7, 0.55),
                (pose_a, pw85, 0.90),
                (pw10, pr4, 0.65),
                (pr5, pr5, 1.0),
            ])
        elif args.blend_to_frame_end is None:
            pose_b = capture_retargeted_pose(
                scene,
                dst_arm,
                retarget_ctx_b,
                args.blend_to_frame,
                max_hip_z=args.max_hip_z,
                arm_abduction_deg=args.blend_to_arm_abduction_deg,
                torso_pitch_deg=args.blend_to_torso_pitch_deg,
            )
            for bi in range(n_blend):
                if custom_alphas is not None:
                    alpha = custom_alphas[bi]
                else:
                    t = float(bi + 1) / float(n_blend + 1)
                    alpha = t * t * (3.0 - 2.0 * t)
                blend_poses.append((pose_a, pose_b, alpha))
        else:
            for bi in range(n_blend):
                u = float(bi) / float(n_blend - 1) if n_blend > 1 else 1.0
                target_f = args.blend_to_frame + (args.blend_to_frame_end - args.blend_to_frame) * u
                pose_b_i = capture_retargeted_pose(
                    scene,
                    dst_arm,
                    retarget_ctx_b,
                    target_f,
                    max_hip_z=args.max_hip_z,
                    arm_abduction_deg=args.blend_to_arm_abduction_deg,
                    torso_pitch_deg=args.blend_to_torso_pitch_deg,
                )
                if custom_alphas is not None:
                    alpha = custom_alphas[bi]
                else:
                    alpha = 1.0 - (1.0 - float(bi + 1) / float(n_blend + 0.25)) ** 1.8
                blend_poses.append((pose_a, pose_b_i, alpha))

    setup_render(scene, args.size)
    if not args.keep_rim_light:
        counts = strip_pixel_edge_artifacts(scene)
        print(f"STRIPPED EDGE ARTIFACTS: {counts}")

    cam_data = bpy.data.cameras.new(name="PixelSpriteCam")
    cam_obj = bpy.data.objects.new(name="PixelSpriteCam", object_data=cam_data)
    scene.collection.objects.link(cam_obj)
    prev_cam = scene.camera
    scene.camera = cam_obj
    temp_light = ensure_key_light(scene)

    need_normal = bool(args.normal_output.strip())
    rendered_diffuse: list[np.ndarray] = []
    rendered_normal: list[np.ndarray] = []
    with tempfile.TemporaryDirectory() as tmp_dir:
        if blend_poses:
            jobs = [(float(idx), args.yaw, bp) for idx, bp in enumerate(blend_poses)]
        elif yaws:
            jobs = [(frames[0], yaw, None) for yaw in yaws]
        else:
            jobs = [(frame, args.yaw, None) for frame in frames]
        for idx, (frame, yaw_deg, blend_item) in enumerate(jobs):
            if blend_item is not None and dst_arm is not None:
                pose_a, pose_b, alpha = blend_item
                groove_name = retarget_ctx["groove_name"] if retarget_ctx else None
                apply_blended_pose(dst_arm, groove_name, pose_a, pose_b, alpha)
                if not args.unlock_hair:
                    for pb in dst_arm.pose.bones:
                        low = pb.name.lower()
                        if low.startswith("hair") or low.startswith("tie") or "髪" in pb.name or "发" in pb.name:
                            pb.rotation_mode = "QUATERNION"
                            pb.rotation_quaternion = Quaternion()
                            pb.location = Vector((0.0, 0.0, 0.0))
            elif retarget_ctx is not None:
                apply_retargeted_frame(
                    scene,
                    dst_arm,
                    retarget_ctx,
                    frame,
                    max_hip_z=args.max_hip_z,
                    arm_abduction_deg=args.arm_abduction_deg,
                    torso_pitch_deg=args.torso_pitch_deg,
                )
                if not args.unlock_hair:
                    for pb in dst_arm.pose.bones:
                        low = pb.name.lower()
                        if low.startswith("hair") or low.startswith("tie") or "髪" in pb.name or "发" in pb.name:
                            pb.rotation_mode = "QUATERNION"
                            pb.rotation_quaternion = Quaternion()
                            pb.location = Vector((0.0, 0.0, 0.0))
            else:
                f_int = int(math.floor(frame))
                scene.frame_set(f_int, subframe=max(0.0, float(frame) - f_int))
            position_camera(
                cam_obj,
                center_xy,
                mins.z,
                char_h,
                args.size,
                args.char_height,
                args.bottom_margin,
                yaw_deg,
            )
            tmp_png = os.path.join(tmp_dir, f"frame_{idx:04d}.png")
            scene.render.filepath = tmp_png
            bpy.ops.render.render(write_still=True)
            depth_arr = None
            if not args.no_inner_outline:
                depth_arr = render_depth_array(
                    scene, os.path.join(tmp_dir, f"depth_{idx:04d}.exr"), args.size
                )
                scene.render.filepath = tmp_png
            normal_arr = None
            if need_normal:
                normal_arr = render_normal_array(
                    scene, os.path.join(tmp_dir, f"norm_{idx:04d}.exr"), args.size
                )
                scene.render.filepath = tmp_png

            diff_f, norm_f = postprocess_frame(
                tmp_png,
                args.size,
                args.alpha_cutoff,
                args.color_levels,
                args.outline,
                depth=depth_arr,
                normal_vec=normal_arr,
                inner_threshold=args.inner_threshold,
                inner_darken=args.inner_darken,
            )
            if args.flip_x:
                diff_f = np.ascontiguousarray(diff_f[:, ::-1, :])
                if norm_f is not None:
                    norm_f = np.ascontiguousarray(norm_f[:, ::-1, :])
                    norm_f[:, :, 0] = 1.0 - norm_f[:, :, 0]
            rendered_diffuse.append(diff_f)
            if norm_f is not None:
                rendered_normal.append(norm_f)

    strip_sheet = np.concatenate(rendered_diffuse, axis=1)
    to_top_u8 = lambda arr: np.clip(np.floor(arr[::-1] * 255.0 + 0.5), 0, 255).astype(np.uint8)
    diffuse_u8_frames = [to_top_u8(f) for f in rendered_diffuse]
    normal_u8_frames = [to_top_u8(f) for f in rendered_normal] if need_normal else None

    if args.trim or args.json_output.strip():
        trim_margin_val = args.trim_margin if args.trim else 0
        diff_atlas, norm_atlas, frames_meta = pack_trimmed_frames(
            diffuse_u8_frames,
            normal_u8_frames,
            args.size,
            args.atlas_max_width if args.trim else args.size * len(diffuse_u8_frames),
            args.padding if args.trim else 0,
            trim_margin=trim_margin_val,
        )
        write_rgba8_png(diff_atlas, args.output)
        out_w, out_h = diff_atlas.shape[1], diff_atlas.shape[0]
        if need_normal and norm_atlas is not None:
            write_rgba8_png(norm_atlas, args.normal_output.strip())
            print(f"NORMAL ATLAS SAVED: {os.path.abspath(args.normal_output.strip())} ({out_w}x{out_h})")
        if args.json_output.strip():
            json_path = os.path.abspath(args.json_output.strip())
            os.makedirs(os.path.dirname(json_path), exist_ok=True)
            manifest = {
                "version": 1,
                "animation": args.anim_name,
                "fps": args.anim_fps,
                "loop": not args.no_loop,
                "facing": "left",
                "source_size": [args.size, args.size],
                "char_height": args.char_height,
                "trim_margin": trim_margin_val,
                "sprite_position": [0, -(args.size // 2 - args.bottom_margin)],
                "atlas_size": [out_w, out_h],
                "diffuse": os.path.basename(os.path.abspath(args.output)),
                "normal": os.path.basename(os.path.abspath(args.normal_output.strip())) if need_normal else "",
                "frames": frames_meta,
            }
            with open(json_path, "w", encoding="utf-8", newline="\n") as jf:
                json.dump(manifest, jf, ensure_ascii=False, indent=2)
                jf.write("\n")
            print(f"JSON SAVED: {json_path} (frames={len(frames_meta)}, atlas={out_w}x{out_h})")
    else:
        save_rgba_png(strip_sheet, args.output)
        out_w, out_h = strip_sheet.shape[1], strip_sheet.shape[0]
        if need_normal and normal_u8_frames is not None:
            norm_strip = np.concatenate(normal_u8_frames, axis=1)
            write_rgba8_png(norm_strip, args.normal_output.strip())
            print(f"NORMAL SHEET SAVED: {os.path.abspath(args.normal_output.strip())} ({out_w}x{out_h})")

    print(
        f"SPRITESHEET SAVED: {os.path.abspath(args.output)} "
        f"({out_w}x{out_h}, frames={len(rendered_diffuse)})"
    )

    if args.preview_scale > 1:
        stem, ext = os.path.splitext(args.output)
        preview_path = f"{stem}_{args.preview_scale}x{ext}"
        scaled = np.repeat(np.repeat(strip_sheet, args.preview_scale, axis=0), args.preview_scale, axis=1)
        save_rgba_png(scaled, preview_path)
        print(f"PREVIEW SAVED: {os.path.abspath(preview_path)} ({scaled.shape[1]}x{scaled.shape[0]})")

    scene.camera = prev_cam
    bpy.data.objects.remove(cam_obj, do_unlink=True)
    bpy.data.cameras.remove(cam_data)
    if temp_light is not None:
        light_data = temp_light.data
        bpy.data.objects.remove(temp_light, do_unlink=True)
        bpy.data.lights.remove(light_data)


if __name__ == "__main__":
    main()
