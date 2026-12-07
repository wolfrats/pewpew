class_name PlayerVisual3D
extends Node3D

# Retro chibi voxel player model adapted directly from hockey2's SkaterVisual3D.
# Built natively facing -Z (pewpew Player forward) with feet resting at local y = 0.0.
const MODEL_SCALE: float = 1.16

const SKIN_TONE_BASE: Color = Color("F88070FF")
const NOSE_COLOR_BASE: Color = Color("C3694DFF")
const EYE_COLOR_BASE: Color = Color("086D40FF")
const STRAP_COLOR: Color = Color(0.68, 0.69, 0.72)
const SKATE_BOOT_COLOR: Color = Color(0.56, 0.58, 0.62)
const BLADE_COLOR: Color = Color(0.84, 0.88, 0.93)

# Classic retro hockey2 eye color palette
const EYE_PALETTE: Array[Color] = [
	Color("086D40FF"), # iconic hockey2 emerald green
	Color(0.10, 0.22, 0.56), # deep cobalt blue
	Color(0.28, 0.16, 0.08), # warm dark brown
	Color(0.14, 0.14, 0.18), # crisp dark charcoal
	Color(0.16, 0.42, 0.54), # slate ice blue
	Color(0.38, 0.28, 0.12), # hazel
]

# Curated team palettes directly inspired by hockey2's default sprites & Stats.TEAMS
const HOCKEY_PALETTES: Array[Dictionary] = [
	{ # Iconic hockey2 default skater (royal blue helmet, sky blue jersey, cyan socks)
		"helmet": Color(0.063, 0.392, 0.682),
		"jersey": Color(0.376, 0.690, 0.973),
		"sleeve": Color(0.376, 0.690, 0.973),
		"pants": Color(0.376, 1.0, 0.973),
		"accent": Color(0.98, 0.98, 1.0),
	},
	{ # Wide Street Wackos (white helmet, bright orange jersey, black pants)
		"helmet": Color(0.95, 0.95, 0.96),
		"jersey": Color(0.957, 0.363, 0.116),
		"sleeve": Color(0.957, 0.363, 0.116),
		"pants": Color(0.08, 0.08, 0.10),
		"accent": Color(0.98, 0.98, 0.98),
	},
	{ # Flightless Birds (gold helmet & jersey, charcoal pants)
		"helmet": Color(0.957, 0.773, 0.0),
		"jersey": Color(0.969, 0.757, 0.055),
		"sleeve": Color(0.18, 0.18, 0.20),
		"pants": Color(0.16, 0.16, 0.18),
		"accent": Color(0.12, 0.12, 0.14),
	},
	{ # Evil Wrenches (dark helmet, crimson jersey, black pants)
		"helmet": Color(0.10, 0.10, 0.12),
		"jersey": Color(0.88, 0.20, 0.20),
		"sleeve": Color(0.88, 0.20, 0.20),
		"pants": Color(0.08, 0.08, 0.10),
		"accent": Color(0.98, 0.96, 0.92),
	},
	{ # Shapes (charcoal helmet, kelly green jersey, dark pants)
		"helmet": Color(0.18, 0.18, 0.20),
		"jersey": Color(0.18, 0.62, 0.22),
		"sleeve": Color(0.18, 0.62, 0.22),
		"pants": Color(0.16, 0.16, 0.18),
		"accent": Color(0.96, 0.98, 0.94),
	},
	{ # Loch Ness Monsters (deep navy helmet & jersey, ice teal pants)
		"helmet": Color(0.02, 0.12, 0.24),
		"jersey": Color(0.04, 0.18, 0.34),
		"sleeve": Color(0.04, 0.18, 0.34),
		"pants": Color(0.529, 0.812, 0.816),
		"accent": Color(0.65, 0.94, 0.95),
	},
	{ # Long Island Ice Teas (royal blue helmet & jersey, bright orange pants)
		"helmet": Color(0.04, 0.16, 0.62),
		"jersey": Color(0.06, 0.22, 0.72),
		"sleeve": Color(0.06, 0.22, 0.72),
		"pants": Color(0.969, 0.388, 0.094),
		"accent": Color(1.0, 0.56, 0.18),
	},
	{ # Haberdashers (navy helmet & pants, bold red jersey)
		"helmet": Color(0.04, 0.14, 0.42),
		"jersey": Color(0.78, 0.06, 0.10),
		"sleeve": Color(0.78, 0.06, 0.10),
		"pants": Color(0.04, 0.14, 0.42),
		"accent": Color(0.98, 0.98, 1.0),
	},
	{ # Hammerheads (ocean teal top-to-bottom)
		"helmet": Color(0.12, 0.34, 0.36),
		"jersey": Color(0.16, 0.48, 0.46),
		"sleeve": Color(0.12, 0.38, 0.38),
		"pants": Color(0.12, 0.28, 0.30),
		"accent": Color(0.95, 0.98, 0.98),
	},
	{ # Tire Fires (bright red helmet & jersey, golden yellow pants)
		"helmet": Color(0.86, 0.06, 0.10),
		"jersey": Color(0.90, 0.12, 0.08),
		"sleeve": Color(0.90, 0.12, 0.08),
		"pants": Color(0.92, 0.70, 0.10),
		"accent": Color(1.0, 0.86, 0.22),
	},
	{ # Rockslides (steel blue helmet & pants, burgundy jersey)
		"helmet": Color(0.14, 0.42, 0.68),
		"jersey": Color(0.58, 0.12, 0.26),
		"sleeve": Color(0.58, 0.12, 0.26),
		"pants": Color(0.14, 0.42, 0.68),
		"accent": Color(0.92, 0.96, 1.0),
	},
	{ # Bears (black helmet & jersey, gold pants & sleeves)
		"helmet": Color(0.10, 0.10, 0.10),
		"jersey": Color(0.12, 0.12, 0.13),
		"sleeve": Color(0.98, 0.76, 0.06),
		"pants": Color(0.98, 0.76, 0.06),
		"accent": Color(1.0, 0.82, 0.12),
	},
	{ # Pinkertons (rose helmet & pants, pastel pink jersey)
		"helmet": Color(0.92, 0.42, 0.56),
		"jersey": Color(0.98, 0.58, 0.86),
		"sleeve": Color(0.98, 0.58, 0.86),
		"pants": Color(0.88, 0.38, 0.54),
		"accent": Color(1.0, 0.98, 1.0),
	},
	{ # Away Candy Canes (red helmet & pants, crisp white jersey)
		"helmet": Color(0.92, 0.12, 0.12),
		"jersey": Color(0.94, 0.94, 0.92),
		"sleeve": Color(0.92, 0.12, 0.12),
		"pants": Color(0.92, 0.12, 0.12),
		"accent": Color(0.92, 0.12, 0.12),
	},
]

