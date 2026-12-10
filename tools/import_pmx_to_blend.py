import argparse
import math
import os
import struct
import sys

import bpy
from mathutils import Euler, Matrix, Vector


def parse_args() -> argparse.Namespace:
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1 :]
    else:
        argv = []

    parser = argparse.ArgumentParser(
        description="Import an MMD PMX character + optional PMX knife prop into a clean cel-shaded .blend."
    )
    parser.add_argument("--pmx", required=True, help="Input character .pmx path.")
    parser.add_argument("--knife", default="", help="Optional throwing knife .pmx path.")
    parser.add_argument("--output", required=True, help="Output .blend path.")
    parser.add_argument("--scale", type=float, default=0.08, help="PMX-to-Blender scale factor.")
    return parser.parse_args(argv)


def _unpack_idx(data: bytes, pos: int, size: int, signed: bool) -> tuple[int, int]:
    if size == 1:
        fmt = "<b" if signed else "<B"
    elif size == 2:
        fmt = "<h" if signed else "<H"
    else:
        fmt = "<i"
    val = struct.unpack_from(fmt, data, pos)[0]
    return val, pos + size


def _unpack_vert_idx(data: bytes, pos: int, size: int) -> tuple[int, int]:
    if size == 1:
        val = struct.unpack_from("<B", data, pos)[0]
    elif size == 2:
        val = struct.unpack_from("<H", data, pos)[0]
    else:
        val = struct.unpack_from("<i", data, pos)[0]
    return val, pos + size


