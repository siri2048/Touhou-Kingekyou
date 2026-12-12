"""Algorithmic 2x2 -> 1x1 HD pixel-art upscaler for dungeon-tileset.png.

Transforms the 16px-per-tile source sheet (240x288) into a crisp 32px-per-tile
1x1 pixel-art sheet (480x576) while strictly preserving every tile's position,
dimensions, tileability, and binary alpha silhouettes.
"""

from __future__ import annotations

import numpy as np


SRC_TILE_SIZE = 16
DST_TILE_SIZE = 32


def _rgb_to_yuv(rgb: np.ndarray) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
	r = rgb[..., 0].astype(np.float32)
	g = rgb[..., 1].astype(np.float32)
	b = rgb[..., 2].astype(np.float32)
	y = 0.299 * r + 0.587 * g + 0.114 * b
	u = -0.169 * r - 0.331 * g + 0.500 * b
	v = 0.500 * r - 0.419 * g - 0.081 * b
	return y, u, v


def _color_dist(a: np.ndarray, b: np.ndarray) -> np.ndarray:
	"""Perceptual xBR YUV distance with strong alpha-boundary separation."""
	ya, ua, va = _rgb_to_yuv(a)
	yb, ub, vb = _rgb_to_yuv(b)
	d = 48.0 * np.abs(ya - yb) + 7.0 * np.abs(ua - ub) + 6.0 * np.abs(va - vb)
	oa = a[..., 3] > 127
	ob = b[..., 3] > 127
	d = np.where(oa != ob, d + 6000.0, d)
	return d.astype(np.float32)


def _hash2d(y: np.ndarray, x: np.ndarray, seed: int = 0) -> np.ndarray:
	"""Deterministic integer hash returning floats in [-1.0, 1.0]."""
	h = (
		x.astype(np.uint32) * np.uint32(374761393)
		+ y.astype(np.uint32) * np.uint32(668265263)
		+ np.uint32((seed * 1442695041) & 0xFFFFFFFF)
	)
	h = (h ^ (h >> np.uint32(13))) * np.uint32(1274126177)
	h = h ^ (h >> np.uint32(16))
	return (h.astype(np.float32) / 2147483648.0) - 1.0


