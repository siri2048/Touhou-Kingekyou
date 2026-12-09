extends SceneTree

# 根据 assets/dungeon-tileset.png 生成 assets/dungeon_tileset.tres。
# 每个包含不透明像素的 16 × 16 图集格都生成可绘制图块。
# 完全不透明的格子额外生成覆盖整格的碰撞多边形，放在物理层 0，对应世界碰撞层值 1。
# 部分透明的装饰、圆角、斜坡和链条图块不生成碰撞。
# 运行方式：godot --headless --path . --script res://tools/build_dungeon_tileset.gd

const ATLAS_PATH := "res://assets/dungeon-tileset.png"
const OUTPUT_PATH := "res://assets/dungeon_tileset.tres"
const TILE_SIZE := 16


func _initialize() -> void:
	var image := Image.load_from_file(ProjectSettings.globalize_path(ATLAS_PATH))
	image.convert(Image.FORMAT_RGBA8)
	var columns := image.get_width() / TILE_SIZE
	var rows := image.get_height() / TILE_SIZE

	var tile_set := TileSet.new()
	tile_set.tile_size = Vector2i(TILE_SIZE, TILE_SIZE)
	tile_set.add_physics_layer()
	tile_set.set_physics_layer_collision_layer(0, 1)
	tile_set.set_physics_layer_collision_mask(0, 0)

	var source := TileSetAtlasSource.new()
	source.texture = load(ATLAS_PATH)
	source.texture_region_size = Vector2i(TILE_SIZE, TILE_SIZE)
	tile_set.add_source(source, 0)

	var half := TILE_SIZE * 0.5
	var square := PackedVector2Array([
		Vector2(-half, -half), Vector2(half, -half),
		Vector2(half, half), Vector2(-half, half),
	])

	var created := 0
	var solid := 0
	var solid_cells: Array[String] = []
	for row in range(rows):
		for column in range(columns):
			var covered := 0
			for y in range(TILE_SIZE):
				for x in range(TILE_SIZE):
					if image.get_pixel(column * TILE_SIZE + x, row * TILE_SIZE + y).a > 0.01:
						covered += 1
			if covered == 0:
				continue
			var coords := Vector2i(column, row)
			source.create_tile(coords)
			created += 1
			if covered == TILE_SIZE * TILE_SIZE:
				var data := source.get_tile_data(coords, 0)
				data.add_collision_polygon(0)
				data.set_collision_polygon_points(0, 0, square)
				solid += 1
				solid_cells.append("(%d,%d)" % [column, row])

	var error := ResourceSaver.save(tile_set, OUTPUT_PATH)
	print("atlas %dx%d cells, %d tiles created, %d with collision" % [columns, rows, created, solid])
	print("solid cells: %s" % " ".join(solid_cells))
	print("save error code: %d -> %s" % [error, OUTPUT_PATH])
	quit(0 if error == OK else 1)