def parse_pmx(path: str) -> dict:
    with open(path, "rb") as f:
        data = f.read()

    if data[:4] != b"PMX ":
        raise ValueError(f"Not a PMX file: {path}")

    pos = 4
    ver = struct.unpack_from("<f", data, pos)[0]
    pos += 4
    gcount = data[pos]
    pos += 1
    g = data[pos : pos + gcount]
    pos += gcount

    enc = "utf-16-le" if g[0] == 0 else "utf-8"
    add_uv, v_sz, t_sz, m_sz, b_sz, _morph_sz, _rb_sz = g[1:8]

    def read_text() -> str:
        nonlocal pos
        byte_len = struct.unpack_from("<i", data, pos)[0]
        pos += 4
        text = data[pos : pos + byte_len].decode(enc, errors="replace")
        pos += byte_len
        return text

    name_jp = read_text()
    name_en = read_text()
    _comment_jp = read_text()
    _comment_en = read_text()

    v_cnt = struct.unpack_from("<i", data, pos)[0]
    pos += 4
    vertices = []
    for _ in range(v_cnt):
        px, py, pz, nx, ny, nz, u, v = struct.unpack_from("<8f", data, pos)
        pos += 32 + 16 * add_uv
        wt = data[pos]
        pos += 1
        weights = []
        if wt == 0:
            b0, pos = _unpack_idx(data, pos, b_sz, True)
            weights = [(b0, 1.0)]
        elif wt == 1:
            b0, pos = _unpack_idx(data, pos, b_sz, True)
            b1, pos = _unpack_idx(data, pos, b_sz, True)
            w0 = struct.unpack_from("<f", data, pos)[0]
            pos += 4
            weights = [(b0, w0), (b1, 1.0 - w0)]
        elif wt in (2, 4):
            bs = []
            for _ in range(4):
                bi, pos = _unpack_idx(data, pos, b_sz, True)
                bs.append(bi)
            ws = struct.unpack_from("<4f", data, pos)
            pos += 16
            weights = [(b, w) for b, w in zip(bs, ws) if b >= 0 and w > 1e-4]
        elif wt == 3:
            b0, pos = _unpack_idx(data, pos, b_sz, True)
            b1, pos = _unpack_idx(data, pos, b_sz, True)
            w0 = struct.unpack_from("<f", data, pos)[0]
            pos += 4 + 36
            weights = [(b0, w0), (b1, 1.0 - w0)]
        else:
            raise ValueError(f"Unsupported PMX weight type {wt} in {path}")
        pos += 4  # edge scale
        vertices.append(((px, py, pz), (nx, ny, nz), (u, v), weights))

    idx_cnt = struct.unpack_from("<i", data, pos)[0]
    pos += 4
    indices = []
    for _ in range(idx_cnt):
        vi, pos = _unpack_vert_idx(data, pos, v_sz)
        indices.append(vi)

    t_cnt = struct.unpack_from("<i", data, pos)[0]
    pos += 4
    textures = [read_text() for _ in range(t_cnt)]

    m_cnt = struct.unpack_from("<i", data, pos)[0]
    pos += 4
    materials = []
    tri_offset = 0
    for _ in range(m_cnt):
        mat_name = read_text()
        _mat_en = read_text()
        diffuse = struct.unpack_from("<4f", data, pos)
        pos += 16
        _spec = struct.unpack_from("<4f", data, pos)
        pos += 16
        _amb = struct.unpack_from("<3f", data, pos)
        pos += 12
        draw_flags = data[pos]
        pos += 1
        pos += 20  # edge color + size
        tex_idx, pos = _unpack_idx(data, pos, t_sz, True)
        _sph_idx, pos = _unpack_idx(data, pos, t_sz, True)
        _sph_mode = data[pos]
        pos += 1
        toon_flag = data[pos]
        pos += 1
        if toon_flag == 0:
            _toon_idx, pos = _unpack_idx(data, pos, t_sz, True)
        else:
            pos += 1
        _memo = read_text()
        mat_idx_cnt = struct.unpack_from("<i", data, pos)[0]
        pos += 4
        tex_rel = textures[tex_idx] if 0 <= tex_idx < len(textures) else ""
        materials.append(
            {
                "name": mat_name,
                "diffuse": diffuse,
                "draw_flags": draw_flags,
                "tex_rel": tex_rel,
                "idx_start": tri_offset,
                "idx_end": tri_offset + mat_idx_cnt,
            }
        )
        tri_offset += mat_idx_cnt

    b_cnt = struct.unpack_from("<i", data, pos)[0]
    pos += 4
    bones = []
    for i in range(b_cnt):
        bname = read_text()
        _bname_en = read_text()
        bpos = struct.unpack_from("<3f", data, pos)
        pos += 12
        parent_idx, pos = _unpack_idx(data, pos, b_sz, True)
        _layer, flags = struct.unpack_from("<iH", data, pos)
        pos += 6
        tail_bone = -1
        tail_offset = (0.0, 0.0, 0.0)
        if flags & 0x0001:
            tail_bone, pos = _unpack_idx(data, pos, b_sz, True)
        else:
            tail_offset = struct.unpack_from("<3f", data, pos)
            pos += 12
        if (flags & 0x0100) or (flags & 0x0200):
            _gp, pos = _unpack_idx(data, pos, b_sz, True)
            pos += 4
        if flags & 0x0400:
            pos += 12
        if flags & 0x0800:
            pos += 24
        if flags & 0x2000:
            pos += 4
        if flags & 0x0020:
            _ik_t, pos = _unpack_idx(data, pos, b_sz, True)
            pos += 8
            lk_cnt = struct.unpack_from("<i", data, pos)[0]
            pos += 4
            for _ in range(lk_cnt):
                _lb, pos = _unpack_idx(data, pos, b_sz, True)
                has_lim = data[pos]
                pos += 1
                if has_lim:
                    pos += 24
        bones.append(
            {
                "index": i,
                "name": bname,
                "pos": bpos,
                "parent": parent_idx,
                "flags": flags,
                "tail_bone": tail_bone,
                "tail_offset": tail_offset,
            }
        )

    return {
        "version": ver,
        "name": name_jp or name_en,
        "vertices": vertices,
        "indices": indices,
        "materials": materials,
        "bones": bones,
    }


def pmx_vec_to_blender(v: tuple[float, float, float], scale: float) -> Vector:
    return Vector((v[0] * scale, v[2] * scale, v[1] * scale))


def resolve_texture_path(pmx_dir: str, rel_path: str) -> str | None:
    if not rel_path:
        return None
    normalized = rel_path.replace("\\", os.sep).replace("/", os.sep)
    candidate = os.path.join(pmx_dir, normalized)
    if os.path.isfile(candidate):
        return candidate
    basename = os.path.basename(normalized)
    tex_candidate = os.path.join(pmx_dir, "tex", basename)
    if os.path.isfile(tex_candidate):
        return tex_candidate
    return None