def _xbr2x_corner(
	nb: dict[str, np.ndarray],
	e0: np.ndarray,
	e1: np.ndarray,
	e2: np.ndarray,
	e3: np.ndarray,
) -> tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray]:
	"""Apply one oriented xBR2x corner pass targeting subpixel e3 (bottom-right).

	Neighborhood layout (relative to center E):
	    A1 B1 C1
	 A0  A  B  C C4
	 D0  D  E  F F4
	 G0  G  H  I I4
	    G5 H5 I5
	"""
	B, D, E, F, H = nb["B"], nb["D"], nb["E"], nb["F"], nb["H"]
	C, G, I = nb["C"], nb["G"], nb["I"]
	F4, H5, I4, I5 = nb["F4"], nb["H5"], nb["I4"], nb["I5"]

	d_ef = _color_dist(E, F)
	d_eh = _color_dist(E, H)
	d_fh = _color_dist(F, H)
	d_ec = _color_dist(E, C)
	d_eg = _color_dist(E, G)
	d_ei = _color_dist(E, I)

	# Standard xBR edge weights: e-diagonal (C-E-G vs F-H) vs i-diagonal (B-F-I4 / D-H-I5 / E-I).
	w_e = d_ec + d_eg + _color_dist(I, H5) + _color_dist(I, F4) + 4.0 * d_fh
	w_i = _color_dist(H, D) + _color_dist(H, I5) + _color_dist(F, I4) + _color_dist(F, B) + 4.0 * d_ei

	edr = (w_e < w_i) & (d_ef > 120.0) & (d_eh > 120.0)

	# Slope conditions for 2:1 shallow/steep diagonals (e2 = left of e3, e1 = above e3).
	fg = _color_dist(F, G)
	hc = _color_dist(H, C)
	edr_left = (2.0 * fg <= hc) & (d_eg > 120.0) & (d_eh > 120.0)
	edr_up = (2.0 * hc <= fg) & (d_ec > 120.0) & (d_ef > 120.0)

	oe = E[..., 3] > 127
	of = F[..., 3] > 127
	oh = H[..., 3] > 127
	ob = B[..., 3] > 127
	od = D[..., 3] > 127
	oc = C[..., 3] > 127
	og = G[..., 3] > 127

	out_e1 = e1.copy()
	out_e2 = e2.copy()
	out_e3 = e3.copy()

	# Case 1: Interior opaque-to-opaque corner (E, F, H all opaque).
	both_opaque = oe & of & oh
	# Only smooth when F and H belong to a coherent edge across the corner (prevents smearing 1px details like locks/keys).
	fh_coherent = d_fh <= np.minimum(d_ef, d_eh) * 0.85
	interior_edr = edr & both_opaque & fh_coherent

	# Pick closer of F or H for crisp pixel-art anti-aliasing.
	pick_f = d_ef <= d_eh
	px = np.where(pick_f[..., None], F, H).astype(np.float32)
	ef_f = E.astype(np.float32)

	# Strong blend on primary corner sub-pixel e3; gentler blend on 2:1 slope neighbors.
	blend_primary = np.clip(np.round(0.75 * px + 0.25 * ef_f), 0, 255).astype(np.uint8)
	blend_primary[..., 3] = 255
	out_e3 = np.where(interior_edr[..., None], blend_primary, out_e3)

	blend_slope = np.clip(np.round(0.40 * px + 0.60 * ef_f), 0, 255).astype(np.uint8)
	blend_slope[..., 3] = 255
	# Only extend 2:1 slope when the edge is part of a larger continuous diagonal (not a 1px detail).
	slope_left_mask = interior_edr & edr_left & (~edr_up) & (d_fh < 600.0)
	slope_up_mask = interior_edr & edr_up & (~edr_left) & (d_fh < 600.0)
	out_e2 = np.where(slope_left_mask[..., None], blend_slope, out_e2)
	out_e1 = np.where(slope_up_mask[..., None], blend_slope, out_e1)

	# Case 2: Convex outer silhouette corner (E opaque, F and H transparent).
	# Require at least one diagonal neighbor (C or G) to be opaque so true 90-degree
	# rectangular corners (like tileable wall blocks) are NEVER clipped, while curved
	# or diagonal silhouettes (circles, arches, saw blades, pots, slopes) are smoothly rounded!
	convex_trim = edr & oe & (~of) & (~oh) & ob & od & (oc | og)
	zero_px = np.zeros_like(out_e3)
	out_e3 = np.where(convex_trim[..., None], zero_px, out_e3)

	# Case 3: Concave outer silhouette corner (E transparent, F and H opaque and similar).
	# Require B and D to be transparent so 1px holes (key bow, chain links, fence gaps) stay open!
	concave_fill = edr & (~oe) & of & oh & (~ob) & (~od) & (d_fh < 1400.0)
	fill_px = np.clip(np.round(0.5 * F.astype(np.float32) + 0.5 * H.astype(np.float32)), 0, 255).astype(np.uint8)
	fill_px[..., 3] = 255
	out_e3 = np.where(concave_fill[..., None], fill_px, out_e3)

	return e0, out_e1, out_e2, out_e3


def _build_neighborhood(src: np.ndarray) -> dict[str, np.ndarray]:
	"""Extract 5x5 shifted views of src with transparent border padding."""
	h, w, _ = src.shape
	pad = np.zeros((h + 4, w + 4, 4), dtype=src.dtype)
	pad[2 : h + 2, 2 : w + 2] = src

	def s(dy: int, dx: int) -> np.ndarray:
		return pad[2 + dy : h + 2 + dy, 2 + dx : w + 2 + dx]

	return {
		"A1": s(-2, -1), "B1": s(-2, 0), "C1": s(-2, 1),
		"A0": s(-1, -2), "A": s(-1, -1), "B": s(-1, 0), "C": s(-1, 1), "C4": s(-1, 2),
		"D0": s(0, -2), "D": s(0, -1), "E": s(0, 0), "F": s(0, 1), "F4": s(0, 2),
		"G0": s(1, -2), "G": s(1, -1), "H": s(1, 0), "I": s(1, 1), "I4": s(1, 2),
		"G5": s(2, -1), "H5": s(2, 0), "I5": s(2, 1),
	}


