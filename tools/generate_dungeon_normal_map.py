"""Generate OpenGL (+Y up) normal maps for the dungeon atlases."""

import argparse
from pathlib import Path
import numpy as np
from PIL import Image
from scipy import ndimage

from hd_pixel_upscale import upscale_dungeon_tileset_hd


TILE_SIZE = 32
SCHARR_X = np.array([[-3.0, 0.0, 3.0], [-10.0, 0.0, 10.0], [-3.0, 0.0, 3.0]], dtype=np.float32) / 32.0
SCHARR_Y = SCHARR_X.T


def bevel_profile(dist: np.ndarray, radius: float) -> np.ndarray:
	t = np.clip(dist / max(radius, 1e-5), 0.0, 1.0)
	return np.sqrt(np.maximum(0.0, 1.0 - (1.0 - t) ** 2)).astype(np.float32)


def normalize_normals(nx: np.ndarray, ny: np.ndarray, nz: np.ndarray) -> np.ndarray:
	length = np.sqrt(nx * nx + ny * ny + nz * nz)
	length = np.maximum(length, 1e-6)
	return np.stack([nx / length, ny / length, nz / length], axis=-1).astype(np.float32)


def height_to_normal(height: np.ndarray, strength: float) -> np.ndarray:
	gx = ndimage.correlate(height.astype(np.float32), SCHARR_X, mode="nearest")
	gy = ndimage.correlate(height.astype(np.float32), SCHARR_Y, mode="nearest")
	# Godot 4 2D OpenGL convention: +X right, +Y up, +Z out of screen.
	nx = -gx * strength
	ny = gy * strength
	nz = np.ones_like(nx, dtype=np.float32)
	return normalize_normals(nx, ny, nz)


def whiteout_blend(n_macro: np.ndarray, n_detail: np.ndarray) -> np.ndarray:
	nx = n_macro[..., 0] + n_detail[..., 0]
	ny = n_macro[..., 1] + n_detail[..., 1]
	nz = np.maximum(0.05, n_macro[..., 2] * n_detail[..., 2])
	return normalize_normals(nx, ny, nz)


def compute_luminance(rgb: np.ndarray) -> np.ndarray:
	return (0.299 * rgb[..., 0] + 0.587 * rgb[..., 1] + 0.114 * rgb[..., 2]).astype(np.float32)


def normalize_luminance(lum: np.ndarray, mask: np.ndarray, p_low: float = 2.0, p_high: float = 98.0) -> np.ndarray:
	if not np.any(mask):
		return np.zeros_like(lum, dtype=np.float32)
	vals = lum[mask]
	lo = float(np.percentile(vals, p_low))
	hi = float(np.percentile(vals, p_high))
	if hi - lo < 1e-4:
		return np.zeros_like(lum, dtype=np.float32)
	return np.clip((lum - lo) / (hi - lo), 0.0, 1.0).astype(np.float32)


def flat_normal_field(h: int, w: int) -> np.ndarray:
	n = np.zeros((h, w, 3), dtype=np.float32)
	n[..., 2] = 1.0
	return n


def gen_brick_wall(patch: np.ndarray, mortar_thresh: float, strength: float = 3.4) -> np.ndarray:
	opaque = patch[..., 3] > 10
	lum = compute_luminance(patch[..., :3])
	l_norm = normalize_luminance(lum, opaque)

	mortar = (~opaque) | (lum <= mortar_thresh)
	h_brick = bevel_profile(ndimage.distance_transform_edt(~mortar), radius=3.0)
	h_sil = bevel_profile(ndimage.distance_transform_edt(opaque), radius=3.4)

	# Cap highlight strips so pre-baked top highlights don't invert into downward grooves.
	l_cap = np.minimum(l_norm, 0.52) + 0.12 * np.maximum(0.0, l_norm - 0.52)
	l_cap = ndimage.gaussian_filter(l_cap, sigma=0.55)

	height = 0.65 * h_brick + 0.20 * h_sil + 0.15 * l_cap
	height = np.where(opaque, height, 0.0)
	height = ndimage.gaussian_filter(height, sigma=0.45)

	n = height_to_normal(height, strength=strength)
	top_lip = opaque & (l_norm > 0.70)
	ny = np.where(top_lip, n[..., 1] + 0.22, n[..., 1])
	n = normalize_normals(n[..., 0], ny, n[..., 2])
	return np.where(opaque[..., None], n, flat_normal_field(*opaque.shape))