def image_has_transparency(img: bpy.types.Image) -> bool:
    import numpy as np

    w, h = img.size[0], img.size[1]
    if w == 0 or h == 0:
        return False
    buf = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(buf)
    return bool(buf[3::4].min() < 0.99)


def build_cel_material(
    name: str,
    diffuse: tuple[float, float, float, float],
    tex_path: str | None,
    double_sided: bool,
    image_cache: dict[str, tuple[bpy.types.Image, bool]],
    tint_mul: tuple[float, float, float] = (1.0, 1.0, 1.0),
) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    mat.use_backface_culling = not double_sided

    nt = mat.node_tree
    nt.nodes.clear()
    links = nt.links

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    out.location = (620, 0)

    diff_bsdf = nt.nodes.new("ShaderNodeBsdfDiffuse")
    diff_bsdf.location = (-360, -200)

    s2rgb = nt.nodes.new("ShaderNodeShaderToRGB")
    s2rgb.location = (-160, -200)
    links.new(diff_bsdf.outputs["BSDF"], s2rgb.inputs["Shader"])

    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.location = (40, -200)
    ramp.color_ramp.elements[0].position = 0.38
    ramp.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
    ramp.color_ramp.elements[1].position = 0.46
    ramp.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)
    links.new(s2rgb.outputs["Color"], ramp.inputs["Fac"])

    mix_col = nt.nodes.new("ShaderNodeMix")
    mix_col.data_type = "RGBA"
    mix_col.blend_type = "MIX"
    mix_col.location = (220, 40)

    shadow_mul = nt.nodes.new("ShaderNodeMix")
    shadow_mul.data_type = "RGBA"
    shadow_mul.blend_type = "MULTIPLY"
    shadow_mul.location = (0, 140)
    shadow_mul.inputs[0].default_value = 1.0
    shadow_mul.inputs[7].default_value = (0.62, 0.64, 0.78, 1.0)

    diff_col = (
        diffuse[0] * tint_mul[0],
        diffuse[1] * tint_mul[1],
        diffuse[2] * tint_mul[2],
        1.0,
    )
    tex_node = None
    has_alpha = False
    if tex_path is not None:
        if tex_path not in image_cache:
            im = bpy.data.images.load(tex_path, check_existing=True)
            image_cache[tex_path] = (im, image_has_transparency(im))
        im, has_alpha = image_cache[tex_path]

        tex_node = nt.nodes.new("ShaderNodeTexImage")
        tex_node.image = im
        tex_node.location = (-420, 140)

        tint = nt.nodes.new("ShaderNodeMix")
        tint.data_type = "RGBA"
        tint.blend_type = "MULTIPLY"
        tint.location = (-200, 140)
        tint.inputs[0].default_value = 1.0
        tint.inputs[7].default_value = diff_col
        links.new(tex_node.outputs["Color"], tint.inputs[6])

        links.new(tint.outputs[2], shadow_mul.inputs[6])
        links.new(tint.outputs[2], mix_col.inputs[7])
    else:
        shadow_mul.inputs[6].default_value = diff_col
        mix_col.inputs[7].default_value = diff_col

    links.new(ramp.outputs["Color"], mix_col.inputs[0])
    links.new(shadow_mul.outputs[2], mix_col.inputs[6])

    emission = nt.nodes.new("ShaderNodeEmission")
    emission.location = (390, 40)
    emission.inputs["Strength"].default_value = 1.0
    links.new(mix_col.outputs[2], emission.inputs["Color"])

    if tex_node is not None and has_alpha:
        alpha_cmp = nt.nodes.new("ShaderNodeMath")
        alpha_cmp.operation = "GREATER_THAN"
        alpha_cmp.location = (220, -280)
        alpha_cmp.inputs[1].default_value = 0.4
        links.new(tex_node.outputs["Alpha"], alpha_cmp.inputs[0])

        transp = nt.nodes.new("ShaderNodeBsdfTransparent")
        transp.location = (390, -140)

        mix_shader = nt.nodes.new("ShaderNodeMixShader")
        mix_shader.location = (520, -40)
        links.new(alpha_cmp.outputs["Value"], mix_shader.inputs[0])
        links.new(transp.outputs["BSDF"], mix_shader.inputs[1])
        links.new(emission.outputs["Emission"], mix_shader.inputs[2])
        links.new(mix_shader.outputs["Shader"], out.inputs["Surface"])
    else:
        links.new(emission.outputs["Emission"], out.inputs["Surface"])

    return mat


