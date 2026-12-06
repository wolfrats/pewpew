extends Control
class_name PlayerUI

const KILL_FEED_SAYINGS: Array[String] = [
	"[b][color=#ff6644]%s[/color][/b] obliterated [b]%s[/b] with [color=#ffdd55][%s][/color]\n",
	"[b][color=#ff6644]%s[/color][/b] blew [b]%s[/b] to smithereens with [color=#ffdd55][%s][/color]\n",
	"[b][color=#ff6644]%s[/color][/b] fragged [b]%s[/b] using [color=#ffdd55][%s][/color]\n",
	"[b][color=#ff6644]%s[/color][/b] vaporized [b]%s[/b] with [color=#ffdd55][%s][/color]\n",
	"[b][color=#ff6644]%s[/color][/b] sent [b]%s[/b] into orbit with [color=#ffdd55][%s][/color]\n",
]

const RETICULE_COLORS := {
	"DEFAULT": Color(1.0, 1.0, 1.0, 0.92),
	"ITEM": Color(0.25, 0.9, 1.0, 0.95),
	"ENEMY": Color(1.0, 0.18, 0.18, 1.0),
}

const KILL_FEED_DURATION: float = 7.0

@onready var player_controller: PlayerController = $".."
@onready var player: Player = $"../.."

# Dynamic UI nodes built in _ready()
var _crosshair_root: Control
var _ch_top: ColorRect
var _ch_bottom: ColorRect
var _ch_left: ColorRect
var _ch_right: ColorRect
var _ch_dot: ColorRect
var _hitmarker_root: Control
var _hitmarker_timer: float = 0.0
var _damage_flash: ColorRect
var _damage_flash_alpha: float = 0.0

var _health_fill: ColorRect
var _health_label: Label
var _weapon_panel: ColorRect
var _weapon_name_label: Label
var _ammo_label: Label
var _reload_bar_bg: ColorRect
var _reload_bar_fill: ColorRect
var _grenade_label: Label
var _hotbar_label: RichTextLabel
var _vehicle_panel: ColorRect
var _vehicle_name_label: Label
var _vehicle_hp_fill: ColorRect
var _vehicle_hp_label: Label
var _vehicle_speed_label: Label
var _vehicle_boost_fill: ColorRect
var _vehicle_weapon_label: Label
var _vehicle_controls_label: Label
var _vehicle_prompt_label: Label
var _match_status_label: Label
var _streak_label: Label
var _streak_timer: float = 0.0
var _kill_streak: int = 0
var _last_kill_time: float = -10.0
var _dead_banner: Label

var _kill_feed_bg: ColorRect
var _kill_feed: RichTextLabel
var _kill_feed_timer: float = 0.0

var _scoreboard_bg: ColorRect
var _scoreboard_text: RichTextLabel
var _pause_panel: PanelContainer
var _pause_map_label: Label

var _zone_panel: ColorRect
var _zone_name_label: Label
var _zone_meta_label: Label
var _fps_label: Label
var _discovery_banner: Label
var _discovery_sub_label: Label
var _discovery_timer: float = 0.0
var _discovered_landmarks: Dictionary = {}
var _current_landmark_id: String = ""

var _reticule_state: String = "DEFAULT"
var _last_reticule_color: Color = Color(-1, -1, -1, -1)
var _cached_hotbar_key: String = ""
var _cached_weapon_name: String = ""
var _cached_ammo_text: String = ""
var _cached_grenade_text: String = ""
var _cached_health_text: String = ""
var _cached_match_status: String = ""
var _hud_slow_timer: float = 0.0
var _fps_timer: float = 0.0

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_hud()

	Game.player_died.connect(_on_player_died)
	Game.player_hurt.connect(_on_player_hurt)
	Game.hit_confirmed.connect(_on_hit_confirmed)