# Crisp 5x7 retro pixel bitmap font for back jersey numbers
const DIGIT_GLYPHS: Dictionary = {
	0: [
		"01110",
		"10001",
		"10011",
		"10101",
		"11001",
		"10001",
		"01110",
	],
	1: [
		"00100",
		"01100",
		"00100",
		"00100",
		"00100",
		"00100",
		"01110",
	],
	2: [
		"01110",
		"10001",
		"00001",
		"00110",
		"01000",
		"10000",
		"11111",
	],
	3: [
		"11110",
		"00001",
		"00001",
		"01110",
		"00001",
		"00001",
		"11110",
	],
	4: [
		"00010",
		"00110",
		"01010",
		"10010",
		"11111",
		"00010",
		"00010",
	],
	5: [
		"11111",
		"10000",
		"11110",
		"00001",
		"00001",
		"10001",
		"01110",
	],
	6: [
		"01110",
		"10000",
		"11110",
		"10001",
		"10001",
		"10001",
		"01110",
	],
	7: [
		"11111",
		"00001",
		"00010",
		"00100",
		"01000",
		"01000",
		"01000",
	],
	8: [
		"01110",
		"10001",
		"10001",
		"01110",
		"10001",
		"10001",
		"01110",
	],
	9: [
		"01110",
		"10001",
		"10001",
		"01111",
		"00001",
		"00001",
		"01110",
	],
}

# Crisp 11x11 retro pixel chest crests (rendered with 1px outline onto 16x16 nearest texture)
const EMBLEM_PATTERNS: Array = [
	[ # Star
		"00000100000",
		"00000100000",
		"00001110000",
		"11111111111",
		"01111111110",
		"00111111100",
		"00111111100",
		"01111011110",
		"01100000110",
		"11000000011",
		"00000000000",
	],
	[ # Lightning Bolt
		"00000111100",
		"00001111000",
		"00011110000",
		"00111100000",
		"01111111110",
		"00000111100",
		"00001111000",
		"00011110000",
		"00111000000",
		"01100000000",
		"01000000000",
	],
	[ # Classic Crest Shield
		"01111111110",
		"11111111111",
		"11000100011",
		"11001110011",
		"11011111011",
		"11001110011",
		"01100100110",
		"01110001110",
		"00111111100",
		"00011111000",
		"00001110000",
	],
	[ # Crossed Sticks / X
		"11000000011",
		"11100000111",
		"01110001110",
		"00111011100",
		"00011111000",
		"00001110000",
		"00011111000",
		"00111011100",
		"01110001110",
		"11100000111",
		"11000000011",
	],
	[ # Retro Diamond
		"00000100000",
		"00001110000",
		"00011111000",
		"00111011100",
		"01110001110",
		"11100100111",
		"01110001110",
		"00111011100",
		"00011111000",
		"00001110000",
		"00000100000",
	],
	[ # Crown
		"00000000000",
		"10000100001",
		"11001110011",
		"11101110111",
		"11111111111",
		"11111111111",
		"11011011011",
		"11111111111",
		"01111111110",
		"01111111110",
		"00000000000",
	],
]