def build_two_tone_material(
    name: str,
    shadow_rgb: tuple[float, float, float],
    lit_rgb: tuple[float, float, float],
) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    links = nt.links

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    out.location = (520, 0)
    diff = nt.nodes.new("ShaderNodeBsdfDiffuse")
    diff.location = (-260, 0)
    s2rgb = nt.nodes.new("ShaderNodeShaderToRGB")
    s2rgb.location = (-60, 0)
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.location = (120, 0)
    ramp.color_ramp.elements[0].position = 0.0
    ramp.color_ramp.elements[0].color = (*shadow_rgb, 1.0)
    ramp.color_ramp.elements[1].position = 0.35
    ramp.color_ramp.elements[1].color = (*lit_rgb, 1.0)
    emission = nt.nodes.new("ShaderNodeEmission")
    emission.location = (360, 0)
    emission.inputs["Strength"].default_value = 1.0

    links.new(diff.outputs["BSDF"], s2rgb.inputs["Shader"])
    links.new(s2rgb.outputs["Color"], ramp.inputs["Fac"])
    links.new(ramp.outputs["Color"], emission.inputs["Color"])
    links.new(emission.outputs["Emission"], out.inputs["Surface"])
    return mat


def build_armature(pmx: dict, scale: float, name: str) -> tuple[bpy.types.Object, list[str]]:
    arm_data = bpy.data.armatures.new(name=name)
    arm_obj = bpy.data.objects.new(name=name, object_data=arm_data)
    bpy.context.scene.collection.objects.link(arm_obj)

    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")

    edit_bones = []
    unique_names = []
    used_names: set[str] = set()
    for b in pmx["bones"]:
        bname = b["name"] or f"Bone_{b['index']}"
        if bname in used_names:
            suffix = 1
            while f"{bname}.{suffix:03d}" in used_names:
                suffix += 1
            bname = f"{bname}.{suffix:03d}"
        used_names.add(bname)
        unique_names.append(bname)

    try:
        for b, bname in zip(pmx["bones"], unique_names):
            eb = arm_data.edit_bones.new(bname)
            head = pmx_vec_to_blender(b["pos"], scale)
            eb.head = head
            if b["flags"] & 0x0001:
                tb = b["tail_bone"]
                if 0 <= tb < len(pmx["bones"]):
                    tail = pmx_vec_to_blender(pmx["bones"][tb]["pos"], scale)
                else:
                    tail = head + Vector((0.0, 0.0, -0.05))
            else:
                tail = head + pmx_vec_to_blender(b["tail_offset"], scale)
            if (tail - head).length < 1e-4:
                tail = head + Vector((0.0, 0.0, -0.05))
            eb.tail = tail
            edit_bones.append(eb)

        for b, eb in zip(pmx["bones"], edit_bones):
            pi = b["parent"]
            if 0 <= pi < len(edit_bones) and pi != b["index"]:
                eb.parent = edit_bones[pi]
                eb.use_connect = False

        reparented = []
        for toe_name, ankle_name in (("左つま先", "左足首D"), ("右つま先", "右足首D")):
            toe_eb = arm_data.edit_bones.get(toe_name)
            ankle_eb = arm_data.edit_bones.get(ankle_name)
            if toe_eb is not None and ankle_eb is not None:
                toe_eb.parent = ankle_eb
                toe_eb.use_connect = False
                reparented.append(f"{toe_name}->{ankle_name}")
        if reparented:
            print("REPARENTED TOE BONES:", ", ".join(reparented))

        if "腰" not in arm_data.edit_bones:
            pelvis_eb = arm_data.edit_bones.get("下半身")
            groove_eb = arm_data.edit_bones.get("グルーブ")
            if (
                pelvis_eb is not None
                and groove_eb is not None
                and pelvis_eb.parent is not None
                and pelvis_eb.parent.name == "センター"
            ):
                pelvis_eb.parent = groove_eb
                pelvis_eb.use_connect = False
                print("REPARENTED PELVIS: 下半身->グルーブ")
    finally:
        bpy.ops.object.mode_set(mode="OBJECT")

    return arm_obj, unique_names