func _build_hud() -> void:
	# 1. Fullscreen red damage flash border
	_damage_flash = ColorRect.new()
	_damage_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_damage_flash.color = Color(0.95, 0.05, 0.05, 0.0)
	_damage_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_damage_flash)

	# 2. Dynamic Crosshair
	_crosshair_root = Control.new()
	_crosshair_root.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_crosshair_root)

	_ch_dot = _make_rect(_crosshair_root, Vector2(-1.5, -1.5), Vector2(3, 3), Color.WHITE)
	_ch_top = _make_rect(_crosshair_root, Vector2(-1.5, -18), Vector2(3, 11), Color.WHITE)
	_ch_bottom = _make_rect(_crosshair_root, Vector2(-1.5, 7), Vector2(3, 11), Color.WHITE)
	_ch_left = _make_rect(_crosshair_root, Vector2(-18, -1.5), Vector2(11, 3), Color.WHITE)
	_ch_right = _make_rect(_crosshair_root, Vector2(7, -1.5), Vector2(11, 3), Color.WHITE)

	# 3. Hitmarker X
	_hitmarker_root = Control.new()
	_hitmarker_root.set_anchors_preset(Control.PRESET_CENTER)
	_hitmarker_root.visible = false
	_hitmarker_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hitmarker_root)
	for rot in [45.0, -45.0]:
		var bar := ColorRect.new()
		bar.size = Vector2(26, 3)
		bar.position = Vector2(-13, -1.5)
		bar.pivot_offset = Vector2(13, 1.5)
		bar.rotation_degrees = rot
		bar.color = Color.WHITE
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hitmarker_root.add_child(bar)

	# 4. Top-Center Match Status & Kill Streak Banner
	_match_status_label = Label.new()
	_match_status_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_match_status_label.offset_top = 12
	_match_status_label.offset_bottom = 44
	_match_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_match_status_label.add_theme_font_size_override("font_size", 22)
	_match_status_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_match_status_label.add_theme_constant_override("outline_size", 6)
	add_child(_match_status_label)

	_streak_label = Label.new()
	_streak_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_streak_label.offset_top = 56
	_streak_label.offset_bottom = 104
	_streak_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_streak_label.add_theme_font_size_override("font_size", 36)
	_streak_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.15))
	_streak_label.add_theme_color_override("font_outline_color", Color(0.55, 0.05, 0.0))
	_streak_label.add_theme_constant_override("outline_size", 10)
	_streak_label.visible = false
	add_child(_streak_label)

	# 5. Top-Right Compact Controls Legend & FPS Counter
	var controls := Label.new()
	controls.anchor_left = 1.0
	controls.anchor_right = 1.0
	controls.offset_left = -380
	controls.offset_right = -14
	controls.offset_top = 12
	controls.offset_bottom = 170
	controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	controls.add_theme_font_size_override("font_size", 14)
	controls.add_theme_color_override("font_color", Color(0.92, 0.94, 0.98, 0.78))
	controls.add_theme_color_override("font_outline_color", Color.BLACK)
	controls.add_theme_constant_override("outline_size", 4)
	controls.text = "LMB Fire  |  RMB Aim  |  Shift Sprint\nR Reload  |  G / MMB Grenade  |  Q Cycle Grenade\n1-0/-/= / Wheel Weapons  |  E Pickup  |  F Vehicle  |  V Cam\nTab Scoreboard  |  Esc Pause / Maps"
	add_child(controls)

	_fps_label = Label.new()
	_fps_label.anchor_left = 1.0
	_fps_label.anchor_right = 1.0
	_fps_label.offset_left = -160
	_fps_label.offset_right = -14
	_fps_label.offset_top = 98
	_fps_label.offset_bottom = 124
	_fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_fps_label.add_theme_font_size_override("font_size", 16)
	_fps_label.add_theme_color_override("font_color", Color(0.45, 1.0, 0.55, 0.92))
	_fps_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_fps_label.add_theme_constant_override("outline_size", 4)
	_fps_label.text = "FPS: --"
	add_child(_fps_label)

	# 6. Center Dead / Respawn Banner
	_dead_banner = Label.new()
	_dead_banner.set_anchors_preset(Control.PRESET_CENTER)
	_dead_banner.offset_left = -260
	_dead_banner.offset_right = 260
	_dead_banner.offset_top = -110
	_dead_banner.offset_bottom = -50
	_dead_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dead_banner.add_theme_font_size_override("font_size", 38)
	_dead_banner.add_theme_color_override("font_color", Color(1.0, 0.25, 0.2))
	_dead_banner.add_theme_color_override("font_outline_color", Color.BLACK)
	_dead_banner.add_theme_constant_override("outline_size", 10)
	_dead_banner.visible = false
	add_child(_dead_banner)

	# 7. Bottom-Center Health Bar
	var hp_bg := ColorRect.new()
	hp_bg.anchor_left = 0.5
	hp_bg.anchor_right = 0.5
	hp_bg.anchor_top = 1.0
	hp_bg.anchor_bottom = 1.0
	hp_bg.offset_left = -220
	hp_bg.offset_right = 220
	hp_bg.offset_top = -48
	hp_bg.offset_bottom = -16
	hp_bg.color = Color(0.12, 0.04, 0.04, 0.82)
	add_child(hp_bg)

	_health_fill = ColorRect.new()
	_health_fill.set_anchors_preset(Control.PRESET_FULL_RECT)
	_health_fill.color = Color(0.18, 0.9, 0.32, 0.95)
	hp_bg.add_child(_health_fill)

	_health_label = Label.new()
	_health_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_health_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_health_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_health_label.add_theme_font_size_override("font_size", 20)
	_health_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_health_label.add_theme_constant_override("outline_size", 6)
	hp_bg.add_child(_health_label)

	# 8. Bottom-Right Weapon, Ammo, Grenade & Hotbar Panel
	_weapon_panel = ColorRect.new()
	var w_panel := _weapon_panel
	w_panel.anchor_left = 1.0
	w_panel.anchor_right = 1.0
	w_panel.anchor_top = 1.0
	w_panel.anchor_bottom = 1.0
	w_panel.offset_left = -496
	w_panel.offset_right = -16
	w_panel.offset_top = -196
	w_panel.offset_bottom = -16
	w_panel.color = Color(0.05, 0.07, 0.11, 0.72)
	add_child(w_panel)

	_weapon_name_label = Label.new()
	_weapon_name_label.position = Vector2(16, 10)
	_weapon_name_label.size = Vector2(456, 32)
	_weapon_name_label.add_theme_font_size_override("font_size", 22)
	_weapon_name_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.25))
	w_panel.add_child(_weapon_name_label)

	_ammo_label = Label.new()
	_ammo_label.position = Vector2(16, 38)
	_ammo_label.size = Vector2(456, 44)
	_ammo_label.add_theme_font_size_override("font_size", 34)
	_ammo_label.add_theme_color_override("font_color", Color.WHITE)
	w_panel.add_child(_ammo_label)

	_reload_bar_bg = ColorRect.new()
	_reload_bar_bg.position = Vector2(16, 84)
	_reload_bar_bg.size = Vector2(448, 8)
	_reload_bar_bg.color = Color(0.2, 0.2, 0.25, 0.9)
	_reload_bar_bg.visible = false
	w_panel.add_child(_reload_bar_bg)

	_reload_bar_fill = ColorRect.new()
	_reload_bar_fill.set_anchors_preset(Control.PRESET_FULL_RECT)
	_reload_bar_fill.color = Color(1.0, 0.78, 0.15)
	_reload_bar_bg.add_child(_reload_bar_fill)

	_grenade_label = Label.new()
	_grenade_label.position = Vector2(16, 96)
	_grenade_label.size = Vector2(456, 24)
	_grenade_label.add_theme_font_size_override("font_size", 16)
	_grenade_label.add_theme_color_override("font_color", Color(0.5, 0.95, 1.0))
	w_panel.add_child(_grenade_label)

	_hotbar_label = RichTextLabel.new()
	_hotbar_label.bbcode_enabled = true
	_hotbar_label.scroll_active = false
	_hotbar_label.position = Vector2(16, 124)
	_hotbar_label.size = Vector2(456, 52)
	_hotbar_label.add_theme_font_size_override("normal_font_size", 14)
	w_panel.add_child(_hotbar_label)

	# 8b. Bottom-Right Vehicle Cockpit HUD Panel (replaces weapon panel while driving)
	_vehicle_panel = ColorRect.new()
	_vehicle_panel.anchor_left = 1.0
	_vehicle_panel.anchor_right = 1.0
	_vehicle_panel.anchor_top = 1.0
	_vehicle_panel.anchor_bottom = 1.0
	_vehicle_panel.offset_left = -520
	_vehicle_panel.offset_right = -16
	_vehicle_panel.offset_top = -208
	_vehicle_panel.offset_bottom = -16
	_vehicle_panel.color = Color(0.04, 0.07, 0.12, 0.80)
	_vehicle_panel.visible = false
	add_child(_vehicle_panel)

	_vehicle_name_label = Label.new()
	_vehicle_name_label.position = Vector2(16, 10)
	_vehicle_name_label.size = Vector2(472, 28)
	_vehicle_name_label.add_theme_font_size_override("font_size", 22)
	_vehicle_name_label.add_theme_color_override("font_color", Color(0.35, 0.92, 1.0))
	_vehicle_panel.add_child(_vehicle_name_label)

	var vhp_bg := ColorRect.new()
	vhp_bg.position = Vector2(16, 42)
	vhp_bg.size = Vector2(472, 24)
	vhp_bg.color = Color(0.10, 0.14, 0.20, 0.95)
	_vehicle_panel.add_child(vhp_bg)

	_vehicle_hp_fill = ColorRect.new()
	_vehicle_hp_fill.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vehicle_hp_fill.color = Color(0.22, 0.86, 1.0, 0.95)
	vhp_bg.add_child(_vehicle_hp_fill)

	_vehicle_hp_label = Label.new()
	_vehicle_hp_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vehicle_hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_vehicle_hp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_vehicle_hp_label.add_theme_font_size_override("font_size", 15)
	_vehicle_hp_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_vehicle_hp_label.add_theme_constant_override("outline_size", 4)
	vhp_bg.add_child(_vehicle_hp_label)

	_vehicle_speed_label = Label.new()
	_vehicle_speed_label.position = Vector2(16, 72)
	_vehicle_speed_label.size = Vector2(210, 34)
	_vehicle_speed_label.add_theme_font_size_override("font_size", 26)
	_vehicle_speed_label.add_theme_color_override("font_color", Color.WHITE)
	_vehicle_panel.add_child(_vehicle_speed_label)

	var boost_title := Label.new()
	boost_title.position = Vector2(236, 72)
	boost_title.size = Vector2(252, 16)
	boost_title.text = "TURBO [SHIFT]"
	boost_title.add_theme_font_size_override("font_size", 12)
	boost_title.add_theme_color_override("font_color", Color(1.0, 0.82, 0.28))
	_vehicle_panel.add_child(boost_title)

	var boost_bg := ColorRect.new()
	boost_bg.position = Vector2(236, 90)
	boost_bg.size = Vector2(252, 14)
	boost_bg.color = Color(0.14, 0.14, 0.18, 0.95)
	_vehicle_panel.add_child(boost_bg)

	_vehicle_boost_fill = ColorRect.new()
	_vehicle_boost_fill.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vehicle_boost_fill.color = Color(1.0, 0.72, 0.15, 0.95)
	boost_bg.add_child(_vehicle_boost_fill)

	_vehicle_weapon_label = Label.new()
	_vehicle_weapon_label.position = Vector2(16, 114)
	_vehicle_weapon_label.size = Vector2(472, 26)
	_vehicle_weapon_label.add_theme_font_size_override("font_size", 16)
	_vehicle_weapon_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.35))
	_vehicle_panel.add_child(_vehicle_weapon_label)

	_vehicle_controls_label = Label.new()
	_vehicle_controls_label.position = Vector2(16, 144)
	_vehicle_controls_label.size = Vector2(472, 42)
	_vehicle_controls_label.add_theme_font_size_override("font_size", 13)
	_vehicle_controls_label.add_theme_color_override("font_color", Color(0.78, 0.85, 0.94, 0.92))
	_vehicle_panel.add_child(_vehicle_controls_label)

	# 8c. Center-Bottom Nearby Vehicle Interaction Prompt
	_vehicle_prompt_label = Label.new()
	_vehicle_prompt_label.anchor_left = 0.5
	_vehicle_prompt_label.anchor_right = 0.5
	_vehicle_prompt_label.anchor_top = 1.0
	_vehicle_prompt_label.anchor_bottom = 1.0
	_vehicle_prompt_label.offset_left = -260
	_vehicle_prompt_label.offset_right = 260
	_vehicle_prompt_label.offset_top = -94
	_vehicle_prompt_label.offset_bottom = -60
	_vehicle_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_vehicle_prompt_label.add_theme_font_size_override("font_size", 20)
	_vehicle_prompt_label.add_theme_color_override("font_color", Color(0.35, 0.96, 1.0))
	_vehicle_prompt_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_vehicle_prompt_label.add_theme_constant_override("outline_size", 6)
	_vehicle_prompt_label.visible = false
	add_child(_vehicle_prompt_label)

	# 9. Bottom-Left Kill Feed
	_kill_feed_bg = ColorRect.new()
	_kill_feed_bg.anchor_top = 1.0
	_kill_feed_bg.anchor_bottom = 1.0
	_kill_feed_bg.offset_left = 16
	_kill_feed_bg.offset_right = 520
	_kill_feed_bg.offset_top = -250
	_kill_feed_bg.offset_bottom = -16
	_kill_feed_bg.color = Color(0.04, 0.05, 0.08, 0.62)
	_kill_feed_bg.modulate.a = 0.0
	add_child(_kill_feed_bg)

	_kill_feed = RichTextLabel.new()
	_kill_feed.bbcode_enabled = true
	_kill_feed.scroll_following = true
	_kill_feed.scroll_active = false
	_kill_feed.set_anchors_preset(Control.PRESET_FULL_RECT)
	_kill_feed.offset_left = 12
	_kill_feed.offset_right = -12
	_kill_feed.offset_top = 10
	_kill_feed.offset_bottom = -10
	_kill_feed.add_theme_font_size_override("normal_font_size", 15)
	_kill_feed_bg.add_child(_kill_feed)

	# 10. Tab Scoreboard / Game Over Overlay
	_scoreboard_bg = ColorRect.new()
	_scoreboard_bg.set_anchors_preset(Control.PRESET_CENTER)
	_scoreboard_bg.offset_left = -300
	_scoreboard_bg.offset_right = 300
	_scoreboard_bg.offset_top = -240
	_scoreboard_bg.offset_bottom = 240
	_scoreboard_bg.color = Color(0.04, 0.05, 0.09, 0.90)
	_scoreboard_bg.visible = false
	add_child(_scoreboard_bg)

	_scoreboard_text = RichTextLabel.new()
	_scoreboard_text.bbcode_enabled = true
	_scoreboard_text.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scoreboard_text.offset_left = 24
	_scoreboard_text.offset_right = -24
	_scoreboard_text.offset_top = 20
	_scoreboard_text.offset_bottom = -20
	_scoreboard_text.add_theme_font_size_override("normal_font_size", 20)
	_scoreboard_bg.add_child(_scoreboard_text)

	# 11. Top-Left Exploration Zone, Compass & Altitude Panel
	_zone_panel = ColorRect.new()
	_zone_panel.offset_left = 14
	_zone_panel.offset_right = 340
	_zone_panel.offset_top = 12
	_zone_panel.offset_bottom = 78
	_zone_panel.color = Color(0.04, 0.06, 0.10, 0.66)
	_zone_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_zone_panel)

	_zone_name_label = Label.new()
	_zone_name_label.position = Vector2(12, 8)
	_zone_name_label.size = Vector2(304, 28)
	_zone_name_label.add_theme_font_size_override("font_size", 19)
	_zone_name_label.add_theme_color_override("font_color", Color(0.45, 0.92, 1.0))
	_zone_name_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_zone_name_label.add_theme_constant_override("outline_size", 5)
	_zone_name_label.text = Game.active_outskirts_name
	_zone_panel.add_child(_zone_name_label)

	_zone_meta_label = Label.new()
	_zone_meta_label.position = Vector2(12, 36)
	_zone_meta_label.size = Vector2(304, 24)
	_zone_meta_label.add_theme_font_size_override("font_size", 14)
	_zone_meta_label.add_theme_color_override("font_color", Color(0.88, 0.92, 0.98, 0.9))
	_zone_meta_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_zone_meta_label.add_theme_constant_override("outline_size", 4)
	_zone_meta_label.text = "N 0°  |  ALT +0m  |  0/10 Explored"
	_zone_panel.add_child(_zone_meta_label)

	# 12. Landmark Discovery Toast Banner
	_discovery_banner = Label.new()
	_discovery_banner.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_discovery_banner.offset_top = 108
	_discovery_banner.offset_bottom = 144
	_discovery_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_discovery_banner.add_theme_font_size_override("font_size", 28)
	_discovery_banner.add_theme_color_override("font_color", Color(0.42, 0.95, 1.0))
	_discovery_banner.add_theme_color_override("font_outline_color", Color.BLACK)
	_discovery_banner.add_theme_constant_override("outline_size", 8)
	_discovery_banner.visible = false
	add_child(_discovery_banner)

	_discovery_sub_label = Label.new()
	_discovery_sub_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_discovery_sub_label.offset_top = 144
	_discovery_sub_label.offset_bottom = 172
	_discovery_sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_discovery_sub_label.add_theme_font_size_override("font_size", 16)
	_discovery_sub_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.35))
	_discovery_sub_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_discovery_sub_label.add_theme_constant_override("outline_size", 5)
	_discovery_sub_label.visible = false
	add_child(_discovery_sub_label)

	# 13. Esc Pause & Quick Map Switch Overlay
	_build_pause_menu()