static var _unit_box_mesh: BoxMesh = null
static var _number_textures: Dictionary = {}
static var _emblem_textures: Dictionary = {}

var root_body: Node3D = null
var torso_mesh: MeshInstance3D = null
var emblem_quad: MeshInstance3D = null
var number_quad: MeshInstance3D = null
var head_node: Node3D = null
var face_mesh: MeshInstance3D = null
var helmet_mesh: MeshInstance3D = null
var pants_mesh: MeshInstance3D = null
var left_leg: Node3D = null
var right_leg: Node3D = null
var left_arm: Node3D = null
var right_arm: Node3D = null

var jersey_mat: StandardMaterial3D = null
var sleeve_mat: StandardMaterial3D = null
var helmet_mat: StandardMaterial3D = null
var pants_mat: StandardMaterial3D = null
var face_mat: StandardMaterial3D = null
var nose_mat: StandardMaterial3D = null
var eye_mat: StandardMaterial3D = null
var strap_mat: StandardMaterial3D = null
var emblem_mat: StandardMaterial3D = null
var number_mat: StandardMaterial3D = null

var _all_materials: Array[StandardMaterial3D] = []
var _alpha_quad_materials: Array[StandardMaterial3D] = []
var _flash_color: Color = Color.WHITE
var _alpha: float = 1.0
var stride_phase: float = 0.0
var _is_built: bool = false


static func _get_unit_box_mesh() -> BoxMesh:
	if _unit_box_mesh == null:
		_unit_box_mesh = BoxMesh.new()
		_unit_box_mesh.size = Vector3.ONE
	return _unit_box_mesh


static func derive_nose_color(skin_col: Color) -> Color:
	return Color(
		clampf(skin_col.r * 0.786, 0.0, 1.0),
		clampf(skin_col.g * 0.820, 0.0, 1.0),
		clampf(skin_col.b * 0.688, 0.0, 1.0),
		1.0
	)


static func _hash_int(seed_val: int) -> int:
	var x: int = (seed_val & 0x7FFFFFFF) ^ 0x5BF03635
	x = ((x * 1103515245 + 12345) & 0x7FFFFFFF)
	x = (((x >> 16) ^ x) * 0x45D9F3B) & 0x7FFFFFFF
	return x


static func make_profile_for_peer(peer_id: int, team_id: int, is_local: bool) -> Dictionary:
	var h1 := _hash_int(peer_id * 31 + 17)
	var h2 := _hash_int(peer_id * 97 + 131)
	var h3 := _hash_int(peer_id * 193 + 577)

	# Deterministic skin tone matching hockey2's retro peach-to-deep-brown distribution
	var skin_u: float = float(h1 % 1000) / 1000.0
	var skin_dark: float = pow(skin_u, 2.2) * 0.62
	var skin_col: Color = SKIN_TONE_BASE.darkened(skin_dark)
	var nose_col: Color = derive_nose_color(skin_col)
	var eye_col: Color = EYE_PALETTE[h2 % EYE_PALETTE.size()]
	var jersey_num: int = 1 + (h3 % 98)
	var emblem_id: int = (h2 >> 3) % EMBLEM_PATTERNS.size()

	var colors: Dictionary
	if team_id == Game.Team.RED:
		colors = {
			"helmet": Color(0.62, 0.06, 0.08),
			"jersey": Color(0.90, 0.15, 0.14),
			"sleeve": Color(0.76, 0.10, 0.11),
			"pants": Color(0.38, 0.06, 0.08),
			"accent": Color(0.98, 0.96, 0.94),
		}
		emblem_id = 0 # Unified star crest for RED team
	elif team_id == Game.Team.BLUE:
		colors = {
			"helmet": Color(0.063, 0.392, 0.682),
			"jersey": Color(0.14, 0.52, 0.96),
			"sleeve": Color(0.10, 0.42, 0.86),
			"pants": Color(0.22, 0.82, 0.94),
			"accent": Color(0.96, 0.98, 1.0),
		}
		emblem_id = 1 # Unified bolt crest for BLUE team
	elif is_local:
		colors = HOCKEY_PALETTES[0]
	else:
		# Pick from the curated hockey2 team palettes (skip index 0 so local human's classic blue stands out)
		var pal_idx: int = 1 + (h1 % (HOCKEY_PALETTES.size() - 1))
		colors = HOCKEY_PALETTES[pal_idx]

	return {
		"colors": colors,
		"skin": skin_col,
		"nose": nose_col,
		"eye": eye_col,
		"number": jersey_num,
		"emblem_id": emblem_id,
	}