def _rot90_nb(nb: dict[str, np.ndarray]) -> dict[str, np.ndarray]:
	"""Rotate the 5x5 neighborhood 90 degrees clockwise so each corner reuses _xbr2x_corner."""
	# Mapping (dy, dx) -> (-dx, dy) in coordinate names:
	return {
		"A1": nb["G0"], "B1": nb["D0"], "C1": nb["A0"],
		"A0": nb["G5"], "A": nb["G"], "B": nb["D"], "C": nb["A"], "C4": nb["A1"],
		"D0": nb["H5"], "D": nb["H"], "E": nb["E"], "F": nb["B"], "F4": nb["B1"],
		"G0": nb["I5"], "G": nb["I"], "H": nb["F"], "I": nb["C"], "I4": nb["C1"],
		"G5": nb["I4"], "H5": nb["F4"], "I5": nb["C4"],
	}


def xbr2x_rgba(src: np.ndarray) -> np.ndarray:
	"""Edge-directed 2x pixel-art upscale preserving tile boundaries."""
	h, w, _ = src.shape
	e0 = src.copy()
	e1 = src.copy()
	e2 = src.copy()
	e3 = src.copy()

	nb = _build_neighborhood(src)

	# Pass 0: bottom-right (e3)
	e0, e1, e2, e3 = _xbr2x_corner(nb, e0, e1, e2, e3)
	# Pass 1: rotate 90° CW -> targets bottom-left (e2)
	nb1 = _rot90_nb(nb)
	e1, e3, e0, e2 = _xbr2x_corner(nb1, e1, e3, e0, e2)
	# Pass 2: rotate 180° -> targets top-left (e0)
	nb2 = _rot90_nb(nb1)
	e3, e2, e1, e0 = _xbr2x_corner(nb2, e3, e2, e1, e0)
	# Pass 3: rotate 270° CW -> targets top-right (e1)
	nb3 = _rot90_nb(nb2)
	e2, e0, e3, e1 = _xbr2x_corner(nb3, e2, e0, e3, e1)

	out = np.zeros((h * 2, w * 2, 4), dtype=np.uint8)
	out[0::2, 0::2] = e0
	out[0::2, 1::2] = e1
	out[1::2, 0::2] = e2
	out[1::2, 1::2] = e3

	# Strict tile-cell protection: never allow concave fills to leak into originally empty tiles.
	rows = h // SRC_TILE_SIZE
	cols = w // SRC_TILE_SIZE
	for r in range(rows):
		for c in range(cols):
			src_tile = src[r * SRC_TILE_SIZE : (r + 1) * SRC_TILE_SIZE, c * SRC_TILE_SIZE : (c + 1) * SRC_TILE_SIZE]
			if not np.any(src_tile[..., 3] > 127):
				out[r * DST_TILE_SIZE : (r + 1) * DST_TILE_SIZE, c * DST_TILE_SIZE : (c + 1) * DST_TILE_SIZE] = 0

	return out


def _apply_lum_delta(rgb: np.ndarray, delta: np.ndarray, mask: np.ndarray) -> np.ndarray:
	"""Shift pixel brightness along its own hue without desaturating or clipping wildly."""
	f = rgb.astype(np.float32)
	# Preserve hue by blending proportional scaling with additive offset for dark colors.
	lum = 0.299 * f[..., 0] + 0.587 * f[..., 1] + 0.114 * f[..., 2]
	scale = np.clip((lum + delta) / np.maximum(lum, 18.0), 0.72, 1.32)
	scaled = f * scale[..., None]
	additive = f + delta[..., None]
	# Dark pixels (<35 lum) use more additive to avoid zero-scaling; brighter pixels preserve chroma via scale.
	w_scale = np.clip((lum - 18.0) / 40.0, 0.0, 1.0)[..., None]
	shifted = w_scale * scaled + (1.0 - w_scale) * additive
	out = np.where(mask[..., None], np.clip(np.round(shifted), 0, 255), f)
	return out.astype(np.uint8)