func _build_pause_menu() -> void:
	_pause_panel = PanelContainer.new()
	_pause_panel.set_anchors_preset(Control.PRESET_CENTER)
	_pause_panel.offset_left = -220
	_pause_panel.offset_right = 220
	_pause_panel.offset_top = -175
	_pause_panel.offset_bottom = 175
	_pause_panel.visible = false
	_pause_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.10, 0.92)
	sb.border_color = Color(0.35, 0.78, 1.0, 0.75)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(18)
	_pause_panel.add_theme_stylebox_override("panel", sb)
	add_child(_pause_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_pause_panel.add_child(vbox)

	var title := Label.new()
	title.text = "PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.25))
	vbox.add_child(title)

	_pause_map_label = Label.new()
	var active_info := Game.get_active_map_info()
	_pause_map_label.text = "Map: %s" % active_info["name"]
	_pause_map_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause_map_label.add_theme_font_size_override("font_size", 15)
	_pause_map_label.add_theme_color_override("font_color", active_info["accent"])
	vbox.add_child(_pause_map_label)

	var resume_btn := Button.new()
	resume_btn.text = "Resume Match"
	resume_btn.custom_minimum_size = Vector2(0, 40)
	resume_btn.add_theme_font_size_override("font_size", 17)
	resume_btn.pressed.connect(func(): Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)
	vbox.add_child(resume_btn)

	if Game.is_offline_solo:
		var switch_lbl := Label.new()
		switch_lbl.text = "Switch Arena Map"
		switch_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		switch_lbl.add_theme_font_size_override("font_size", 14)
		switch_lbl.add_theme_color_override("font_color", Color(0.78, 0.84, 0.94))
		vbox.add_child(switch_lbl)

		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 8)
		vbox.add_child(grid)

		for mid in MapDB.get_map_ids():
			var minfo := MapDB.get_map(mid)
			var mbtn := Button.new()
			mbtn.text = minfo["name"]
			mbtn.custom_minimum_size = Vector2(180, 34)
			mbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			mbtn.disabled = (mid == Game.active_map_id)
			if mid == Game.active_map_id:
				mbtn.text = "%s (Active)" % minfo["short_name"]
			mbtn.pressed.connect(func(): Game.switch_map.call_deferred(mid))
			grid.add_child(mbtn)

	var menu_btn := Button.new()
	menu_btn.text = "Return to Main Menu"
	menu_btn.custom_minimum_size = Vector2(0, 38)
	menu_btn.pressed.connect(func(): Game.return_to_menu.call_deferred())
	vbox.add_child(menu_btn)