static func _get_number_texture(number: int) -> ImageTexture:
	var clamped: int = clampi(number, 1, 99)
	if _number_textures.has(clamped):
		return _number_textures[clamped]

	var num_str := str(clamped)
	var px_scale := 2
	var glyph_w := 5 * px_scale
	var glyph_h := 7 * px_scale
	var gap := 2
	var total_w := num_str.length() * glyph_w + maxi(0, num_str.length() - 1) * gap
	var start_x := (32 - total_w) >> 1
	var start_y := (32 - glyph_h) >> 1

	var mask := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	mask.fill(Color(0, 0, 0, 0))
	var fg := Color(0.98, 0.98, 0.99, 1.0)
	var outline := Color(0.05, 0.05, 0.08, 0.95)

	var cx := start_x
	for ci in range(num_str.length()):
		var d := int(num_str.substr(ci, 1))
		var rows: Array = DIGIT_GLYPHS.get(d, DIGIT_GLYPHS[0])
		for ry in range(7):
			var row_str: String = rows[ry]
			for rx in range(5):
				if row_str.substr(rx, 1) == "1":
					for sy in range(px_scale):
						for sx in range(px_scale):
							var px := cx + rx * px_scale + sx
							var py := start_y + ry * px_scale + sy
							if px >= 1 and px < 31 and py >= 1 and py < 31:
								mask.set_pixel(px, py, fg)
		cx += glyph_w + gap

	var out := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 0))
	for y in range(32):
		for x in range(32):
			if mask.get_pixel(x, y).a > 0.5:
				out.set_pixel(x, y, fg)
			else:
				var near_fg := false
				for oy in [-1, 0, 1]:
					for ox in [-1, 0, 1]:
						if ox == 0 and oy == 0:
							continue
						var nx: float 
						nx = x + ox
						var ny: float
						ny = y + oy
						if nx >= 0 and nx < 32 and ny >= 0 and ny < 32:
							if mask.get_pixel(nx, ny).a > 0.5:
								near_fg = true
								break
					if near_fg:
						break
				if near_fg:
					out.set_pixel(x, y, outline)

	var tex := ImageTexture.create_from_image(out)
	_number_textures[clamped] = tex
	return tex


static func _get_emblem_texture(emblem_id: int, tint: Color) -> ImageTexture:
	var idx := posmod(emblem_id, EMBLEM_PATTERNS.size())
	var key := "%d|%s" % [idx, tint.to_html(false)]
	if _emblem_textures.has(key):
		return _emblem_textures[key]

	var rows: Array = EMBLEM_PATTERNS[idx]
	var mask := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	mask.fill(Color(0, 0, 0, 0))
	var fg := Color(tint.r, tint.g, tint.b, 1.0)
	var outline := Color(0.06, 0.06, 0.09, 0.92)

	var ox0 := 2
	var oy0 := 2
	for ry in range(mini(rows.size(), 11)):
		var rstr: String = rows[ry]
		for rx in range(mini(rstr.length(), 11)):
			if rstr.substr(rx, 1) == "1":
				mask.set_pixel(ox0 + rx, oy0 + ry, fg)

	var out := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 0))
	for y in range(16):
		for x in range(16):
			if mask.get_pixel(x, y).a > 0.5:
				out.set_pixel(x, y, fg)
			else:
				var near_fg := false
				for dy in [-1, 0, 1]:
					for dx in [-1, 0, 1]:
						if dx == 0 and dy == 0:
							continue
						var nx: float
						nx = x + dx
						var ny: float
						ny = y + dy
						if nx >= 0 and nx < 16 and ny >= 0 and ny < 16:
							if mask.get_pixel(nx, ny).a > 0.5:
								near_fg = true
								break
					if near_fg:
						break
				if near_fg:
					out.set_pixel(x, y, outline)

	var tex := ImageTexture.create_from_image(out)
	_emblem_textures[key] = tex
	return tex