def gen_stone_blocks(patch: np.ndarray, seam_thresh: float = 11.5, strength: float = 3.6) -> np.ndarray:
	opaque = patch[..., 3] > 10
	lum = compute_luminance(patch[..., :3])

	seam = (~opaque) | (lum <= seam_thresh)
	h_stone = bevel_profile(ndimage.distance_transform_edt(~seam), radius=3.6)
	h_sil = bevel_profile(ndimage.distance_transform_edt(opaque), radius=5.0)

	detail_mask = opaque & (lum > seam_thresh)
	l_norm = normalize_luminance(lum, detail_mask)
	l_cap = np.minimum(l_norm, 0.58) + 0.18 * np.maximum(0.0, l_norm - 0.58)
	l_cap = np.where(detail_mask, l_cap, 0.0)
	l_cap = ndimage.gaussian_filter(l_cap, sigma=0.5)

	height = 0.55 * h_stone + 0.30 * h_sil + 0.15 * l_cap
	height = np.where(opaque, height, 0.0)
	height = ndimage.gaussian_filter(height, sigma=0.5)

	n = height_to_normal(height, strength=strength)
	sil_dist = ndimage.distance_transform_edt(opaque)
	up_rim = opaque & (l_norm > 0.72) & (sil_dist <= 8.0)
	# Also ensure we only boost upward on pixels near top edges (not bottom edges).
	above_transparent = np.zeros_like(opaque)
	above_transparent[1:, :] = ~opaque[:-1, :]
	near_top = ndimage.binary_dilation(above_transparent, iterations=7)
	up_rim = up_rim & near_top
	ny = np.where(up_rim, n[..., 1] + 0.18, n[..., 1])
	n = normalize_normals(n[..., 0], ny, n[..., 2])

	pure_interior = opaque & (~ndimage.binary_dilation(~seam, iterations=2))
	return np.where(
		opaque[..., None],
		np.where(pure_interior[..., None], flat_normal_field(*opaque.shape), n),
		flat_normal_field(*opaque.shape),
	)


def gen_cave_cutaway(patch: np.ndarray) -> np.ndarray:
	opaque = patch[..., 3] > 10
	lum = compute_luminance(patch[..., :3])
	seam = (~opaque) | (lum <= 10.5)
	h_stone = bevel_profile(ndimage.distance_transform_edt(~seam), radius=2.6)
	h_sil = bevel_profile(ndimage.distance_transform_edt(opaque), radius=3.5)
	l_norm = normalize_luminance(lum, opaque)
	l_cap = np.minimum(l_norm, 0.58) + 0.15 * np.maximum(0.0, l_norm - 0.58)
	height = ndimage.gaussian_filter(np.where(opaque, 0.55 * h_stone + 0.30 * h_sil + 0.15 * l_cap, 0.0), sigma=0.5)
	n = height_to_normal(height, strength=1.8)
	return np.where(opaque[..., None], n, flat_normal_field(*opaque.shape))