func _make_rect(parent: Node, pos: Vector2, sz: Vector2, col: Color) -> ColorRect:
	var r := ColorRect.new()
	r.position = pos
	r.size = sz
	r.color = col
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r

func set_reticule_state(state: String) -> void:
	_reticule_state = state

func _physics_process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return

	# Health bar (dirty-checked string)
	var hp_ratio := clampf(player.health / Game.max_health, 0.0, 1.0)
	_health_fill.anchor_right = hp_ratio
	if hp_ratio > 0.55:
		_health_fill.color = Color(0.18, 0.9, 0.32, 0.95)
	elif hp_ratio > 0.25:
		_health_fill.color = Color(1.0, 0.72, 0.12, 0.95)
	else:
		_health_fill.color = Color(1.0, 0.16, 0.14, 0.95)
	var hp_txt := "HP  %d / %d" % [maxi(int(ceil(player.health)), 0), int(Game.max_health)]
	if hp_txt != _cached_health_text:
		_cached_health_text = hp_txt
		_health_label.text = hp_txt

	# Dead banner
	if player.dead:
		_dead_banner.visible = true
		if Game.active_game_type == Game.GAME_TYPES.DEATH_MATCH:
			_dead_banner.text = "ELIMINATED! Respawning in %.1fs..." % maxf(player.respawn_timer, 0.0)
		else:
			_dead_banner.text = "ELIMINATED! Waiting for round end..."
	else:
		_dead_banner.visible = false

	# Pause menu visibility (toggled when Esc releases mouse cursor)
	if _pause_panel != null:
		_pause_panel.visible = (Input.mouse_mode != Input.MOUSE_MODE_CAPTURED)

	# Dynamic Crosshair position & color
	_crosshair_root.visible = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not player.dead
	var gap := 7.0 + player_controller.crosshair_spread
	_ch_top.position = Vector2(-1.5, -gap - 11.0)
	_ch_bottom.position = Vector2(-1.5, gap)
	_ch_left.position = Vector2(-gap - 11.0, -1.5)
	_ch_right.position = Vector2(gap, -1.5)
	var c: Color = RETICULE_COLORS.get(_reticule_state, Color.WHITE)
	if c != _last_reticule_color:
		_last_reticule_color = c
		_ch_dot.color = c
		_ch_top.color = c
		_ch_bottom.color = c
		_ch_left.color = c
		_ch_right.color = c

	# Hitmarker fade
	if _hitmarker_timer > 0.0:
		_hitmarker_timer -= delta
		_hitmarker_root.visible = _hitmarker_timer > 0.0

	# Damage flash fade
	if _damage_flash_alpha > 0.0:
		_damage_flash_alpha = maxf(_damage_flash_alpha - delta * 1.4, 0.0)
		_damage_flash.color.a = _damage_flash_alpha

	# Vehicle vs Infantry HUD Panel toggle
	var driving := player.in_vehicle and player.current_vehicle != null and is_instance_valid(player.current_vehicle)
	if _weapon_panel != null:
		_weapon_panel.visible = not driving
	if _vehicle_panel != null:
		_vehicle_panel.visible = driving
	if _vehicle_prompt_label != null:
		var nv := player_controller.nearby_vehicle
		if not driving and not player.dead and nv != null and is_instance_valid(nv) and not nv.destroyed and not nv.is_occupied():
			_vehicle_prompt_label.visible = true
			_vehicle_prompt_label.text = "[%s] Enter %s  (%d / %d HP)" % [Game.vehicle_key, nv.spec["name"], int(ceil(nv.hp)), int(nv.max_hp)]
		else:
			_vehicle_prompt_label.visible = false

	if driving:
		var v: Vehicle = player.current_vehicle
		var vspec: Dictionary = v.spec
		_vehicle_name_label.text = "%s  •  %s" % [vspec["name"].to_upper(), vspec["role"]]
		_vehicle_name_label.add_theme_color_override("font_color", vspec["accent"].lerp(Color.WHITE, 0.35))
		var vhp_ratio := clampf(v.hp / maxf(v.max_hp, 1.0), 0.0, 1.0)
		_vehicle_hp_fill.anchor_right = vhp_ratio
		if vhp_ratio > 0.5:
			_vehicle_hp_fill.color = Color(0.22, 0.86, 1.0, 0.95)
		elif vhp_ratio > 0.25:
			_vehicle_hp_fill.color = Color(1.0, 0.72, 0.14, 0.95)
		else:
			_vehicle_hp_fill.color = Color(1.0, 0.18, 0.14, 0.95)
		_vehicle_hp_label.text = "VEHICLE ARMOR  %d / %d" % [maxi(int(ceil(v.hp)), 0), int(v.max_hp)]
		var kmh := int(round(v.velocity.length() * 3.6))
		_vehicle_speed_label.text = "%d KM/H" % kmh
		_vehicle_boost_fill.anchor_right = clampf(v.boost / maxf(v.max_boost, 1.0), 0.0, 1.0)
		_vehicle_boost_fill.color = Color(0.25, 0.95, 1.0, 0.95) if v.is_boosting else Color(1.0, 0.72, 0.15, 0.95)
		var pw: Dictionary = vspec["primary_weapon"]
		var sw: Dictionary = vspec["secondary_weapon"]
		var p_ready := "READY" if v.primary_cooldown <= 0.05 else "%.1fs" % v.primary_cooldown
		_vehicle_weapon_label.text = "LMB: %s [%s]   |   RMB: %s" % [pw["name"], p_ready, sw["name"]]
		_vehicle_controls_label.text = "WASD Drive  |  Space %s  |  V Cam  |  [%s] Exit Vehicle" % [vspec.get("space_label", "Brake"), Game.vehicle_key]

	# Weapon, Ammo & Reload display (dirty-checked)
	var spec := WeaponDB.get_weapon(player.equipped_weapon)
	var wname := "[%s] %s" % [WeaponDB.get_weapon_key_label(player.equipped_weapon), spec["name"]]
	if wname != _cached_weapon_name:
		_cached_weapon_name = wname
		_weapon_name_label.text = wname

	if player.is_reloading:
		if _cached_ammo_text != "RELOADING...":
			_cached_ammo_text = "RELOADING..."
			_ammo_label.text = _cached_ammo_text
		_reload_bar_bg.visible = true
		var prog := clampf(1.0 - (player.reload_time_left / maxf(spec["reload_time"], 0.01)), 0.0, 1.0)
		_reload_bar_fill.anchor_right = prog
	else:
		_reload_bar_bg.visible = false
		var st: Dictionary = player.owned_weapons.get(player.equipped_weapon, {"mag": 0, "reserve": 0})
		var ammo_txt := "%d  /  %d" % [st["mag"], st["reserve"]]
		if ammo_txt != _cached_ammo_text:
			_cached_ammo_text = ammo_txt
			_ammo_label.text = ammo_txt

	# Grenades display (dirty-checked)
	var gspec := WeaponDB.get_grenade(player.active_grenade)
	var gcount: int = player.grenades.get(player.active_grenade, 0)
	var gtxt := "[G] %s x%d   |   [Q] Switch Type" % [gspec["name"], gcount]
	if gtxt != _cached_grenade_text:
		_cached_grenade_text = gtxt
		_grenade_label.text = gtxt

	# 2-row 12-weapon hotbar — only re-parses BBCode when equipped/owned weapons change!
	var owned_mask := 0
	for k in player.owned_weapons.keys():
		owned_mask |= (1 << int(k))
	var hb_key := "%d|%d" % [player.equipped_weapon, owned_mask]
	if hb_key != _cached_hotbar_key:
		_cached_hotbar_key = hb_key
		var hb := ""
		var wcount := WeaponDB.get_weapon_count()
		for wid in range(wcount):
			if wid == 6:
				hb += "\n"
			var wshort: String = WeaponDB.get_weapon(wid)["short_name"]
			var klabel := WeaponDB.get_weapon_key_label(wid)
			if wid == player.equipped_weapon:
				hb += "[b][color=#ffdd44][%s:%s][/color][/b] " % [klabel, wshort]
			elif player.owned_weapons.has(wid):
				hb += "[color=#d0d8e8]%s:%s[/color] " % [klabel, wshort]
			else:
				hb += "[color=#555b66]%s:%s[/color] " % [klabel, wshort]
		_hotbar_label.text = hb

	# Kill streak banner decay
	if _streak_timer > 0.0:
		_streak_timer -= delta
		_streak_label.visible = _streak_timer > 0.0

	# Kill feed fade
	if _kill_feed_timer > 0.0:
		_kill_feed_timer -= delta
		_kill_feed_bg.modulate.a = lerpf(_kill_feed_bg.modulate.a, 1.0, minf(delta * 8.0, 1.0))
	elif _kill_feed_bg.modulate.a > 0.005:
		_kill_feed_bg.modulate.a = lerpf(_kill_feed_bg.modulate.a, 0.0, minf(delta * 4.0, 1.0))

	# Discovery toast fade (smooth every frame only while active)
	if _discovery_timer > 0.0:
		_discovery_timer -= delta
		if _discovery_timer <= 0.0:
			_discovery_banner.visible = false
			_discovery_sub_label.visible = false
		elif _discovery_timer < 0.7:
			var a := clampf(_discovery_timer / 0.7, 0.0, 1.0)
			_discovery_banner.modulate.a = a
			_discovery_sub_label.modulate.a = a

	# FPS counter (2 Hz)
	_fps_timer += delta
	if _fps_timer >= 0.4:
		_fps_timer = 0.0
		if _fps_label != null:
			_fps_label.text = "FPS: %d" % Engine.get_frames_per_second()

	# Throttled 10 Hz updates: match status, terrain altitude/compass/landmarks, and scoreboard
	_hud_slow_timer += delta
	var is_over := Game.globalstate != null and Game.globalstate.is_game_over
	var show_board := Input.is_action_pressed(&"cycle_selection") or is_over
	if not show_board and _scoreboard_bg.visible:
		_scoreboard_bg.visible = false

	if _hud_slow_timer >= 0.1:
		_hud_slow_timer = 0.0
		var status_txt := ""
		var map_label: String = Game.get_active_map_info()["name"].to_upper()
		if Game.active_game_type == Game.GAME_TYPES.DEATH_MATCH:
			status_txt = "%s  •  DEATHMATCH (First to %d)  |  Your Kills: %d" % [map_label, Game.max_score, player.score]
		else:
			var alive := 0
			if Game.players != null:
				for p in Game.players.get_children():
					if p is Player and not p.dead:
						alive += 1
			status_txt = "%s  •  BATTLE ROYALE  |  Alive: %d  |  Your Kills: %d" % [map_label, alive, player.score]
		if status_txt != _cached_match_status:
			_cached_match_status = status_txt
			_match_status_label.text = status_txt

		_update_exploration_hud()

		if show_board:
			_populate_scoreboard(is_over)
			_scoreboard_bg.visible = true