func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, cast_shadows: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _get_unit_box_mesh()
	mi.scale = size
	mi.position = pos
	mi.material_override = mat
	if not cast_shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func build(profile: Dictionary) -> void:
	for child in get_children():
		child.queue_free()
	_all_materials.clear()
	_alpha_quad_materials.clear()
	_flash_color = Color.WHITE
	_alpha = 1.0

	var colors: Dictionary = profile.get("colors", HOCKEY_PALETTES[0])
	var skin_col: Color = profile.get("skin", SKIN_TONE_BASE)
	var nose_col: Color = profile.get("nose", NOSE_COLOR_BASE)
	var eye_col: Color = profile.get("eye", EYE_COLOR_BASE)
	var jersey_num: int = int(profile.get("number", 1))
	var emblem_id: int = int(profile.get("emblem_id", 0))
	var accent_col: Color = colors.get("accent", Color(0.98, 0.98, 1.0))

	root_body = Node3D.new()
	root_body.name = "BodyPivot"
	add_child(root_body)

	jersey_mat = StandardMaterial3D.new()
	jersey_mat.albedo_color = colors.get("jersey", Color(0.376, 0.690, 0.973))
	jersey_mat.roughness = 0.80

	sleeve_mat = StandardMaterial3D.new()
	sleeve_mat.albedo_color = colors.get("sleeve", jersey_mat.albedo_color)
	sleeve_mat.roughness = 0.80

	helmet_mat = StandardMaterial3D.new()
	helmet_mat.albedo_color = colors.get("helmet", Color(0.063, 0.392, 0.682))
	helmet_mat.roughness = 0.42
	helmet_mat.metallic = 0.08

	pants_mat = StandardMaterial3D.new()
	pants_mat.albedo_color = colors.get("pants", Color(0.376, 1.0, 0.973))
	pants_mat.roughness = 0.80

	face_mat = StandardMaterial3D.new()
	face_mat.albedo_color = skin_col
	face_mat.roughness = 0.75

	nose_mat = StandardMaterial3D.new()
	nose_mat.albedo_color = nose_col
	nose_mat.roughness = 0.75

	eye_mat = StandardMaterial3D.new()
	eye_mat.albedo_color = eye_col
	eye_mat.roughness = 0.35

	strap_mat = StandardMaterial3D.new()
	strap_mat.albedo_color = STRAP_COLOR
	strap_mat.roughness = 0.70

	var skate_boot_mat := StandardMaterial3D.new()
	skate_boot_mat.albedo_color = SKATE_BOOT_COLOR
	skate_boot_mat.roughness = 0.55

	var blade_mat := StandardMaterial3D.new()
	blade_mat.albedo_color = BLADE_COLOR
	blade_mat.metallic = 0.75
	blade_mat.roughness = 0.22

	_all_materials = [
		jersey_mat, sleeve_mat, helmet_mat, pants_mat,
		face_mat, nose_mat, eye_mat, strap_mat,
		skate_boot_mat, blade_mat
	]

	# --- COMPACT CHIBI TORSO & LOWER PANTS BAND (exact hockey2 proportions) ---
	pants_mesh = _add_box(root_body, Vector3(0.54, 0.16, 0.38), Vector3(0.0, 0.40, 0.0), pants_mat, true)
	torso_mesh = _add_box(root_body, Vector3(0.56, 0.42, 0.40), Vector3(0.0, 0.68, 0.0), jersey_mat, true)
	_add_box(root_body, Vector3(0.42, 0.06, 0.36), Vector3(0.0, 0.91, 0.0), sleeve_mat, false)

	# Front pixel-sharp chest crest (-Z face)
	emblem_quad = MeshInstance3D.new()
	var eq := QuadMesh.new()
	eq.size = Vector2(0.30, 0.30)
	emblem_quad.mesh = eq
	emblem_quad.position = Vector3(0.0, 0.68, -0.206)
	emblem_quad.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	emblem_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	emblem_mat = StandardMaterial3D.new()
	emblem_mat.albedo_texture = _get_emblem_texture(emblem_id, accent_col)
	emblem_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	emblem_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	emblem_mat.roughness = 0.75
	emblem_quad.material_override = emblem_mat
	root_body.add_child(emblem_quad)
	_alpha_quad_materials.append(emblem_mat)

	# Back pixel-sharp jersey number (+Z face, clearly visible in 3rd-person)
	number_quad = MeshInstance3D.new()
	var nq := QuadMesh.new()
	nq.size = Vector2(0.32, 0.32)
	number_quad.mesh = nq
	number_quad.position = Vector3(0.0, 0.69, 0.206)
	number_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	number_mat = StandardMaterial3D.new()
	number_mat.albedo_texture = _get_number_texture(jersey_num)
	number_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	number_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	number_mat.roughness = 0.75
	number_quad.material_override = number_mat
	root_body.add_child(number_quad)
	_alpha_quad_materials.append(number_mat)

	# --- OVERSIZED CHIBI HEAD & STEPPED VOXEL HELMET (~45% of total height!) ---
	head_node = Node3D.new()
	head_node.name = "HeadPivot"
	head_node.position = Vector3(0.0, 1.24, -0.02)
	root_body.add_child(head_node)

	# Big blocky chibi face
	face_mesh = _add_box(head_node, Vector3(0.56, 0.48, 0.50), Vector3(0.0, -0.03, -0.02), face_mat, true)

	# Pixel-square eyes (facing -Z)
	_add_box(head_node, Vector3(0.10, 0.10, 0.04), Vector3(-0.13, 0.05, -0.272), eye_mat, false)
	_add_box(head_node, Vector3(0.10, 0.10, 0.04), Vector3(0.13, 0.05, -0.272), eye_mat, false)

	# Protruding blocky pixel nose
	_add_box(head_node, Vector3(0.10, 0.10, 0.08), Vector3(0.0, -0.06, -0.295), nose_mat, false)

	# Iconic grey chinstraps framing cheeks/ears
	_add_box(head_node, Vector3(0.045, 0.28, 0.075), Vector3(-0.292, -0.09, -0.05), strap_mat, false)
	_add_box(head_node, Vector3(0.045, 0.28, 0.075), Vector3(0.292, -0.09, -0.05), strap_mat, false)

	# Stepped retro voxel helmet (3 clean blocks matching hockey2 silhouette — NO visor!)
	helmet_mesh = _add_box(head_node, Vector3(0.70, 0.25, 0.62), Vector3(0.0, 0.24, 0.02), helmet_mat, true)
	_add_box(head_node, Vector3(0.54, 0.11, 0.48), Vector3(0.0, 0.40, 0.03), helmet_mat, false)
	_add_box(head_node, Vector3(0.70, 0.48, 0.32), Vector3(0.0, -0.02, 0.17), helmet_mat, true)

	# --- SHORT STUBBY LEGS & CHUNKY GREY SKATES ---
	left_leg = _make_leg(-0.145, pants_mat, skate_boot_mat, blade_mat)
	right_leg = _make_leg(0.145, pants_mat, skate_boot_mat, blade_mat)
	root_body.add_child(left_leg)
	root_body.add_child(right_leg)

	# --- SHORT CHIBI ARMS & BLOCKY SKIN-TONED HANDS ---
	left_arm = _make_arm(-0.34, sleeve_mat, face_mat)
	right_arm = _make_arm(0.34, sleeve_mat, face_mat)
	root_body.add_child(left_arm)
	root_body.add_child(right_arm)

	scale = Vector3.ONE * MODEL_SCALE
	_is_built = true