def _material_tint(mat_name: str) -> tuple[float, float, float]:
    if mat_name in ("前髪", "后髪", "辫子"):
        return (0.76, 0.80, 0.92)
    if mat_name in ("头发", "发结"):
        return (0.92, 0.96, 1.08)
    if mat_name in ("脸", "身体", "体"):
        return (1.08, 0.94, 0.88) if mat_name in ("体", "脸") else (1.0, 0.82, 0.74)
    if mat_name in ("女仆装2", "女仆裙"):
        return (0.66, 0.74, 0.94)
    if mat_name in ("ベスト", "スカート"):
        return (0.90, 0.94, 1.08)
    if mat_name == "袜":
        return (0.80, 0.82, 0.94)
    if mat_name == "臂花":
        return (0.74, 0.80, 0.98)
    if mat_name in ("女仆发卡", "裙后蝴蝶结", "领口", "女仆装1"):
        return (0.86, 0.88, 0.97)
    if mat_name in ("ブラウス", "ブリム(レース)", "エプロンフリル", "フリル(ブリム)", "ニーソ", "フリル(ニーソ)"):
        return (0.96, 0.97, 1.02)
    return (1.0, 1.0, 1.0)


def build_character_mesh(
    pmx: dict,
    pmx_dir: str,
    scale: float,
    arm_obj: bpy.types.Object,
    bone_names: list[str],
) -> bpy.types.Object:
    mesh = bpy.data.meshes.new(name="Sakuya_Body")
    obj = bpy.data.objects.new(name="Sakuya_Body", object_data=mesh)
    bpy.context.scene.collection.objects.link(obj)

    coords = [pmx_vec_to_blender(v[0], scale) for v in pmx["vertices"]]
    uvs_raw = [(v[2][0], 1.0 - v[2][1]) for v in pmx["vertices"]]

    image_cache: dict[str, tuple[bpy.types.Image, bool]] = {}
    kept_mats: list[bpy.types.Material] = []
    faces: list[tuple[int, int, int]] = []
    face_mats: list[int] = []

    indices = pmx["indices"]
    for mat_info in pmx["materials"]:
        if mat_info["diffuse"][3] <= 0.01 or mat_info["name"] == "小表情":
            continue
        tex_path = resolve_texture_path(pmx_dir, mat_info["tex_rel"])
        double_sided = bool(mat_info["draw_flags"] & 0x01)
        b_mat = build_cel_material(
            mat_info["name"],
            mat_info["diffuse"],
            tex_path,
            double_sided,
            image_cache,
            tint_mul=_material_tint(mat_info["name"]),
        )
        mat_slot_idx = len(kept_mats)
        kept_mats.append(b_mat)
        mesh.materials.append(b_mat)

        for pos in range(mat_info["idx_start"], mat_info["idx_end"], 3):
            i0, i1, i2 = indices[pos], indices[pos + 1], indices[pos + 2]
            if i0 == i1 or i1 == i2 or i0 == i2:
                continue
            # Reverse winding so PMX CW front faces become Blender CCW outward normals.
            faces.append((i0, i2, i1))
            face_mats.append(mat_slot_idx)

    mesh.from_pydata(coords, [], faces)
    mesh.update()

    for poly, m_idx in zip(mesh.polygons, face_mats):
        poly.material_index = m_idx
        poly.use_smooth = True

    uv_layer = mesh.uv_layers.new(name="UVMap")
    for loop in mesh.loops:
        uv_layer.data[loop.index].uv = uvs_raw[loop.vertex_index]

    vgroups: dict[int, bpy.types.VertexGroup] = {}
    for vi, vert_data in enumerate(pmx["vertices"]):
        weights = vert_data[3]
        total = sum(w for b_idx, w in weights if 0 <= b_idx < len(bone_names) and w > 0.0)
        if total <= 0.0:
            continue
        for b_idx, w in weights:
            if not (0 <= b_idx < len(bone_names)) or w <= 0.0:
                continue
            vg = vgroups.get(b_idx)
            if vg is None:
                vg = obj.vertex_groups.new(name=bone_names[b_idx])
                vgroups[b_idx] = vg
            vg.add([vi], w / total, "REPLACE")

    obj.parent = arm_obj
    arm_mod = obj.modifiers.new(name="Armature", type="ARMATURE")
    arm_mod.object = arm_obj
    return obj