func _on_hit_confirmed(shooter_id: int, target_id: int, _damage: float, is_crit: bool, killed: bool) -> void:
	if player == null or shooter_id != player.peer_id or target_id == player.peer_id:
		return
	_hitmarker_timer = 0.22 if killed else 0.13
	_hitmarker_root.visible = true
	var col := Color(1.0, 0.15, 0.15) if killed else (Color(1.0, 0.9, 0.15) if is_crit else Color.WHITE)
	_hitmarker_root.scale = Vector2.ONE * (1.45 if killed else (1.2 if is_crit else 1.0))
	for child in _hitmarker_root.get_children():
		if child is ColorRect:
			child.color = col
	SoundFX.play_2d(self, "hitmarker", -5.0, 0.06)

func _on_player_hurt(hit_id: int, _from_id: int, damage: float, _is_crit: bool) -> void:
	if player != null and hit_id == player.peer_id:
		_damage_flash_alpha = clampf(_damage_flash_alpha + damage * 0.008, 0.15, 0.42)

func _on_player_died(killed_id: int, killer_id: int, weapon_name: String) -> void:
	var killed := Game.get_player_name(killed_id)
	var killer := Game.get_player_name(killer_id)
	if killed_id == killer_id:
		_kill_feed.append_text("[b][color=#ffaa44]%s[/color][/b] blew themselves up with [color=#ffdd55][%s][/color]!\n" % [killed, weapon_name])
	else:
		_kill_feed.append_text(KILL_FEED_SAYINGS.pick_random() % [killer, killed, weapon_name])
	_kill_feed_timer = KILL_FEED_DURATION

	if player != null and killer_id == player.peer_id and killed_id != player.peer_id:
		var now := Time.get_ticks_msec() / 1000.0
		if now - _last_kill_time <= 6.5:
			_kill_streak += 1
		else:
			_kill_streak = 1
		_last_kill_time = now
		if _kill_streak >= 2:
			var titles := ["", "", "DOUBLE KILL!", "TRIPLE KILL!", "MEGA CHAOS!", "UNSTOPPABLE!", "GODLIKE MAYHEM!"]
			_streak_label.text = titles[mini(_kill_streak, titles.size() - 1)]
			_streak_timer = 2.6
			_streak_label.visible = true