func apply_profile(profile: Dictionary) -> void:
	if not _is_built:
		build(profile)
		return
	var colors: Dictionary = profile.get("colors", HOCKEY_PALETTES[0])
	var skin_col: Color = profile.get("skin", SKIN_TONE_BASE)
	var nose_col: Color = profile.get("nose", NOSE_COLOR_BASE)
	var eye_col: Color = profile.get("eye", EYE_COLOR_BASE)
	var jersey_num: int = int(profile.get("number", 1))
	var emblem_id: int = int(profile.get("emblem_id", 0))
	var accent_col: Color = colors.get("accent", Color(0.98, 0.98, 1.0))

	if jersey_mat:
		var c: Color = colors.get("jersey", Color(0.376, 0.690, 0.973))
		jersey_mat.albedo_color = Color(c.r, c.g, c.b, _alpha)
	if sleeve_mat:
		var c: Color = colors.get("sleeve", colors.get("jersey", Color(0.376, 0.690, 0.973)))
		sleeve_mat.albedo_color = Color(c.r, c.g, c.b, _alpha)
	if helmet_mat:
		var c: Color = colors.get("helmet", Color(0.063, 0.392, 0.682))
		helmet_mat.albedo_color = Color(c.r, c.g, c.b, _alpha)
	if pants_mat:
		var c: Color = colors.get("pants", Color(0.376, 1.0, 0.973))
		pants_mat.albedo_color = Color(c.r, c.g, c.b, _alpha)
	if face_mat:
		face_mat.albedo_color = Color(skin_col.r, skin_col.g, skin_col.b, _alpha)
	if nose_mat:
		nose_mat.albedo_color = Color(nose_col.r, nose_col.g, nose_col.b, _alpha)
	if eye_mat:
		eye_mat.albedo_color = Color(eye_col.r, eye_col.g, eye_col.b, _alpha)
	if emblem_mat:
		emblem_mat.albedo_texture = _get_emblem_texture(emblem_id, accent_col)
	if number_mat:
		number_mat.albedo_texture = _get_number_texture(jersey_num)


func _make_leg(x_off: float, sock_mat: Material, boot_mat: Material, blade_mat: Material) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = Vector3(x_off, 0.36, 0.0)

	_add_box(pivot, Vector3(0.17, 0.24, 0.18), Vector3(0.0, -0.12, 0.0), sock_mat, true)
	_add_box(pivot, Vector3(0.18, 0.10, 0.30), Vector3(0.0, -0.28, -0.04), boot_mat, true)
	_add_box(pivot, Vector3(0.045, 0.04, 0.32), Vector3(0.0, -0.34, -0.04), blade_mat, false)

	return pivot


func _make_arm(x_off: float, arm_mat: Material, hand_mat: Material) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = Vector3(x_off, 0.80, -0.02)

	_add_box(pivot, Vector3(0.15, 0.24, 0.15), Vector3(0.0, -0.12, 0.0), arm_mat, true)
	_add_box(pivot, Vector3(0.165, 0.165, 0.165), Vector3(0.0, -0.29, 0.0), hand_mat, false)

	return pivot


