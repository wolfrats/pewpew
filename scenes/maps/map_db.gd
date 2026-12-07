class_name MapDB
extends RefCounted

const MAP_ORDER: Array[String] = [
	"citadel_valley",
	"neon_skyport",
	"magma_foundry",
	"sunspire_canyon",
	"iron_corridor",
]

const MAPS: Dictionary = {
	"citadel_valley": {
		"id": "citadel_valley",
		"name": "Citadel Valley",
		"short_name": "Valley",
		"subtitle": "Alpine Town, Crane Yard & Skybridges",
		"description": "Rolling terrain, 4-tier Central Citadel, shipping container crane yard, festival soundstage, and covered bunker tunnels.",
		"accent": Color(0.28, 0.85, 1.0),
		"arena_center": Vector3(280.0, 0.0, -140.0),
		"arena_radius": 155.0,
		"outskirts_name": "VALLEY OUTSKIRTS",
		"void_y": -80.0,
		"spawn_drop_height": 78.0,
		"is_scene_map": true,
	},
	"neon_skyport": {
		"id": "neon_skyport",
		"name": "Neon Skyport",
		"short_name": "Skyport",
		"subtitle": "Midnight Floating Rooftops & Skybridges",
		"description": "High-altitude cyberpunk rooftops linked by neon bridges, reactor turbines, a central helipad spire, and express jump pads over the abyss.",
		"accent": Color(0.95, 0.28, 0.92),
		"arena_center": Vector3(0.0, 0.0, 0.0),
		"arena_radius": 118.0,
		"outskirts_name": "SKYWAY AIRSPACE",
		"void_y": -38.0,
		"spawn_drop_height": 64.0,
		"is_scene_map": false,
	},
	"magma_foundry": {
		"id": "magma_foundry",
		"name": "Magma Foundry",
		"short_name": "Foundry",
		"subtitle": "Volcanic Smelter & Molten Crucible",
		"description": "Industrial iron gantries and basalt cliffs suspended above a glowing lava caldera. Watch your step — molten lava launches and burns!",
		"accent": Color(1.0, 0.42, 0.12),
		"arena_center": Vector3(0.0, 0.0, 0.0),
		"arena_radius": 122.0,
		"outskirts_name": "CALDERA RIM",
		"void_y": -45.0,
		"spawn_drop_height": 66.0,
		"is_scene_map": false,
	},
	"sunspire_canyon": {
		"id": "sunspire_canyon",
		"name": "Sunspire Canyon",
		"short_name": "Canyon",
		"subtitle": "Golden Sandstone Gorge & Solar Ziggurat",
		"description": "Sun-drenched desert canyon centered on a 4-tier Solar Ziggurat, colossal rock archways, an oasis bazaar, and towering redrock mesas.",
		"accent": Color(1.0, 0.78, 0.22),
		"arena_center": Vector3(0.0, 0.0, 0.0),
		"arena_radius": 132.0,
		"outskirts_name": "REDROCK GORGE",
		"void_y": -50.0,
		"spawn_drop_height": 68.0,
		"is_scene_map": false,
	},
	"iron_corridor": {
		"id": "iron_corridor",
		"name": "Iron Corridor",
		"short_name": "Corridor",
		"subtitle": "520m Twin-Base Valley & Reactor Span",
		"description": "Massive 520m long canyon with opposing RED and BLUE fortified spawn bases, twin motor pools, roof VTOL pads, forward bunkers, flank catwalks, and a 3-tier Central Reactor Bridge.",
		"accent": Color(0.96, 0.36, 0.26),
		"arena_center": Vector3(0.0, 0.0, 0.0),
		"arena_radius": 255.0,
		"outskirts_name": "IRON CORRIDOR",
		"void_y": -45.0,
		"spawn_drop_height": 0.0,
		"is_scene_map": false,
	},
}

static func get_map(map_id: String) -> Dictionary:
	if MAPS.has(map_id):
		return MAPS[map_id]
	return MAPS[MAP_ORDER[0]]

static func get_map_ids() -> Array[String]:
	return MAP_ORDER

static func is_valid_map(map_id: String) -> bool:
	return MAPS.has(map_id)

static func get_next_map_id(current_id: String, step: int = 1) -> String:
	var idx := MAP_ORDER.find(current_id)
	if idx < 0:
		idx = 0
	return MAP_ORDER[posmod(idx + step, MAP_ORDER.size())]