func _update_exploration_hud() -> void:
	if _zone_name_label == null or _zone_meta_label == null:
		return

	var pos := player.global_position
	var ground_y := Game.get_terrain_height(pos)
	var alt := maxi(int(round(pos.y - ground_y)), 0)

	# Cardinal heading (N = -Z, E = +X, S = +Z, W = -X)
	var fwd := -player.global_transform.basis.z
	var deg := fposmod(rad_to_deg(atan2(fwd.x, -fwd.z)), 360.0)
	var dirs := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	var cardinal: String = dirs[int(floor((deg + 22.5) / 45.0)) % 8]

	var lm := Game.get_landmark_at(pos)
	var total_lms := Game.map_landmarks.size()
	if not lm.is_empty():
		var lm_id: String = lm["id"]
		if _current_landmark_id != lm_id:
			_zone_name_label.text = lm["name"]
			_zone_name_label.add_theme_color_override("font_color", Color(0.45, 0.92, 1.0))
			_current_landmark_id = lm_id
		if not player.spawning and not player.dead and not _discovered_landmarks.has(lm_id):
			_discovered_landmarks[lm_id] = true
			var count := _discovered_landmarks.size()
			if total_lms > 0 and count >= total_lms:
				_discovery_banner.text = "ALL %d LANDMARKS EXPLORED!" % total_lms
				_discovery_sub_label.text = "%s  —  %s" % [lm["name"], lm["subtitle"]]
			else:
				_discovery_banner.text = "DISCOVERED: %s" % lm["name"]
				_discovery_sub_label.text = "%s  •  %d / %d Landmarks" % [lm["subtitle"], count, total_lms]
			_discovery_timer = 3.2
			_discovery_banner.visible = true
			_discovery_sub_label.visible = true
			_discovery_banner.modulate.a = 1.0
			_discovery_sub_label.modulate.a = 1.0
			SoundFX.play_2d(self, "pickup", -6.0, 0.04)
	elif _current_landmark_id != "__outskirts__":
		_current_landmark_id = "__outskirts__"
		_zone_name_label.text = Game.active_outskirts_name
		_zone_name_label.add_theme_color_override("font_color", Color(0.82, 0.86, 0.92))

	var alt_str := "ALT +%dm" % alt if alt >= 2 else "GROUND"
	_zone_meta_label.text = "%s %03d°  |  %s  |  %d/%d Landmarks" % [cardinal, int(round(deg)) % 360, alt_str, _discovered_landmarks.size(), total_lms]