def refine_1x1_details(img: np.ndarray) -> np.ndarray:
	"""Add crisp, tile-seamless 1x1 pixel-art bevels and material micro-texture."""
	out = img.copy()
	h, w, _ = out.shape
	opaque = out[..., 3] > 127
	rgb = out[..., :3]
	lum = 0.299 * rgb[..., 0] + 0.587 * rgb[..., 1] + 0.114 * rgb[..., 2]

	# Compute 1-pixel neighbor luminance for crisp 1px edge beveling (top-left light convention).
	lum_pad = np.pad(lum, ((1, 1), (1, 1)), mode="edge")
	op_pad = np.pad(opaque, ((1, 1), (1, 1)), mode="constant", constant_values=False)

	lum_up = lum_pad[:-2, 1:-1]
	lum_dn = lum_pad[2:, 1:-1]
	lum_lt = lum_pad[1:-1, :-2]
	lum_rt = lum_pad[1:-1, 2:]

	op_up = op_pad[:-2, 1:-1]
	op_dn = op_pad[2:, 1:-1]
	op_lt = op_pad[1:-1, :-2]
	op_rt = op_pad[1:-1, 2:]

	# 1px bevel highlight/shadow at internal mortar/outline transitions (gentler on outer silhouettes
	# so curved outer edges like saw blades and pots stay silky-smooth).
	top_int = opaque & op_up & (lum - lum_up > 13.0)
	bot_int = opaque & op_dn & (lum - lum_dn > 13.0)
	left_int = opaque & op_lt & (lum - lum_lt > 13.0)
	right_int = opaque & op_rt & (lum - lum_rt > 13.0)

	top_sil = opaque & (~op_up) & op_dn & op_lt & op_rt
	bot_sil = opaque & (~op_dn) & op_up & op_lt & op_rt

	bevel_delta = np.zeros((h, w), dtype=np.float32)
	bevel_delta += np.where(top_int, 7.0, 0.0)
	bevel_delta += np.where(bot_int & (~top_int), -5.5, 0.0)
	bevel_delta += np.where(left_int, 3.2, 0.0)
	bevel_delta += np.where(right_int & (~left_int), -3.2, 0.0)
	bevel_delta += np.where(top_sil, 4.0, 0.0)
	bevel_delta += np.where(bot_sil & (~top_sil), -3.5, 0.0)

	# Tile-periodic coordinates (0..31) ensure repeating tiles have zero seams at 32px borders!
	yy, xx = np.mgrid[0:h, 0:w]
	ty = yy % DST_TILE_SIZE
	tx = xx % DST_TILE_SIZE

	n_fine = _hash2d(ty, tx, seed=11)
	n_fine2 = _hash2d(ty, tx, seed=37)
	# Directional grain hashes (stretched along X or Y).
	n_hgrain = 0.65 * _hash2d(ty, tx // 3, seed=71) + 0.35 * n_fine
	n_vgrain = 0.65 * _hash2d(ty // 3, tx, seed=97) + 0.35 * n_fine

	# Region masks matching dungeon-tileset-32px.png (15x18 grid of 32x32 tiles).
	def region(r0: int, r1: int, c0: int, c1: int) -> np.ndarray:
		m = np.zeros((h, w), dtype=bool)
		m[r0 * DST_TILE_SIZE : r1 * DST_TILE_SIZE, c0 * DST_TILE_SIZE : c1 * DST_TILE_SIZE] = True
		return m

	m_stone = region(0, 8, 0, 15)
	m_lamp_glow = region(1, 3, 10, 12) & (lum > 180.0)
	m_grate_metal = region(3, 5, 10, 12) & (lum > 105.0)

	m_wood_h = (
		region(8, 12, 0, 4)     # wooden beams & endcaps
		| region(8, 11, 7, 10)  # horizontal beams & signposts
		| region(9, 11, 10, 11) # stone/wood crates
		| region(9, 10, 12, 14) # treasure chests
	)
	m_wood_v = (
		region(8, 12, 4, 6)     # ladder
		| region(11, 12, 7, 11) # fences
		| region(10, 12, 12, 14)# doors
		| region(12, 13, 10, 11)# barrel
	)
	m_pots = region(12, 13, 11, 13)
	m_cobweb = region(14, 15, 10, 14)
	m_bones = region(13, 14, 4, 7)
	m_metal = (
		region(9, 10, 11, 12)   # key
		| region(12, 16, 0, 10) # chains, cage, spikes, left saw
		| region(15, 16, 10, 13)# right saw
		| m_grate_metal
	) & (~m_bones)

	# Combine bevel + subtle material-specific 1x1 micro-texture.
	delta = np.zeros((h, w), dtype=np.float32)

	# Stone & brick: crisp 1px bevels + chiseled stone speckles (very subtle in dark mortar/interiors).
	stone_lit = m_stone & opaque & (~m_lamp_glow) & (~m_grate_metal) & (lum > 28.0)
	stone_dark = m_stone & opaque & (~m_lamp_glow) & (lum <= 28.0)
	stone_speckle = np.where(np.abs(n_fine) > 0.52, np.sign(n_fine) * 6.5, n_fine2 * 2.5)
	delta += np.where(stone_lit, bevel_delta * 0.95 + stone_speckle, 0.0)
	delta += np.where(stone_dark, bevel_delta * 0.25 + n_fine * 1.4, 0.0)

	# Horizontal wood grain.
	wood_h_mask = m_wood_h & opaque & (lum > 30.0)
	delta += np.where(wood_h_mask, bevel_delta * 0.85 + n_hgrain * 5.8, 0.0)

	# Vertical wood grain.
	wood_v_mask = m_wood_v & opaque & (lum > 30.0)
	delta += np.where(wood_v_mask, bevel_delta * 0.85 + n_vgrain * 5.8, 0.0)

	# Metal: crisp specular bevel + light brushed sheen.
	metal_mask = m_metal & opaque & (lum > 35.0)
	delta += np.where(metal_mask, bevel_delta * 1.05 + n_hgrain * 3.8, 0.0)

	# Pottery: smooth ceramic rim highlight + very subtle grain.
	pots_mask = m_pots & opaque & (lum > 30.0)
	delta += np.where(pots_mask, bevel_delta * 0.8 + n_fine * 2.8, 0.0)

	# Bones & skulls: subtle 1px edge highlight.
	bones_mask = m_bones & opaque & (lum > 40.0)
	delta += np.where(bones_mask, bevel_delta * 0.65 + n_fine * 2.2, 0.0)

	# Cobweb: preserve crisp clean strands with gentle highlight only.
	web_mask = m_cobweb & opaque
	delta += np.where(web_mask, bevel_delta * 0.35, 0.0)

	apply_mask = opaque & (~m_lamp_glow) & (np.abs(delta) > 0.1)
	out[..., :3] = _apply_lum_delta(rgb, delta, apply_mask)
	return out


def upscale_dungeon_tileset_hd(src_rgba: np.ndarray) -> np.ndarray:
	"""Convert 16px-tile RGBA sheet (240x288) into crisp 1x1 32px-tile RGBA sheet (480x576)."""
	assert src_rgba.ndim == 3 and src_rgba.shape[2] == 4
	assert src_rgba.shape[0] % SRC_TILE_SIZE == 0 and src_rgba.shape[1] % SRC_TILE_SIZE == 0
	upscaled = xbr2x_rgba(src_rgba)
	refined = refine_1x1_details(upscaled)
	return refined