def gen_pillar(patch: np.ndarray) -> np.ndarray:
	opaque = patch[..., 3] > 10
	h, w = opaque.shape
	lum = compute_luminance(patch[..., :3])
	l_norm = normalize_luminance(lum, opaque)
	seam = (~opaque) | (lum <= 16.0)
	h_seg = bevel_profile(ndimage.distance_transform_edt(~seam), radius=2.2)
	l_cap = ndimage.gaussian_filter(np.minimum(l_norm, 0.65) + 0.15 * np.maximum(0.0, l_norm - 0.65), sigma=0.5)
	height_detail = ndimage.gaussian_filter(np.where(opaque, 0.60 * h_seg + 0.40 * l_cap, 0.0), sigma=0.45)
	n_detail = height_to_normal(height_detail, strength=2.4)

	n_cyl = flat_normal_field(h, w)
	for y in range(h):
		xs = np.where(opaque[y])[0]
		if len(xs) >= 6:
			x_min, x_max = float(xs[0]), float(xs[-1])
			width = max(x_max - x_min, 1.0)
			cx = 0.5 * (x_min + x_max)
			u = (xs.astype(np.float32) - cx) / (0.5 * width)
			nx = np.clip(u * 0.85, -0.85, 0.85)
			nz = np.sqrt(np.maximum(0.05, 1.0 - nx * nx))
			n_cyl[y, xs, 0] = nx
			n_cyl[y, xs, 1] = 0.0
			n_cyl[y, xs, 2] = nz

	n = whiteout_blend(n_cyl, n_detail)
	return np.where(opaque[..., None], n, flat_normal_field(h, w))


def gen_archway(patch: np.ndarray) -> np.ndarray:
	opaque = patch[..., 3] > 10
	lum = compute_luminance(patch[..., :3])
	l_norm = normalize_luminance(lum, opaque)
	seam = (~opaque) | (lum <= 15.0)
	h_stone = bevel_profile(ndimage.distance_transform_edt(~seam), radius=2.5)
	h_sil = bevel_profile(ndimage.distance_transform_edt(opaque), radius=3.5)
	l_cap = ndimage.gaussian_filter(np.minimum(l_norm, 0.62) + 0.15 * np.maximum(0.0, l_norm - 0.62), sigma=0.5)
	height = ndimage.gaussian_filter(np.where(opaque, 0.55 * h_stone + 0.25 * h_sil + 0.20 * l_cap, 0.0), sigma=0.45)
	n = height_to_normal(height, strength=3.0)
	dark_opening = opaque & (lum <= 10.0)
	return np.where(
		opaque[..., None] & (~dark_opening[..., None]),
		n,
		flat_normal_field(*opaque.shape),
	)


def gen_crates(patch: np.ndarray, seam_thresh: float = 24.0) -> np.ndarray:
	opaque = patch[..., 3] > 10
	lum = compute_luminance(patch[..., :3])
	l_norm = normalize_luminance(lum, opaque)
	seam = (~opaque) | (lum <= seam_thresh)
	h_plank = bevel_profile(ndimage.distance_transform_edt(~seam), radius=2.2)
	h_sil = bevel_profile(ndimage.distance_transform_edt(opaque), radius=3.0)
	l_cap = ndimage.gaussian_filter(np.minimum(l_norm, 0.65) + 0.15 * np.maximum(0.0, l_norm - 0.65), sigma=0.5)
	height = ndimage.gaussian_filter(np.where(opaque, 0.55 * h_plank + 0.25 * h_sil + 0.20 * l_cap, 0.0), sigma=0.45)
	n = height_to_normal(height, strength=2.8)
	return np.where(opaque[..., None], n, flat_normal_field(*opaque.shape))


def gen_pots(patch: np.ndarray) -> np.ndarray:
	opaque = patch[..., 3] > 10
	h, w = opaque.shape
	lum = compute_luminance(patch[..., :3])
	l_norm = normalize_luminance(lum, opaque)
	l_cap = ndimage.gaussian_filter(np.minimum(l_norm, 0.70), sigma=0.45)
	n_detail = height_to_normal(np.where(opaque, l_cap, 0.0), strength=1.8)

	labeled, num_features = ndimage.label(opaque)
	n_macro = flat_normal_field(h, w)
	for comp_id in range(1, num_features + 1):
		comp = labeled == comp_id
		dist = ndimage.distance_transform_edt(comp).astype(np.float32)
		max_d = max(float(dist.max()), 1.0)
		dome = ndimage.gaussian_filter(dist / max_d, sigma=2.0)
		n_comp = height_to_normal(dome, strength=2.2)
		n_macro = np.where(comp[..., None], n_comp, n_macro)

	n = whiteout_blend(n_macro, n_detail)
	return np.where(opaque[..., None], n, flat_normal_field(h, w))