func reset_pose() -> void:
	stride_phase = 0.0
	if root_body:
		root_body.position = Vector3.ZERO
		root_body.rotation = Vector3.ZERO
	if head_node:
		head_node.rotation = Vector3.ZERO
	if left_leg:
		left_leg.rotation = Vector3.ZERO
	if right_leg:
		right_leg.rotation = Vector3.ZERO
	if left_arm:
		left_arm.quaternion = Quaternion.IDENTITY
	if right_arm:
		right_arm.quaternion = Quaternion.IDENTITY
	set_modulate_color(Color.WHITE)


func set_modulate_color(col: Color) -> void:
	if col.is_equal_approx(_flash_color):
		return
	_flash_color = col
	_alpha = col.a
	var is_fading: bool = _alpha < 0.99
	var is_tinted: bool = (absf(col.r - 1.0) > 0.005 or absf(col.g - 1.0) > 0.005 or absf(col.b - 1.0) > 0.005)
	for m in _all_materials:
		if m == null:
			continue
		var target_trans := BaseMaterial3D.TRANSPARENCY_ALPHA if is_fading else BaseMaterial3D.TRANSPARENCY_DISABLED
		if m.transparency != target_trans:
			m.transparency = target_trans
		m.albedo_color.a = _alpha
		if is_tinted:
			m.emission_enabled = true
			m.emission = Color(col.r, col.g, col.b) * 0.65
			m.emission_energy_multiplier = 1.0
		elif m.emission_enabled:
			m.emission_enabled = false
	for qm in _alpha_quad_materials:
		if qm != null:
			qm.albedo_color.a = _alpha


func _aim_arm_toward_world(arm: Node3D, target_world: Vector3, blend: float) -> void:
	if arm == null or root_body == null or not root_body.is_inside_tree():
		return
	var target_local: Vector3 = root_body.to_local(target_world)
	var diff: Vector3 = target_local - arm.position
	if diff.length_squared() < 0.0001:
		return
	var down_dir: Vector3 = diff.normalized()
	# Arm mesh extends along local -Y, so desired +Y = -down_dir
	var y_axis: Vector3 = -down_dir
	var ref_fwd: Vector3 = Vector3.BACK if absf(y_axis.z) < 0.92 else Vector3.RIGHT
	var x_axis: Vector3 = y_axis.cross(ref_fwd).normalized()
	var z_axis: Vector3 = x_axis.cross(y_axis).normalized()
	var target_q: Quaternion = Basis(x_axis, y_axis, z_axis).orthonormalized().get_rotation_quaternion().normalized()
	arm.quaternion = arm.quaternion.normalized().slerp(target_q, blend).normalized()


