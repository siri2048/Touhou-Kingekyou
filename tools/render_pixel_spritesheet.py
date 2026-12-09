import argparse
import math
import os
import sys
import tempfile

import bpy
import numpy as np
from mathutils import Vector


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
    parser.add_argument("--char-height", type=int, default=58, help="Target character height in pixels.")
    parser.add_argument("--bottom-margin", type=int, default=2, help="Bottom padding in pixels.")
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


def postprocess_frame(
    png_path: str,
    size: int,
    alpha_cutoff: float,
    color_levels: int,
    outline: int,
) -> np.ndarray:
    img = bpy.data.images.load(png_path, check_existing=False)
    try:
        arr = np.empty(size * size * 4, dtype=np.float32)
        img.pixels.foreach_get(arr)
        rgba = arr.reshape((size, size, 4))
    finally:
        bpy.data.images.remove(img)

    mask = rgba[:, :, 3] >= alpha_cutoff
    rgba[:, :, 3] = np.where(mask, 1.0, 0.0)
    rgba[~mask, :3] = 0.0

    if color_levels > 0:
        levels = float(color_levels)
        rgba[mask, :3] = np.clip(
            np.floor(rgba[mask, :3] * levels + 0.5) / levels, 0.0, 1.0
        )

    if outline > 0:
        ink = np.array([0.078, 0.071, 0.114, 1.0], dtype=np.float32)
        filled = mask.copy()
        for _ in range(outline):
            dilated = filled.copy()
            dilated[1:, :] |= filled[:-1, :]
            dilated[:-1, :] |= filled[1:, :]
            dilated[:, 1:] |= filled[:, :-1]
            dilated[:, :-1] |= filled[:, 1:]
            border = dilated & (~filled)
            rgba[border] = ink
            filled = dilated

    return rgba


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


def main() -> None:
    args = parse_args()
    scene = bpy.context.scene
    frames = resolve_frames(scene, args.frames, args.step)
    yaws = (
        [float(y.strip()) for y in args.yaw_sweep.split(",") if y.strip()]
        if args.yaw_sweep.strip()
        else []
    )

    scene.frame_set(frames[0])
    mins, maxs = get_render_bounds(scene)
    char_h = max(0.01, maxs.z - mins.z)
    center_xy = ((mins.x + maxs.x) * 0.5, (mins.y + maxs.y) * 0.5)

    setup_render(scene, args.size)

    cam_data = bpy.data.cameras.new(name="PixelSpriteCam")
    cam_obj = bpy.data.objects.new(name="PixelSpriteCam", object_data=cam_data)
    scene.collection.objects.link(cam_obj)
    prev_cam = scene.camera
    scene.camera = cam_obj
    temp_light = ensure_key_light(scene)

    rendered_frames: list[np.ndarray] = []
    with tempfile.TemporaryDirectory() as tmp_dir:
        jobs = (
            [(frames[0], yaw) for yaw in yaws]
            if yaws
            else [(frame, args.yaw) for frame in frames]
        )
        for idx, (frame, yaw_deg) in enumerate(jobs):
            scene.frame_set(frame)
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
            rendered_frames.append(
                postprocess_frame(
                    tmp_png,
                    args.size,
                    args.alpha_cutoff,
                    args.color_levels,
                    args.outline,
                )
            )

    sheet = np.concatenate(rendered_frames, axis=1)
    save_rgba_png(sheet, args.output)
    print(
        f"SPRITESHEET SAVED: {os.path.abspath(args.output)} "
        f"({sheet.shape[1]}x{sheet.shape[0]}, frames={len(rendered_frames)})"
    )

    if args.preview_scale > 1:
        stem, ext = os.path.splitext(args.output)
        preview_path = f"{stem}_{args.preview_scale}x{ext}"
        scaled = np.repeat(np.repeat(sheet, args.preview_scale, axis=0), args.preview_scale, axis=1)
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