def gen_banners(patch: np.ndarray) -> np.ndarray:
	opaque = patch[..., 3] > 10
	lum = compute_luminance(patch[..., :3])
	l_norm = normalize_luminance(lum, opaque)
	folds = ndimage.gaussian_filter(np.where(opaque, l_norm, 0.0), sigma=1.0)
	h_sil = bevel_profile(ndimage.distance_transform_edt(opaque), radius=2.5)
	height = np.where(opaque, 0.65 * folds + 0.35 * h_sil, 0.0)
	n = height_to_normal(height, strength=2.0)
	return np.where(opaque[..., None], n, flat_normal_field(*opaque.shape))


def gen_metal(patch: np.ndarray, bevel_radius: float = 2.0) -> np.ndarray:
	opaque = patch[..., 3] > 10
	lum = normalize_luminance(compute_luminance(patch[..., :3]), opaque)
	rim = bevel_profile(ndimage.distance_transform_edt(opaque), radius=bevel_radius)
	height = np.where(opaque, 0.8 * rim + 0.2 * lum, 0.0)
	normals = height_to_normal(ndimage.gaussian_filter(height, sigma=0.5), strength=2.6)
	return np.where(opaque[..., None], normals, flat_normal_field(*opaque.shape))


def place_region(normals: np.ndarray, covered: np.ndarray, img: np.ndarray, r0: int, r1: int, c0: int, c1: int, fn, *args) -> None:
	y0, y1 = r0 * TILE_SIZE, r1 * TILE_SIZE
	x0, x1 = c0 * TILE_SIZE, c1 * TILE_SIZE
	patch = img[y0:y1, x0:x1]
	normals[y0:y1, x0:x1] = fn(patch, *args)
	covered[y0:y1, x0:x1] = True


def place_padded_region(normals: np.ndarray, covered: np.ndarray, img: np.ndarray, r0: int, r1: int, c0: int, c1: int, fn, *args, pad: int = 8) -> None:
	# Pad outer connected edges of inner-corner 2x2 autotiles so empty atlas neighbors
	# do not create false outer-silhouette bevels along seamless wall seams.
	y0, y1 = r0 * TILE_SIZE, r1 * TILE_SIZE
	x0, x1 = c0 * TILE_SIZE, c1 * TILE_SIZE
	patch = img[y0:y1, x0:x1]
	padded = np.pad(patch, ((pad, pad), (pad, pad), (0, 0)), mode="edge")
	n_padded = fn(padded, *args)
	normals[y0:y1, x0:x1] = n_padded[pad:-pad, pad:-pad]
	covered[y0:y1, x0:x1] = True


def encode_normal_map(normals: np.ndarray, opaque: np.ndarray) -> np.ndarray:
	# Dilate 1px outward onto transparent border pixels to prevent mip/edge seams.
	dilated = normals.copy()
	flat = flat_normal_field(*opaque.shape)
	border = ndimage.binary_dilation(opaque, iterations=1) & (~opaque)
	for dy, dx in [(-1, 0), (1, 0), (0, -1), (0, 1)]:
		shifted_mask = np.zeros_like(opaque)
		shifted_norm = flat.copy()
		y_src = slice(max(0, -dy), opaque.shape[0] - max(0, dy))
		y_dst = slice(max(0, dy), opaque.shape[0] - max(0, -dy))
		x_src = slice(max(0, -dx), opaque.shape[1] - max(0, dx))
		x_dst = slice(max(0, dx), opaque.shape[1] - max(0, -dx))
		shifted_mask[y_dst, x_dst] = opaque[y_src, x_src]
		shifted_norm[y_dst, x_dst] = normals[y_src, x_src]
		fill = border & shifted_mask
		dilated = np.where(fill[..., None], shifted_norm, dilated)

	valid = opaque | border
	final_n = np.where(valid[..., None], dilated, flat)
	rgb = np.clip(np.round((final_n * 0.5 + 0.5) * 255.0), 0, 255).astype(np.uint8)
	alpha = np.full(opaque.shape + (1,), 255, dtype=np.uint8)
	return np.concatenate([rgb, alpha], axis=-1)