func animate(
	delta: float,
	horiz_speed: float,
	on_floor: bool,
	is_dead: bool,
	is_sliding: bool,
	is_spawning: bool,
	in_vehicle: bool,
	aim_pitch: float,
	has_weapon_grip: bool = false,
	weapon_grip_world: Vector3 = Vector3.ZERO
) -> void:
	if root_body == null:
		return

	var dt_smooth: float = clampf(delta * 12.0, 0.0, 1.0)
	var arm_blend: float = clampf(delta * 16.0, 0.0, 1.0)

	if is_dead:
		# Classic hockey2 knocked-out flop
		root_body.rotation.x = lerpf(root_body.rotation.x, PI * 0.48, dt_smooth)
		root_body.rotation.z = lerpf(root_body.rotation.z, 0.0, dt_smooth)
		root_body.position.y = lerpf(root_body.position.y, 0.24, dt_smooth)
		if head_node:
			head_node.rotation.x = lerpf(head_node.rotation.x, 0.0, dt_smooth)
		if left_arm:
			left_arm.quaternion = left_arm.quaternion.normalized().slerp(Quaternion.from_euler(Vector3(0.4, 0.0, -0.65)), dt_smooth)
		if right_arm:
			right_arm.quaternion = right_arm.quaternion.normalized().slerp(Quaternion.from_euler(Vector3(0.4, 0.0, 0.65)), dt_smooth)
		return

	if in_vehicle:
		# Cute seated driver pose (legs forward, both hands forward on steering/bars)
		root_body.position.y = lerpf(root_body.position.y, -0.10, dt_smooth)
		root_body.rotation.x = lerpf(root_body.rotation.x, -0.08, dt_smooth)
		root_body.rotation.z = lerpf(root_body.rotation.z, 0.0, dt_smooth)
		if head_node:
			head_node.rotation.x = lerpf(head_node.rotation.x, clampf(aim_pitch * 0.35, -0.35, 0.35), dt_smooth)
		if left_leg:
			left_leg.rotation.x = lerpf(left_leg.rotation.x, 1.15, dt_smooth)
		if right_leg:
			right_leg.rotation.x = lerpf(right_leg.rotation.x, 1.15, dt_smooth)
		if left_arm:
			left_arm.quaternion = left_arm.quaternion.normalized().slerp(Quaternion.from_euler(Vector3(1.15, -0.18, -0.08)), arm_blend)
		if right_arm:
			right_arm.quaternion = right_arm.quaternion.normalized().slerp(Quaternion.from_euler(Vector3(1.15, 0.18, 0.08)), arm_blend)
		return

	# Upright height recovery
	root_body.position.y = lerpf(root_body.position.y, 0.0, dt_smooth)

	# Head pitch tracks aim direction
	if head_node:
		head_node.rotation.x = lerpf(head_node.rotation.x, clampf(aim_pitch * 0.50, -0.50, 0.50), dt_smooth)

	if is_sliding:
		# Dynamic hockey/baseball crouch-slide pose
		root_body.rotation.x = lerpf(root_body.rotation.x, 0.24, dt_smooth)
		root_body.rotation.z = lerpf(root_body.rotation.z, 0.06, dt_smooth)
		if left_leg:
			left_leg.rotation.x = lerpf(left_leg.rotation.x, 0.92, dt_smooth)
		if right_leg:
			right_leg.rotation.x = lerpf(right_leg.rotation.x, -0.52, dt_smooth)
	elif is_spawning:
		# Parachute descent dangle
		stride_phase += delta * 3.0
		var sway: float = sin(stride_phase) * 0.08
		root_body.rotation.x = lerpf(root_body.rotation.x, -0.06, dt_smooth)
		root_body.rotation.z = lerpf(root_body.rotation.z, sway, dt_smooth)
		if left_leg:
			left_leg.rotation.x = lerpf(left_leg.rotation.x, 0.22 + sin(stride_phase) * 0.12, dt_smooth)
		if right_leg:
			right_leg.rotation.x = lerpf(right_leg.rotation.x, -0.18 - sin(stride_phase) * 0.12, dt_smooth)
	else:
		# Forward skating/running lean & stubby chibi stride + waddle (from hockey2!)
		var target_lean: float = -clampf(horiz_speed * 0.011, 0.0, 0.22)
		root_body.rotation.x = lerpf(root_body.rotation.x, target_lean, dt_smooth)

		if not on_floor:
			# Mid-air jump tuck
			if left_leg:
				left_leg.rotation.x = lerpf(left_leg.rotation.x, 0.42, dt_smooth)
			if right_leg:
				right_leg.rotation.x = lerpf(right_leg.rotation.x, -0.36, dt_smooth)
			root_body.rotation.z = lerpf(root_body.rotation.z, 0.0, dt_smooth)
		elif horiz_speed > 0.8:
			stride_phase += delta * (5.5 + horiz_speed * 0.52)
			var swing: float = sin(stride_phase) * clampf(horiz_speed * 0.048, 0.24, 0.78)
			if left_leg:
				left_leg.rotation.x = swing
			if right_leg:
				right_leg.rotation.x = -swing
			root_body.rotation.z = lerpf(root_body.rotation.z, sin(stride_phase) * 0.045, dt_smooth)
		else:
			if left_leg:
				left_leg.rotation.x = lerpf(left_leg.rotation.x, 0.0, clampf(delta * 8.0, 0.0, 1.0))
			if right_leg:
				right_leg.rotation.x = lerpf(right_leg.rotation.x, 0.0, clampf(delta * 8.0, 0.0, 1.0))
			root_body.rotation.z = lerpf(root_body.rotation.z, 0.0, dt_smooth)

	# Right arm: grips the held weapon cleanly when equipped
	if has_weapon_grip and right_arm:
		_aim_arm_toward_world(right_arm, weapon_grip_world, arm_blend)
	elif right_arm:
		var r_pitch: float = 0.40 - sin(stride_phase) * 0.28 if (horiz_speed > 0.8 and on_floor) else 0.22
		right_arm.quaternion = right_arm.quaternion.normalized().slerp(Quaternion.from_euler(Vector3(r_pitch, 0.0, 0.14)), arm_blend)

	# Left arm: counter-swings while running, flares slightly when parachuting/sliding
	if left_arm:
		var l_euler: Vector3
		if is_spawning:
			l_euler = Vector3(0.45, 0.0, -0.68)
		elif is_sliding:
			l_euler = Vector3(-0.42, 0.0, -0.35)
		elif not on_floor:
			l_euler = Vector3(0.35, 0.0, -0.40)
		elif horiz_speed > 0.8:
			l_euler = Vector3(0.38 + sin(stride_phase) * 0.34, 0.0, -0.14)
		else:
			l_euler = Vector3(0.24, 0.0, -0.14)
		left_arm.quaternion = left_arm.quaternion.normalized().slerp(Quaternion.from_euler(l_euler), arm_blend)
