"""Generate an OpenGL (+Y up) normal map for assets/torch.png (4x2 frames of 32x64)."""

from pathlib import Path
import numpy as np
from PIL import Image
from scipy import ndimage

from generate_dungeon_normal_map import (
	bevel_profile,
	compute_luminance,
	encode_normal_map,
	flat_normal_field,
	height_to_normal,
	normalize_luminance,
	normalize_normals,
	whiteout_blend,
)

FRAME_W = 32
FRAME_H = 64


def gen_torch_frame(frame: np.ndarray) -> np.ndarray:
	h, w, _ = frame.shape
	opaque = frame[..., 3] > 10
	r, g, b = frame[..., 0], frame[..., 1], frame[..., 2]
	ys = np.arange(h)[:, None]

	flame = opaque & (r > 175) & (r.astype(np.int16) - b.astype(np.int16) > 40) & (ys < 36)
	hardware = opaque & (~flame)

	lum = compute_luminance(frame[..., :3])
	l_hw = normalize_luminance(lum, hardware)
	h_bevel = bevel_profile(ndimage.distance_transform_edt(hardware), radius=2.0)
	h_detail = ndimage.gaussian_filter(
		np.where(hardware, 0.55 * h_bevel + 0.45 * l_hw, 0.0),
		sigma=0.45,
	)
	n_detail = height_to_normal(h_detail, strength=2.4)

	# Cylindrical curvature on the wooden shaft, iron ring, and brazier cup.
	n_cyl = flat_normal_field(h, w)
	for y in range(h):
		xs = np.where(hardware[y])[0]
		if len(xs) >= 2:
			x_min, x_max = float(xs[0]), float(xs[-1])
			width = max(x_max - x_min, 1.0)
			cx = 0.5 * (x_min + x_max)
			u = (xs.astype(np.float32) - cx) / (0.5 * width)
			nx = np.clip(u * 0.78, -0.78, 0.78)
			nz = np.sqrt(np.maximum(0.08, 1.0 - nx * nx))
			n_cyl[y, xs, 0] = nx
			n_cyl[y, xs, 1] = 0.0
			n_cyl[y, xs, 2] = nz

	n_hw = whiteout_blend(n_cyl, n_detail)
	# Upward-facing rim boost on brazier top & iron ring so the flame above catches them.
	top_rim = hardware & ((ys <= 36) | ((ys >= 44) & (ys <= 46)))
	above_hw = np.zeros_like(hardware)
	above_hw[1:, :] = ~hardware[:-1, :]
	rim_mask = top_rim & above_hw
	ny_hw = np.where(rim_mask, n_hw[..., 1] + 0.35, n_hw[..., 1])
	n_hw = normalize_normals(n_hw[..., 0], ny_hw, n_hw[..., 2])

	# Soft outward dome for flame pixels (keep nz high so flame never darkens).
	dist_flame = ndimage.distance_transform_edt(flame).astype(np.float32)
	max_d = max(float(dist_flame.max()), 1.0)
	flame_dome = ndimage.gaussian_filter(dist_flame / max_d, sigma=1.1)
	n_flame = height_to_normal(flame_dome, strength=0.9)

	normals = flat_normal_field(h, w)
	normals = np.where(hardware[..., None], n_hw, normals)
	normals = np.where(flame[..., None], n_flame, normals)
	return normals


def main() -> None:
	root = Path(__file__).resolve().parent.parent
	src_path = root / "assets" / "torch.png"
	dst_path = root / "assets" / "torch_normal.png"

	img = np.array(Image.open(src_path).convert("RGBA"))
	h, w, _ = img.shape
	opaque = img[..., 3] > 10
	normals = flat_normal_field(h, w)

	for row in range(h // FRAME_H):
		for col in range(w // FRAME_W):
			y0, y1 = row * FRAME_H, (row + 1) * FRAME_H
			x0, x1 = col * FRAME_W, (col + 1) * FRAME_W
			normals[y0:y1, x0:x1] = gen_torch_frame(img[y0:y1, x0:x1])

	out_rgba = encode_normal_map(normals, opaque)
	Image.fromarray(out_rgba, mode="RGBA").save(dst_path)
	print(f"Saved {dst_path} ({w}x{h}, min B={out_rgba[..., 2].min()})")


if __name__ == "__main__":
	main()