def add_micro_relief(n_macro: np.ndarray, patch: np.ndarray, strength: float = 1.35) -> np.ndarray:
	"""Blend crisp 1x1 high-pass luminance micro-relief into macro normals."""
	opaque = patch[..., 3] > 10
	lum = compute_luminance(patch[..., :3])
	l_norm = normalize_luminance(lum, opaque)
	# High-pass isolates 1x1 chiseled edges, wood grain, and stone speckles without shifting macro slope.
	l_low = ndimage.gaussian_filter(np.where(opaque, l_norm, 0.0), sigma=1.35)
	l_hi = np.where(opaque, l_norm - l_low, 0.0)
	l_hi = ndimage.gaussian_filter(l_hi, sigma=0.22)
	n_micro = height_to_normal(l_hi, strength=strength)
	n_out = whiteout_blend(n_macro, n_micro)
	return np.where(opaque[..., None], n_out, flat_normal_field(*opaque.shape))


def gen_brick_wall_hd(patch: np.ndarray, mortar_thresh: float, strength: float = 3.5) -> np.ndarray:
	opaque = patch[..., 3] > 10
	lum = compute_luminance(patch[..., :3])
	l_norm = normalize_luminance(lum, opaque)

	mortar = (~opaque) | (lum <= mortar_thresh)
	h_brick = bevel_profile(ndimage.distance_transform_edt(~mortar), radius=2.4)
	h_sil = bevel_profile(ndimage.distance_transform_edt(opaque), radius=2.8)

	l_cap = np.minimum(l_norm, 0.56) + 0.14 * np.maximum(0.0, l_norm - 0.56)
	l_cap = ndimage.gaussian_filter(l_cap, sigma=0.32)

	height = 0.62 * h_brick + 0.20 * h_sil + 0.18 * l_cap
	height = np.where(opaque, height, 0.0)
	height = ndimage.gaussian_filter(height, sigma=0.30)

	n = height_to_normal(height, strength=strength)
	top_lip = opaque & (l_norm > 0.70)
	ny = np.where(top_lip, n[..., 1] + 0.20, n[..., 1])
	n = normalize_normals(n[..., 0], ny, n[..., 2])
	return add_micro_relief(n, patch, strength=1.45)


def gen_crates_hd(patch: np.ndarray, seam_thresh: float = 50.0) -> np.ndarray:
	opaque = patch[..., 3] > 10
	lum = compute_luminance(patch[..., :3])
	l_norm = normalize_luminance(lum, opaque)
	seam = (~opaque) | (lum <= seam_thresh)
	h_plank = bevel_profile(ndimage.distance_transform_edt(~seam), radius=1.9)
	h_sil = bevel_profile(ndimage.distance_transform_edt(opaque), radius=2.4)
	l_cap = ndimage.gaussian_filter(np.minimum(l_norm, 0.68) + 0.15 * np.maximum(0.0, l_norm - 0.68), sigma=0.32)
	height = ndimage.gaussian_filter(np.where(opaque, 0.52 * h_plank + 0.25 * h_sil + 0.23 * l_cap, 0.0), sigma=0.28)
	n = height_to_normal(height, strength=2.9)
	return add_micro_relief(n, patch, strength=1.35)


def gen_metal_hd(patch: np.ndarray, bevel_radius: float = 1.7) -> np.ndarray:
	opaque = patch[..., 3] > 10
	lum = normalize_luminance(compute_luminance(patch[..., :3]), opaque)
	rim = bevel_profile(ndimage.distance_transform_edt(opaque), radius=bevel_radius)
	height = np.where(opaque, 0.72 * rim + 0.28 * lum, 0.0)
	normals = height_to_normal(ndimage.gaussian_filter(height, sigma=0.30), strength=2.7)
	return add_micro_relief(normals, patch, strength=1.25)