func _populate_scoreboard(is_over: bool) -> void:
	_scoreboard_text.clear()
	var map_name: String = Game.get_active_map_info()["name"].to_upper()
	if is_over:
		_scoreboard_text.append_text("[center][b][color=#ffdd44][font_size=30]MATCH OVER![/font_size][/color][/b]\n[color=#a8b8d0][font_size=16]%s[/font_size][/color][/center]\n\n" % map_name)
	else:
		_scoreboard_text.append_text("[center][b][color=#66d9ff][font_size=26]SCOREBOARD[/font_size][/color][/b]\n[color=#a8b8d0][font_size=16]%s[/font_size][/color][/center]\n\n" % map_name)

	if Game.players == null:
		return
	var list: Array = []
	for p in Game.players.get_children():
		if p is Player:
			list.append(p)
	list.sort_custom(func(a, b): return a.score > b.score)
	for idx in range(list.size()):
		var p: Player = list[idx]
		var tag := " [color=#55ff88](YOU)[/color]" if p == player else ""
		var status := " [color=#888888][DEAD][/color]" if p.dead else ""
		_scoreboard_text.append_text("[b]%d.[/b] [color=#ff8866]%s[/color]%s%s  —  [b]%d[/b] kills\n" % [idx + 1, p.peer_name, tag, status, p.score])
