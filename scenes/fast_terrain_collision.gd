class_name FastTerrainCollision
extends StaticBody3D

# Builds seamless 1:1 full-resolution HeightMapShape3D collision for Terrain3D regions
# using C++ Image.blit_rect() + PackedByteArray.to_float32_array() (~100ms total vs ~7.5s
# for Terrain3D's built-in FULL_GAME collision builder). Supports staged per-frame building
# during menu warmup as well as immediate synchronous completion.

var _terrain: Node = null
var _pending_locs: Array = []
var _raw_maps: Dictionary = {}
var _region_size: int = 1024
var _vertex_spacing: float = 1.0
var _initialized: bool = false
var _built_count: int = 0

func setup(terrain: Node) -> void:
	name = "FastTerrainCollision"
	_terrain = terrain
	if _terrain == null or _terrain.data == null:
		return
	collision_layer = _terrain.collision_layer
	collision_mask = _terrain.collision_mask
	_region_size = _terrain.region_size
	_vertex_spacing = _terrain.vertex_spacing
	_pending_locs = _terrain.data.get_region_locations().duplicate()
	_raw_maps.clear()
	for loc in _pending_locs:
		var reg = _terrain.data.get_region(loc)
		if reg != null:
			var hm: Image = reg.get_map(0) # Terrain3DRegion.TYPE_HEIGHT = 0
			if hm != null:
				_raw_maps[loc] = hm
	_initialized = true
	_built_count = 0

func is_build_complete() -> bool:
	return _initialized and _pending_locs.is_empty()

func build_step(max_regions: int = 2) -> bool:
	if not _initialized:
		return true
	var built_this_step := 0
	while not _pending_locs.is_empty() and built_this_step < max_regions:
		var loc: Vector2i = _pending_locs.pop_front()
		_build_region_shape(loc)
		built_this_step += 1
		_built_count += 1
	if _pending_locs.is_empty():
		_raw_maps.clear()
		return true
	return false

func finish_build() -> void:
	if not _initialized:
		return
	while not _pending_locs.is_empty():
		var loc: Vector2i = _pending_locs.pop_front()
		_build_region_shape(loc)
		_built_count += 1
	_raw_maps.clear()

func _build_region_shape(loc: Vector2i) -> void:
	if _terrain == null or _terrain.data == null:
		return
	var reg = _terrain.data.get_region(loc)
	if reg == null:
		return

	var world_size: float = float(_region_size) * _vertex_spacing
	var hr: Vector2 = reg.get_height_range()

	# Completely flat regions need only a single lightweight BoxShape3D.
	if absf(hr.y - hr.x) < 0.0001:
		var box := BoxShape3D.new()
		box.size = Vector3(world_size, 2.0, world_size)
		var flat_col := CollisionShape3D.new()
		flat_col.shape = box
		flat_col.position = Vector3(
			loc.x * world_size + world_size * 0.5,
			hr.x - 1.0,
			loc.y * world_size + world_size * 0.5
		)
		add_child(flat_col)
		return

	var src: Image = _raw_maps.get(loc, null)
	if src == null:
		return

	var w: int = _region_size + 1
	var padded := Image.create_empty(w, w, false, Image.FORMAT_RF)
	padded.blit_rect(src, Rect2i(0, 0, _region_size, _region_size), Vector2i(0, 0))

	# Stitch 1-vertex borders from +X, +Z, and (+X,+Z) neighbors so region seams are watertight.
	var right_hm: Image = _raw_maps.get(loc + Vector2i(1, 0), null)
	if right_hm != null:
		padded.blit_rect(right_hm, Rect2i(0, 0, 1, _region_size), Vector2i(_region_size, 0))
	else:
		padded.blit_rect(src, Rect2i(_region_size - 1, 0, 1, _region_size), Vector2i(_region_size, 0))

	var down_hm: Image = _raw_maps.get(loc + Vector2i(0, 1), null)
	if down_hm != null:
		padded.blit_rect(down_hm, Rect2i(0, 0, _region_size, 1), Vector2i(0, _region_size))
	else:
		padded.blit_rect(src, Rect2i(0, _region_size - 1, _region_size, 1), Vector2i(0, _region_size))

	var corner_hm: Image = _raw_maps.get(loc + Vector2i(1, 1), null)
	if corner_hm != null:
		padded.blit_rect(corner_hm, Rect2i(0, 0, 1, 1), Vector2i(_region_size, _region_size))
	elif right_hm != null:
		padded.blit_rect(right_hm, Rect2i(0, _region_size - 1, 1, 1), Vector2i(_region_size, _region_size))
	elif down_hm != null:
		padded.blit_rect(down_hm, Rect2i(_region_size - 1, 0, 1, 1), Vector2i(_region_size, _region_size))
	else:
		padded.blit_rect(src, Rect2i(_region_size - 1, _region_size - 1, 1, 1), Vector2i(_region_size, _region_size))

	var shape := HeightMapShape3D.new()
	shape.map_width = w
	shape.map_depth = w
	shape.map_data = padded.get_data().to_float32_array()

	var col := CollisionShape3D.new()
	col.shape = shape
	col.scale = Vector3(_vertex_spacing, 1.0, _vertex_spacing)
	col.position = Vector3(
		loc.x * world_size + world_size * 0.5,
		0.0,
		loc.y * world_size + world_size * 0.5
	)
	add_child(col)