def gen_pots_hd(patch: np.ndarray) -> np.ndarray:
	return add_micro_relief(gen_pots(patch), patch, strength=1.10)


def generate_resized_atlas(root: Path) -> None:
	assets = root / "assets"
	diffuse_path = assets / "dungeon-tileset-32px.png"
	normal_path = assets / "dungeon-tileset-32px-normal.png"
	with Image.open(assets / "dungeon-tileset.png") as source:
		assert source.width % 16 == 0 and source.height % 16 == 0
		src_rgba = np.array(source.convert("RGBA"))
	img = upscale_dungeon_tileset_hd(src_rgba)
	diffuse = Image.fromarray(img, mode="RGBA")
	opaque = img[..., 3] > 10
	normals = flat_normal_field(*opaque.shape)
	covered = np.zeros_like(opaque)
	columns = diffuse.width // TILE_SIZE

	# Keep adjacent tiles together so brickwork, ladders and doors share continuous 1x1 relief.
	place_region(normals, covered, img, 0, 8, 0, columns, gen_brick_wall_hd, 26.0)
	# Seamless background wall blocks: pad edges so atlas borders don't create false silhouette bevels.
	place_padded_region(normals, covered, img, 1, 4, 8, 14, gen_brick_wall_hd, 26.0)
	place_padded_region(normals, covered, img, 4, 8, 8, 13, gen_brick_wall_hd, 26.0)
	place_padded_region(normals, covered, img, 6, 8, 6, 8, gen_brick_wall_hd, 26.0)
	place_region(normals, covered, img, 8, 12, 0, columns, gen_crates_hd, 50.0)
	place_region(normals, covered, img, 9, 10, 11, 12, gen_metal_hd)  # Key
	place_region(normals, covered, img, 12, 16, 0, columns, gen_metal_hd)
	place_region(normals, covered, img, 12, 13, 10, 11, gen_crates_hd, 50.0)  # Barrel
	place_region(normals, covered, img, 12, 13, 11, 13, gen_pots_hd)
	place_region(normals, covered, img, 15, 16, 7, 13, gen_metal_hd, 3.0)  # Saw blades

	# The lamp's bright center has no stone relief.
	lamp = img[32:96, 320:384]
	lamp_normals = normals[32:96, 320:384]
	lamp_normals[compute_luminance(lamp[..., :3]) > 180] = (0.0, 0.0, 1.0)

	assert not np.any(opaque & (~covered)), "The atlas contains opaque pixels outside the normal map regions."
	diffuse.save(diffuse_path)
	Image.fromarray(encode_normal_map(normals, opaque)).save(normal_path)
	print(f"Saved {diffuse_path.name} and {normal_path.name} ({diffuse.width}x{diffuse.height})")