def build_knife_mesh(knife_pmx: dict, scale: float, name: str, mats: list[bpy.types.Material]) -> bpy.types.Object:
    mesh = bpy.data.meshes.new(name=name)
    obj = bpy.data.objects.new(name=name, object_data=mesh)
    bpy.context.scene.collection.objects.link(obj)

    for m in mats:
        mesh.materials.append(m)

    # Center grip (PMX z=-1.90) at local origin; PMX->Blender maps blade tip (+Z_pmx) to +Y.
    grip_z = -1.90
    coords = [
        Vector((v[0][0] * scale, (v[0][2] - grip_z) * scale, v[0][1] * scale))
        for v in knife_pmx["vertices"]
    ]
    indices = knife_pmx["indices"]
    faces = []
    face_mats = []
    for mat_slot_idx, mat_info in enumerate(knife_pmx["materials"]):
        for pos in range(mat_info["idx_start"], mat_info["idx_end"], 3):
            i0, i1, i2 = indices[pos], indices[pos + 1], indices[pos + 2]
            if i0 == i1 or i1 == i2 or i0 == i2:
                continue
            faces.append((i0, i2, i1))
            face_mats.append(min(mat_slot_idx, len(mats) - 1))

    mesh.from_pydata(coords, [], faces)
    mesh.update()
    for poly, m_idx in zip(mesh.polygons, face_mats):
        poly.material_index = m_idx
        poly.use_smooth = False
    return obj


def attach_blue_knives(arm_obj: bpy.types.Object, knife_path: str, scale: float) -> None:
    knife_pmx = parse_pmx(knife_path)
    mat_blade = build_two_tone_material(
        "飞刀蓝_银刃",
        shadow_rgb=(0.42, 0.50, 0.64),
        lit_rgb=(0.90, 0.94, 1.00),
    )
    mat_handle = build_two_tone_material(
        "飞刀蓝_蓝柄",
        shadow_rgb=(0.05, 0.14, 0.48),
        lit_rgb=(0.14, 0.36, 0.92),
    )

    bpy.context.view_layer.update()
    hands = [
        ("左手首", "左中指１", "飞刀蓝_左手", 1.0),
        ("右手首", "右中指１", "飞刀蓝_右手", -1.0),
    ]
    for wrist_name, finger_name, obj_name, side in hands:
        wrist_pb = arm_obj.pose.bones.get(wrist_name)
        if wrist_pb is None:
            print(f"WARNING: Hand bone {wrist_name} not found, skipping {obj_name}.")
            continue

        wrist_head = arm_obj.matrix_world @ wrist_pb.head
        finger_pb = arm_obj.pose.bones.get(finger_name)
        if finger_pb is not None:
            finger_head = arm_obj.matrix_world @ finger_pb.head
            palm_pos = wrist_head.lerp(finger_head, 0.45) + Vector((0.0, -0.012, -0.012))
        else:
            palm_pos = wrist_head + Vector((side * 0.035, -0.015, -0.02))

        # Local +Y is blade tip; rotate +180 deg around Z so blade points forward (-Y).
        rot_world = Euler(
            (math.radians(-15.0), 0.0, math.pi + side * math.radians(-18.0)),
            "XYZ",
        ).to_matrix().to_4x4()
        desired_world = Matrix.Translation(palm_pos) @ rot_world

        knife_obj = build_knife_mesh(knife_pmx, scale, obj_name, [mat_blade, mat_handle])
        parent_matrix = (
            arm_obj.matrix_world
            @ wrist_pb.matrix
            @ Matrix.Translation((0.0, wrist_pb.length, 0.0))
        )
        knife_obj.parent = arm_obj
        knife_obj.parent_type = "BONE"
        knife_obj.parent_bone = wrist_name
        knife_obj.matrix_parent_inverse = parent_matrix.inverted()
        knife_obj.matrix_basis = desired_world

    bpy.context.view_layer.update()
    for _wrist_name, _finger_name, obj_name, _side in hands:
        ko = bpy.data.objects.get(obj_name)
        if ko is not None:
            p = ko.matrix_world.translation
            print(f"ATTACHED KNIFE {obj_name}: pos=({p.x:.3f}, {p.y:.3f}, {p.z:.3f})")