def generate_reference_atlas(root: Path) -> None:
	src_path = root / "assets" / "dungeon_32px.png"
	dst_path = root / "assets" / "dungeon_32px_normal.png"

	img = np.array(Image.open(src_path).convert("RGBA"))
	h, w, _ = img.shape
	opaque = img[..., 3] > 10
	normals = flat_normal_field(h, w)
	covered = np.zeros((h, w), dtype=bool)

	# 1. Solid blocks, inner corners, thin platform, slopes/ramps, top rubble, grass, small arch.
	place_region(normals, covered, img, 0, 5, 0, 20, gen_stone_blocks, 11.5, 3.6)
	place_padded_region(normals, covered, img, 1, 3, 4, 6, gen_stone_blocks, 11.5, 3.6)
	# 2. Dark cave cutaway (overlaps r=4, c=15..16 cleanly).
	place_region(normals, covered, img, 4, 8, 15, 17, gen_cave_cutaway)
	# 3. Dark background brick wall + inner-corner 2x2 (4..5, 7..8).
	place_region(normals, covered, img, 5, 9, 0, 6, gen_brick_wall, 4.2, 3.4)
	place_padded_region(normals, covered, img, 7, 9, 4, 6, gen_brick_wall, 4.2, 3.4)
	# 4. Mid background brick wall + inner-corner 2x2 (4..5, 12..13) & vertical side brick strips.
	place_region(normals, covered, img, 10, 14, 0, 6, gen_brick_wall, 15.6, 3.4)
	place_padded_region(normals, covered, img, 12, 14, 4, 6, gen_brick_wall, 15.6, 3.4)
	place_region(normals, covered, img, 14, 18, 1, 3, gen_brick_wall, 15.6, 3.4)
	# 5. Cylindrical pillars (each column independent).
	for col in [7, 9, 11, 13]:
		place_region(normals, covered, img, 5, 11, col, col + 1, gen_pillar)
	# 6. Arched doorways (open stone archway & wooden door archway).
	place_region(normals, covered, img, 11, 15, 6, 8, gen_archway)
	place_region(normals, covered, img, 11, 15, 8, 10, gen_archway)
	# 7. Wooden crates.
	place_region(normals, covered, img, 13, 15, 10, 13, gen_crates)
	# 8. Vase & round pots.
	place_region(normals, covered, img, 13, 15, 13, 16, gen_pots)
	# 9. Hanging banners.
	place_region(normals, covered, img, 15, 17, 4, 10, gen_banners)

	uncovered = opaque & (~covered)
	assert not np.any(uncovered), f"Uncovered opaque pixels: {np.sum(uncovered)}"

	out_rgba = encode_normal_map(normals, opaque)
	Image.fromarray(out_rgba, mode="RGBA").save(dst_path)

	# Diagnostics and polarity verification.
	print(f"Saved {dst_path} ({w}x{h}, min B={out_rgba[..., 2].min()})")

	def tile_slice(cx: int, cy: int) -> np.ndarray:
		return out_rgba[cy * TILE_SIZE:(cy + 1) * TILE_SIZE, cx * TILE_SIZE:(cx + 1) * TILE_SIZE]

	def tile_opaque(cx: int, cy: int) -> np.ndarray:
		return opaque[cy * TILE_SIZE:(cy + 1) * TILE_SIZE, cx * TILE_SIZE:(cx + 1) * TILE_SIZE]

	for label, cx, cy in [("Solid (1,0)", 1, 0), ("MidBG (1,11)", 1, 11), ("DarkBG (1,6)", 1, 6), ("Pillar (7,6)", 7, 6)]:
		ts = tile_slice(cx, cy)[tile_opaque(cx, cy)]
		print(f"  {label:12s} std RGB=({ts[:,0].std():.1f}, {ts[:,1].std():.1f}, {ts[:,2].std():.1f})")

	top_cap = tile_slice(1, 0)[7:11, :]
	bot_ceil = tile_slice(1, 3)[12:16, :]
	left_wall = tile_slice(0, 1)[:, 9:13]
	right_wall = tile_slice(3, 1)[:, 19:23]
	pillar_left = tile_slice(7, 6)[:, 8:14]
	pillar_right = tile_slice(7, 6)[:, 18:24]

	print(f"  Polarity top_cap G={top_cap[..., 1].mean():.1f} (expect > 135)")
	print(f"  Polarity bot_ceil G={bot_ceil[..., 1].mean():.1f} (expect < 120)")
	print(f"  Polarity left_wall R={left_wall[..., 0].mean():.1f} (expect < 115)")
	print(f"  Polarity right_wall R={right_wall[..., 0].mean():.1f} (expect > 140)")
	print(f"  Polarity pillar R left={pillar_left[..., 0].mean():.1f} (<110) right={pillar_right[..., 0].mean():.1f} (>145)")


def main() -> None:
	parser = argparse.ArgumentParser(description=__doc__)
	parser.add_argument("--atlas", choices=("dungeon_32px", "dungeon-tileset"), default="dungeon_32px")
	args = parser.parse_args()
	root = Path(__file__).resolve().parent.parent
	if args.atlas == "dungeon-tileset":
		generate_resized_atlas(root)
	else:
		generate_reference_atlas(root)


if __name__ == "__main__":
	main()