def compact_rear_ribbon(arm_obj: bpy.types.Object) -> None:
    bpy.context.view_layer.update()
    tip_pb = arm_obj.pose.bones.get("蝴蝶结1_11_1")
    before_pt = (arm_obj.matrix_world @ tip_pb.head).copy() if tip_pb is not None else None
    axis_x = Vector((1.0, 0.0, 0.0))
    for rb_name in ("蝴蝶结1_0_1", "M-蝴蝶结1_0_1"):
        pb = arm_obj.pose.bones.get(rb_name)
        if pb is None:
            continue
        pb.scale = Vector((0.45, 0.45, 0.45))
        head_w = arm_obj.matrix_world @ pb.head
        tail_w = arm_obj.matrix_world @ pb.children[0].head if pb.children else arm_obj.matrix_world @ pb.tail
        tail_dir = tail_w - head_w
        if tail_dir.length < 1e-4:
            continue
        tail_dir.normalize()
        r_cur = (arm_obj.matrix_world @ pb.matrix).to_3x3().normalized()
        r_basis = pb.matrix_basis.to_3x3().normalized()
        r_no_basis = r_cur @ r_basis.inverted()
        angle = math.radians(32.0)
        if (Matrix.Rotation(-angle, 3, axis_x) @ tail_dir).z < (Matrix.Rotation(angle, 3, axis_x) @ tail_dir).z:
            angle = -angle
        r_target = Matrix.Rotation(angle, 3, axis_x) @ r_cur
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = (r_no_basis.inverted() @ r_target).to_quaternion()
    bpy.context.view_layer.update()
    if tip_pb is not None and before_pt is not None:
        after_pt = arm_obj.matrix_world @ tip_pb.head
        print(
            f"RIBBON_TIP 蝴蝶结1_11_1: "
            f"before=({before_pt.x:.3f},{before_pt.y:.3f},{before_pt.z:.3f}) "
            f"after=({after_pt.x:.3f},{after_pt.y:.3f},{after_pt.z:.3f})"
        )


def main() -> None:
    args = parse_args()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene

    pmx_path = os.path.abspath(args.pmx)
    pmx_dir = os.path.dirname(pmx_path)
    pmx = parse_pmx(pmx_path)

    arm_obj, bone_names = build_armature(pmx, args.scale, "Sakuya_Armature")
    body_obj = build_character_mesh(pmx, pmx_dir, args.scale, arm_obj, bone_names)
    compact_rear_ribbon(arm_obj)

    if args.knife.strip():
        attach_blue_knives(arm_obj, os.path.abspath(args.knife.strip()), args.scale)

    light_data = bpy.data.lights.new(name="CelKeyLight", type="SUN")
    light_data.energy = 1.8
    light_obj = bpy.data.objects.new(name="CelKeyLight", object_data=light_data)
    scene.collection.objects.link(light_obj)
    light_obj.rotation_euler = (math.radians(50.0), 0.0, math.radians(25.0))

    if scene.world is None:
        scene.world = bpy.data.worlds.new(name="World")
    scene.world.use_nodes = True
    bg = scene.world.node_tree.nodes.get("Background")
    if bg is not None:
        bg.inputs[0].default_value = (0.05, 0.05, 0.08, 1.0)
        bg.inputs[1].default_value = 0.15

    bpy.ops.file.pack_all()
    out_path = os.path.abspath(args.output)
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=out_path)
    print(
        f"IMPORTED BLEND SAVED: {out_path} "
        f"(verts={len(body_obj.data.vertices)}, polys={len(body_obj.data.polygons)}, "
        f"mats={len(body_obj.data.materials)}, bones={len(arm_obj.data.bones)})"
    )


if __name__ == "__main__":
    main()
