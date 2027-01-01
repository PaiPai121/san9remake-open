class_name MapView
extends Node2D
## The main strategy map: original terrain, buildings and camera.
## Reads GameState; reports clicks through signals and never changes state.

signal city_clicked(city_id: int, point: Vector2)
signal facility_clicked(facility_id: int, point: Vector2)
signal army_clicked(army_id: int, point: Vector2)
signal overlapping_objects_clicked(candidates: Array[int], point: Vector2, compact: bool)
signal map_held(point: Vector2)
var map_target_ids: Callable
var sortie_marker_selection: Callable
var is_construction_picker_open: Callable
var exploration_targets: Callable
signal empty_clicked(cell: Vector2i)
signal exploration_region_clicked(id: int)
signal view_changed
signal hover_changed(refresh_values: bool)

const WindowPlayback := preload("res://presentation/desktop_window.gd")
const BuildingTypes = preload("res://core/sim/path_costs.gd")
const MAP_INFO := "res://imported/map/map.json"
const CAMPAIGN_MAP := "res://imported/campaigns/%s-%s.json"
const BUILDING_RULES := "res://imported/map/buildings.json"
const WATER := "res://imported/map/water.json"
const LAND := "res://imported/map/land/%d/%d_%d.png"
const SPRITES := "res://imported/sprites/map/%d.png"
const UNIT_SPRITES := "res://imported/sprites/unit/%d.png"
const CURSORS := "res://assets/original/cursors/"
const COMBAT_ART := "res://imported/sprites/combat/"
const REGION_ART := "res://imported/map/region-"
const ACTOR_COLOR_SHADER := preload("res://presentation/map/selection.gdshader")
const MOVEMENT_SHADER := preload("res://presentation/map/movement_marker.gdshader")
const WATER_SHADER := preload("res://presentation/map/water_glint.gdshader")
const PALETTE_SHADER := preload("res://presentation/map/map_palette_sprite.gdshader")
const MapBackdropSprite := preload("res://presentation/map/map_backdrop_sprite.gd")
const OriginalAudio = preload("res://scripts/original/audio_data.gd")
const ArmyArtClass := preload("res://presentation/map/army_art.gd")
const ArmyBattleEffects := preload("res://presentation/map/army_battle_effects.gd")
const ArmyMarchEffects := preload("res://presentation/map/army_march_effects.gd")
const ArmyGeometry := preload("res://core/sim/army_geometry.gd")
const Construction := preload("res://core/commands/construction.gd")
const CombatStats := preload("res://core/rules/combat_stats.gd")
const Terrain := preload("res://core/data/campaign_terrain.gd")
const MapSpeech := preload("res://presentation/map/map_speech.gd")
const SiegeEffects := preload("res://presentation/map/siege_effects.gd")
const ArmyDefinitions := preload("res://core/data/army_definitions.gd")
const FieldAdvanceOrder := preload("res://core/commands/field_advance_order.gd")
const Vision := preload("res://core/rules/companion_vision.gd")
const ImperialCourt := preload("res://core/sim/imperial_court.gd")
const Transport := preload("res://core/commands/troop_transport.gd")
const Boundaries := preload("res://presentation/map/map_boundaries.gd")
const Military := preload("res://scripts/original/military_data.gd")

## Original edge-scroll zone width, in screen pixels.
const EDGE := 32
const EDGE_SCROLL_PIXELS := 160
const EDGE_SCROLL_INTERVAL_MS := 100
const EDGE_SCROLL_START_PAUSE_MS := 300
const LAND_PREFETCH := 192
# One recently crossed row or column, at most four 1024² RGBA textures.
const LAND_REUSE_LIMIT := 4
const ARMY_LABEL_OFFSET := Vector2i(0, -44)
const SHIP_WAKE_FRAME_MS := 125
const SHIP_WAKE_STRENGTH := 83
const STATUS_FRAME_MS := 125
const STATUS_DRAW_OFFSET := 40000
const CITY_AREA_FRAME_MS := 125
const CITY_AREA_DRAW_OFFSET := 30032
const TACTIC_FRAME_MS := 100
const PIT_TRAP_GRAPHIC := 5629

class OutlineRun:
	var cell: Vector2i
	var locations: Vector2i
	var sprites: Array[Sprite2D] = []

	func _init(actor: Dictionary) -> void:
		cell = actor["flat_cell"]
		locations = actor["sight_locations"]


class FormationOutline:
	var runs: Array[OutlineRun] = []
	var origins := Rect2()


class StatusIcon:
	var sprite: Sprite2D
	var status: int
	var kind: int
	var offset: Vector2i
	var frames: PackedInt32Array
	var sequence_index := 0
	var last_frame_at := -1

class CityAreaMarker:
	var sprite: Sprite2D
	var size: int
	var offset: Vector2i
	var last_frame_at := -1

var geometry: MapGeometry
var state: GameState
var camera := Camera2D.new()
var selected_city := -1
var _previewed_object := -1
var _hovered_object := -1
var _fog_active := false
var _fog_visible := {}
var _siege_values := {}
var _site_observers := {}

var _art: BuildingArt
var _land_layer := Node2D.new()
var _ground_layer := Node2D.new()  # building parts drawn flat under the water
var _water_layer := preload("res://presentation/map/water_layer.gd").new()
var _boundaries := Boundaries.new()
var _sprite_layer := Node2D.new()
var _tactic_effects: Dictionary[Sprite2D, int] = {}
var _tactic_effect_material := SiegeEffects.rgb555_material(256, true)
const SABOTAGE_OFFSETS := [
	[Vector2i(-79, -35), Vector2i(-162, -116), Vector2i(60, -63), Vector2i(90, -83),
		Vector2i(-57, -48), Vector2i(-68, -173), Vector2i(26, -127)],
	[Vector2i(39, -100), Vector2i(-3, -107), Vector2i(-64, -119), Vector2i(-91, -85), Vector2i(-45, -85)],
	[Vector2i(14, -143), Vector2i(-54, -86)],
	[Vector2i(-9, -95), Vector2i(-58, -98)],
	[Vector2i(32, -120), Vector2i(-23, -128), Vector2i(-71, -68)],
	[Vector2i(26, -77), Vector2i(-32, -139), Vector2i(-101, -129)],
]
var _covert_sprites: Array[Sprite2D] = []
var _covert_interval_ms: int
var _covert_last_ms: int
var _covert_pause_ms := 0
var siege_effects := SiegeEffects.new()
var _combat_effect_art: Dictionary
var _combat_textures := {}
var _label_layer := Node2D.new()
var _labels: Dictionary = {}  # city id -> BuildingLabel
var _facility_labels: Dictionary = {}
var _imperial_label: BuildingLabel
var _army_labels: Dictionary = {}
var _buildings_flash_due := 0
var _armies_flash_due := 0
var _all_labels: Array[BuildingLabel] = []
var _label_rules: Dictionary
var _label_text_materials: Array[ShaderMaterial]
var font := OriginalFont.new()
var _water_frame := 0
var _water_material := ShaderMaterial.new()
var _keyed_material := ShaderMaterial.new()
var _palette_material := ShaderMaterial.new()
var _building_fog_material := _actor_color_material(0xf7842108)
var _building_selection_material := _actor_color_material(0xf5fbde08)
var _order_target_material := _actor_color_material(0xf3ffff08)
var _order_targets: Array[int] = []
# Original G_Marker target icons read from the protected source bundle.
var _sortie_marker_layer := Node2D.new()
var _sortie_marker_art: Dictionary = {}
var _sortie_marker_ids: Array[int] = []
var _sortie_marker_force := -1
var _sortie_marker_loaded := false
var _sortie_marker_last_tick := -1
var _movement_material := ShaderMaterial.new()
var _ship_wake_material := SiegeEffects.rgb555_material(SHIP_WAKE_STRENGTH, true)
# Only revisit a group when at least one sprite can advance. A new sprite
# needs its first clock sample immediately, even within an existing interval.
var _flags_due := 0
var _guards_due := 0
var _emissions_due := 0
var _flag_sprites: Dictionary[Sprite2D, int] = {}  # Last refresh of each flag body and emblem.
var _garrison_guards: Dictionary[Sprite2D, int] = {}
var _has_garrison: Dictionary[int, bool] = {}
var _building_emissions: Dictionary[Sprite2D, int] = {}
var _building_emission_masks: Dictionary[int, int] = {}
var _garrison_engagements: Dictionary[int, bool] = {}
var _status_icons: Dictionary[int, StatusIcon] = {}
var _status_icons_due := 0
var _tactic_status: Dictionary[int, int] = {}
var _half_additive_material := SiegeEffects.rgb555_material(128, true)
var _city_area_markers: Dictionary[int, CityAreaMarker] = {}
var _city_markers_due := 0
var _city_area_material := SiegeEffects.rgb555_material(72, true)
var _rng := RandomNumberGenerator.new()
var _water_frame_ms := 200
var _water_frames := 6
var _water_last_tick := -1
var _textures: Dictionary = {}  # graphic id -> Texture2D
var _body_sprites: Dictionary = {}  # military id -> Array[MapBackdropSprite]
var _building_nodes: Dictionary = {}  # military id -> original building parts
var _hidden_sites: Dictionary[int, bool] = {}  # demolition shown before the day's state is committed
var _building_signatures: Dictionary = {}
var _pick_bounds: Dictionary[int, Rect2] = {}
var _pick_cells: Dictionary[Vector2i, Array] = {}
const CAPTURE_CELL := 512.0
var _capture_cells: Dictionary[Vector2i, Array] = {}
var _capture_area := Rect2i()
var _capture_extent := Vector2.ZERO
var _bounds: Rect2i
var _season := -1
var _land_chunk_size: int
var _land_available: Dictionary[Vector2i, bool] = {}
var _land_chunks: Dictionary[Vector2i, Sprite2D] = {}
var _recent_land: Dictionary[Vector2i, Texture2D] = {}
var _visible_land_bounds: Rect2i
var _resident_land_bounds: Rect2i
var _previous_view: Vector2
var _prefetch_land: Array[Vector2i] = []
var _land_job: LandDecode
var _web_land_job: JavaScriptObject
var _web_land_chunk: Vector2i
var _season_jobs: Dictionary[Vector2i, LandDecode] = {}
var _season_pending: Array[Vector2i] = []
var _season_decode: JavaScriptObject
var _season_textures: Dictionary[Vector2i, Texture2D] = {}


class LandDecode:
	var chunk: Vector2i
	var image: Image
	var task: int

	func _init(cell: Vector2i, season: int) -> void:
		chunk = cell
		var path := LAND % [season, cell.x, cell.y]
		task = WorkerThreadPool.add_task(func() -> void: image = OriginalImage.load_png(path))

	func finish() -> Image:
		WorkerThreadPool.wait_for_task_completion(task)
		return image


var _preview_land: San9MapCompositor
var _cursor_direction := -1
var _cursor_pressed := false
const TOUCH_SLOP := 12.0
const TOUCH_HOLD_MS := 550
var _touch_origin := Vector2.INF
var _touch_index := -1
var _touch_camera := Vector2.ZERO
var _touch_time := 0
var touch_panning := false
var _map_release_pending := false
var _army_press_point := Vector2.INF
var _army_press_button := MOUSE_BUTTON_NONE
var _army_press_touch := false
var _pressed_armies: Array[int] = []
var _next_edge_scroll_at := 0
var _first_edge_scroll_at := -1
var _edge_scroll_repeating := false
# Web reports the canvas origin until the browser delivers mouse movement.
var _edge_pointer_ready := not OS.has_feature("web")
var window_focused: bool:
	get:
		return WindowPlayback.focused
var pointer_active: bool:
	get:
		return window_focused and WindowPlayback.pointer_inside
var _cursor_hotspots: Dictionary = {}
var _cursor_textures: Dictionary[int, Texture2D] = {}
var _army_art: ArmyArtClass
var _unit_animation_rules: Dictionary
var _terrain: RefCounted
var _sprites_by_army: Dictionary[int, Array] = {}
var _army_pick_bounds: Dictionary[int, Rect2] = {}
var _army_animation: Array[Dictionary] = []
var _army_frames_due := 0
var _actors_by_army: Dictionary[int, Array] = {}
var _formation_outlines: Dictionary[int, FormationOutline] = {}
var _army_outlines := Sprite2D.new()
var _army_textures: Dictionary = {}
var _largest_unit_frame := Vector2.ZERO
var _movement_textures: Dictionary[String, Texture2D] = {}
var _ship_wakes: Dictionary[int, Sprite2D] = {}
var _ship_wakes_due := 0
var _army_motion := {}
var _execution_engagements: Dictionary[int, bool] = {}
var _presented_army_engagements: Dictionary[int, bool] = {}
var army_battle_effects: ArmyBattleEffects
var army_march_effects: ArmyMarchEffects
var _execution_playback_paused := false
var _render_headings := {}
var _attack_headings: Dictionary[int, int] = {}
var _construction_preview := Node2D.new()
var _construction_cursor := Node2D.new()
var _construction_preview_type := -1
var _order_route := Node2D.new()
var _order_route_cells := PackedInt32Array()
var _route_centers := PackedVector2Array()
var _route_positions: Dictionary[int, Vector2] = {}
var _visible_route_cells := PackedInt32Array()
var _order_route_texture: Texture2D
var _order_route_material := SiegeEffects.rgb555_material(192, true)
var _construction_preview_material := SiegeEffects.rgb555_material(96)
var _construction_eligible_material := SiegeEffects.rgb555_material(192)
var _order_route_last_tick := -1
var _order_waypoint := Sprite2D.new()
var _order_waypoint_last_tick := -1
var _region_darken := Node2D.new()
var _order_terrain_dim := false
var _region_overlay := Node2D.new()
var _hidden_region_names: PackedByteArray
var _region_variants: PackedByteArray
var _region_mesh: Texture2D
var _region_targets: Array[int] = []
var _region_hover := -1
var _region_view := Rect2()
var speech := MapSpeech.new()


func setup(game_state: GameState) -> void:
	state = game_state
	var nationwide := bool(CampaignLoader.campaign_definition(state.campaign_id).get("nationwide", false))
	var map_path := CAMPAIGN_MAP % [state.campaign_id, "map"] if nationwide else MAP_INFO
	var water_path := CAMPAIGN_MAP % [state.campaign_id, "water"] if nationwide else WATER
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(map_path))
	geometry = MapGeometry.new(info)
	_art = BuildingArt.new(JSON.parse_string(FileAccess.get_file_as_string(BUILDING_RULES)))
	army_battle_effects = ArmyBattleEffects.new(_sprite_layer, _art)
	_keyed_material.shader = preload("res://presentation/map/keyed_sprite.gdshader")
	_boundaries.material = _keyed_material
	army_march_effects = ArmyMarchEffects.new(_sprite_layer, _art, _unit_texture, _keyed_material)
	siege_effects.projectile_material = _keyed_material
	siege_effects.attack_pose_advanced.connect(_advance_attack_pose)
	_palette_material.shader = PALETTE_SHADER
	_movement_material.shader = MOVEMENT_SHADER
	var rect: Array = info["campaign_pixel_rect"]
	_bounds = Rect2i(int(rect[0]), int(rect[1]), int(rect[2]), int(rect[3]))
	_load_cursor_hotspots()

	_boundaries.hide()
	for layer in [_land_layer, _ground_layer, _water_layer, _boundaries, _order_route, _sprite_layer, _sortie_marker_layer, _label_layer]:
		add_child(layer)
	_order_waypoint.centered = false
	_order_waypoint.material = _keyed_material
	_order_waypoint.hframes = 4
	_order_waypoint.set_meta("draw_order", 0)
	_order_waypoint.hide()
	_sprite_layer.add_child(_order_waypoint)
	var outline_material := ShaderMaterial.new()
	outline_material.shader = preload("res://presentation/map/army_outline.gdshader")
	_army_outlines.material = outline_material
	_army_outlines.set_meta("draw_order", 39999)
	_army_outlines.draw.connect(_draw_army_outlines)
	_sprite_layer.add_child(_army_outlines)
	add_child(_construction_preview)
	add_child(_construction_cursor)
	_construction_preview.hide()
	_construction_cursor.hide()
	add_child(siege_effects)
	move_child(siege_effects, _label_layer.get_index())
	_season = state.season()
	_land_chunk_size = int(info["chunk_size"])
	for chunk: Array in info["land_chunks"]:
		_land_available[Vector2i(int(chunk[0]), int(chunk[1]))] = true
	_build_water(JSON.parse_string(FileAccess.get_file_as_string(water_path)))
	_build_buildings()
	_label_text_materials = BuildingLabel.text_materials(font)
	_build_labels(JSON.parse_string(FileAccess.get_file_as_string(BUILDING_RULES))["label"])
	_army_art = ArmyArtClass.new(geometry)
	_unit_animation_rules = _art.unit_animation_rules()
	_terrain = Terrain.for_campaign(state.campaign_id)
	var region_art: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(REGION_ART + "hover.json"))
	_hidden_region_names = Marshalls.base64_to_raw(region_art["hidden_region_names"])
	_region_variants = Marshalls.base64_to_raw(region_art["mesh_variants"])
	for layer: Node2D in [_region_darken, _region_overlay]:
		var hover := layer == _region_overlay
		layer.material = SiegeEffects.rgb555_material(64 if hover else 128)
		layer.draw.connect(_draw_region_mesh.bind(layer, hover))
		layer.hide()
		add_child(layer)
		move_child(layer, _boundaries.get_index())
		var backdrop := BackBufferCopy.new()
		backdrop.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
		backdrop.show_behind_parent = true
		layer.add_child(backdrop)
	add_child(speech)
	speech.setup(state, geometry, _terrain, _army_art, font)
	speech.intelligence_visible = intelligence_visible
	refresh_armies()

	camera.anchor_mode = Camera2D.ANCHOR_MODE_FIXED_TOP_LEFT
	add_child(camera)
	camera.make_current()
	_next_edge_scroll_at = WindowPlayback.playback_msec()
	_previous_view = _view_size()
	get_viewport().size_changed.connect(_resize_view)
	if OS.has_feature("web"):
		get_viewport().size_changed.connect(func() -> void: _edge_pointer_ready = false)
		# A close-up can consume both the emulated click and the touch that
		# dismissed it. Stop mouse edge scrolling even when _input misses both.
		get_window().window_input.connect(func(event: InputEvent) -> void:
			if event is InputEventScreenTouch:
				_edge_pointer_ready = false)


func center_on_cell(cell: Vector2i) -> void:
	center_on_point(Vector2(geometry.ground_point(cell)))


func center_on_point(point: Vector2) -> void:
	_set_camera(point - _view_size() / 2.0)


func draw_region_preview(viewport: SubViewport, cell: Vector2i, building_id := -1, draft: Dictionary = {}) -> void:
	# Set the mode before adding sprites so their captures use the fixed inset.
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	for previous: Node in viewport.get_children():
		viewport.remove_child(previous)
		previous.queue_free()
	var center := geometry.ground_point(cell) - Vector2i(0, 20 if building_id >= 0 else 0)
	var area := Rect2i(center - viewport.size / 2, viewport.size)
	var visible_area := Rect2(area)
	viewport.add_child(_render_preview_land(area))
	var original_parts := []
	var draft_parts := []
	if not draft.is_empty():
		var building := state.building(building_id)
		var environment: int = building.environment if building is GameState.City else 0
		var template := _art._template_index(building.building_type, draft.get("durability", building.durability),
				building.under_construction, environment)
		# Preserve the current flag and emblem animation unless their anchors move.
		var replace_flags := template != _art._template_index(building.building_type, building.durability,
				building.under_construction, environment)
		for sprite: Sprite2D in _building_nodes.get(building_id, []):
			if replace_flags or not sprite.has_meta("building_flag"):
				original_parts.append(sprite)
		draft_parts = _preview_building_parts(building_id, draft, replace_flags)
	var preview_water := _water_material.duplicate() as ShaderMaterial
	_set_water_view(preview_water, Rect2(Vector2.ZERO, Vector2(area.size)))
	for layer: Node2D in [_ground_layer, _water_layer, _sprite_layer]:
		if layer == _water_layer:
			_water_layer.draw_preview(viewport, area, preview_water)
			continue
		var visible_parts: Array[Sprite2D] = []
		for sprite: Sprite2D in layer.get_children():
			if sprite == _army_outlines:
				_append_preview_outlines(visible_parts, visible_area)
				continue
			if sprite in original_parts or not sprite.visible or not visible_area.intersects(sprite.global_transform * sprite.get_rect()):
				continue
			var copy := sprite.duplicate(Node.DUPLICATE_SCRIPTS if sprite is MapBackdropSprite else 0) as Sprite2D
			copy.transform = sprite.global_transform
			visible_parts.append(copy)
		if not draft_parts.is_empty():
			for part: BuildingArt.Part in draft_parts:
				if (part.draw_order < 500) == (layer == _ground_layer):
					var index := visible_parts.size()
					while index > 0 and int(visible_parts[index - 1].get_meta("draw_order", 0)) > part.draw_order:
						index -= 1
					visible_parts.insert(index, _make_part_sprite(part, building_id))
		for copy in visible_parts:
			copy.position -= Vector2(area.position)
			viewport.add_child(copy)


func _append_preview_outlines(parts: Array[Sprite2D], area: Rect2) -> void:
	# The main layer draws on demand. Freeze each outline at the same pose
	# as its copied soldier and clip neighbours against the inset, not the camera.
	var material: ShaderMaterial
	for body in _visible_outline_bodies(area):
		if material == null:
			material = _army_outlines.material.duplicate()
			material.set_shader_parameter("view", Vector4(area.position.x, area.position.y, area.end.x, area.end.y))
		var outline := Sprite2D.new()
		outline.centered = false
		# Keep VERTEX in map pixels, as for draw_texture_rect_region.
		outline.offset = body.position
		outline.texture = body.texture
		outline.hframes = body.hframes
		outline.frame = body.frame
		outline.material = material
		outline.set_meta("draw_order", _army_outlines.get_meta("draw_order"))
		parts.append(outline)


func _preview_building_parts(id: int, draft: Dictionary, replace_flags: bool) -> Array:
	var building := state.building(id)
	var city := building as GameState.City
	var environment := city.environment if city != null else 0
	var size_value := maxi(draft.get("commerce", city.commerce), draft.get("agriculture", city.agriculture)) if city != null else 0
	var durability: int = draft.get("durability", building.durability)
	var anchor := geometry.ground_point(building.cell)
	var parts := _art.parts(building.building_type, durability, building.under_construction, environment, size_value, anchor)
	if replace_flags:
		var force: GameState.Force = state.forces.get(building.owner)
		var color := force.color if force != null else BuildingArt.NEUTRAL_FLAG_COLOR
		var emblem := force.emblem if force != null else -1
		var rng := RandomNumberGenerator.new()
		rng.seed = building.id
		for flag: Array in _art.flags(building.building_type, durability, building.under_construction, environment, anchor, _season, color, emblem, rng):
			parts.append_array(flag)
	if intelligence_visible(id):
		if int(draft.get("soldiers", building.soldiers)) > 0:
			parts.append_array(_art.guard_parts(building.building_type, durability, building.under_construction, environment, anchor))
		var mask := _building_emission_mask(id, building, durability)
		parts.append_array(_emission_parts(id, building, mask, durability, environment, size_value, draft.get("morale", building.morale)))
	return parts


func select_city(city_id: int) -> void:
	var previous := selected_city
	selected_city = city_id
	for id: int in [previous, selected_city]:
		for sprite: MapBackdropSprite in _body_sprites.get(id, []):
			_set_building_material(sprite, id, true)
		_refresh_label_selection(id)


func clear_selection() -> void:
	select_city(-1)


func set_order_targets(ids: Array[int]) -> void:
	_pressed_armies.clear()
	var previous := _order_targets
	_order_targets = ids
	for id: int in previous + ids:
		for sprite: MapBackdropSprite in _body_sprites.get(id, []):
			_set_building_material(sprite, id, true)
		var eligible := id in ids
		for actor: Dictionary in _actors_by_army.get(id, []):
			_set_army_target_material(actor["sprite"], eligible)
	set_exploration_targets(_region_targets, _region_hover)


func preview_object(site: int) -> void:
	var previous := _previewed_object
	_previewed_object = site
	_refresh_label_selection(previous)
	_refresh_label_selection(site)


func set_hovered_object(site: int) -> void:
	var previous := _hovered_object
	_hovered_object = site
	_refresh_label_selection(previous)
	_refresh_label_selection(site)


func _refresh_label_selection(site: int) -> void:
	var label := _map_label(site)
	if label != null:
		label.set_selected(site == _hovered_object or site == _previewed_object or site == selected_city)


func _map_label(site: int) -> BuildingLabel:
	if site >= 250:
		return _army_labels.get(site)
	return _labels.get(site) if site < 50 else _facility_labels.get(site - 50)


# --- land -----------------------------------------------------------------

func _render_preview_land(area: Rect2i) -> Sprite2D:
	if _preview_land == null:
		var terrain_art := San9MapData.new()
		var bitmap_art := San9BitmapData.new()
		var terrain_error := terrain_art.load_bundle()
		var bitmap_error := bitmap_art.load_bundle()
		assert(terrain_error == OK and bitmap_error == OK, "Cannot load the original preview terrain")
		_preview_land = San9MapCompositor.new(terrain_art, bitmap_art)
	var surface := San9SoftwareSurface.new(area.size)
	surface.fill_word(0)
	var world_area := area.intersection(Rect2i(Vector2i.ZERO, geometry.pixel_size))
	if world_area.has_area():
		# The terrain span starts at the crop edge for an information window.
		_preview_land.draw_land(surface, _season, world_area, world_area.position - area.position)
	var image := Image.create_from_data(area.size.x, area.size.y, false, Image.FORMAT_RGB8, surface.to_rgb8())
	var ground := Sprite2D.new()
	ground.centered = false
	ground.texture = ImageTexture.create_from_image(image)
	return ground


func _land_bounds(area: Rect2) -> Rect2i:
	var first := Vector2i((area.position / _land_chunk_size).floor())
	var end := Vector2i((area.end / _land_chunk_size).ceil())
	return Rect2i(first, end - first)


func _land_in_area(area: Rect2) -> Array[Vector2i]:
	var bounds := _land_bounds(area)
	var visible_chunks: Array[Vector2i] = []
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var chunk := Vector2i(x, y)
			if _land_available.has(chunk):
				visible_chunks.append(chunk)
	return visible_chunks


func _make_land_chunk(chunk: Vector2i) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.centered = false
	# Water, troop markers and lettering blend against this same source pixel.
	sprite.material = _keyed_material
	sprite.position = Vector2(chunk * _land_chunk_size)
	var resident: Sprite2D = _land_chunks.get(chunk)
	if resident != null:
		sprite.texture = resident.texture
	elif _recent_land.has(chunk):
		sprite.texture = _recent_land[chunk]
		_recent_land.erase(chunk)
	elif _land_job != null and _land_job.chunk == chunk:
		sprite.texture = ImageTexture.create_from_image(_land_job.finish())
		_land_job = null
	elif _web_land_job != null and _web_land_chunk == chunk and _web_land_job.ready and _web_land_job.pixels != null:
		sprite.texture = _decoded_land_texture(_web_land_job)
	else:
		sprite.texture = _load_texture(LAND % [_season, chunk.x, chunk.y])
	return sprite


func _decoded_land_texture(job: JavaScriptObject) -> Texture2D:
	var pixels := JavaScriptBridge.js_buffer_to_packed_byte_array(job.pixels)
	var image := Image.create_from_data(int(job.width), int(job.height), false, Image.FORMAT_RGBA8, pixels)
	image.convert(Image.FORMAT_RGB8)
	return ImageTexture.create_from_image(image)


func _refresh_visible_land() -> void:
	var area := Rect2(camera.position, _view_size())
	if not _order_route_cells.is_empty():
		_refresh_order_route()
	_set_water_view(_water_material, area)
	# Edge scrolling and minimap jumps can happen after the battle animation tick.
	_refresh_army_battle_effects(WindowPlayback.playback_msec())
	_army_outlines.material.set_shader_parameter("view", Vector4(area.position.x, area.position.y, area.end.x, area.end.y))
	# The draw list also culls offscreen troops, even when animation is suspended.
	_refresh_army_outlines()
	_boundaries.update_area(area)
	_update_capture_cells(area)
	_sync_land_chunks(area)
	# Edge scrolling runs after the campaign's regular hover update.
	view_changed.emit()


func _sync_land_chunks(area: Rect2) -> void:
	# A tile may enter the viewport without crossing the outer prefetch boundary.
	var in_view := _land_bounds(area)
	var padded := area.grow(LAND_PREFETCH)
	var resident := _land_bounds(padded)
	if in_view == _visible_land_bounds and resident == _resident_land_bounds:
		# A drag can change the nearest edge while the same tiles are queued.
		_prioritize_land(area)
		return
	_visible_land_bounds = in_view
	_resident_land_bounds = resident
	var visible_chunks := _land_in_area(padded)
	_prefetch_land.clear()
	for chunk: Vector2i in _land_chunks.keys():
		if chunk in visible_chunks:
			continue
		_recent_land[chunk] = _land_chunks[chunk].texture
		_detach_land(chunk)
	for chunk: Vector2i in visible_chunks:
		if _land_chunks.has(chunk):
			continue
		if not _recent_land.has(chunk) and not in_view.has_point(chunk):
			_prefetch_land.append(chunk)
		else:
			_attach_land(chunk)
	while _recent_land.size() > LAND_REUSE_LIMIT:
		_recent_land.erase(_recent_land.keys()[0])
	_prioritize_land(area)
	if OS.has_feature("web") and not _prefetch_land.is_empty():
		_prepare_web_land()


func _prioritize_land(area: Rect2) -> void:
	if _prefetch_land.size() < 2:
		return
	# Rank by the shortest pan that exposes a pixel. A corner needs movement
	# on both axes, even when two adjacent edges touch the viewport.
	var half := Vector2.ONE * (_land_chunk_size * 0.5)
	var center := area.get_center()
	var overlap := area.size * 0.5 + half - Vector2.ONE
	var distances: Dictionary[Vector2i, float] = {}
	for chunk in _prefetch_land:
		var delta := (Vector2(chunk * _land_chunk_size) + half - center).abs()
		distances[chunk] = (delta - overlap).max(Vector2.ZERO).length_squared()
	_prefetch_land.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return distances[a] < distances[b])


func _prepare_web_land() -> int:
	var first := _prefetch_land[0]
	var second := _prefetch_land[1] if _prefetch_land.size() > 1 else first
	var web := JavaScriptBridge.get_interface("san9Backdrop")
	return int(web.prepareLand(_season, first.x, first.y, second.x, second.y))


# Decode one speculative PNG at a time. Only the main thread uploads it.
func _advance_land_prefetch() -> void:
	var uploaded := false
	if _web_land_job != null:
		if not _web_land_job.signal.aborted:
			if not _web_land_job.ready:
				return
			if _web_land_chunk in _prefetch_land:
				_prefetch_land.erase(_web_land_chunk)
				_attach_land(_web_land_chunk)
				uploaded = true
		_web_land_job = null
	if _land_job != null:
		if not WorkerThreadPool.is_task_completed(_land_job.task):
			return
		var chunk := _land_job.chunk
		if chunk in _prefetch_land:
			_prefetch_land.erase(chunk)
			_attach_land(chunk)
		else:
			_discard_land_job()
	if _prefetch_land.is_empty():
		return
	if OS.has_feature("web"):
		var ready := _prepare_web_land()
		if ready >= 0:
			_web_land_chunk = _prefetch_land[ready]
			var web := JavaScriptBridge.get_interface("san9Backdrop")
			_web_land_job = web.decodeLand(_season, _web_land_chunk.x, _web_land_chunk.y)
			# Start the next asynchronous decode on the upload frame. If the
			# browser needs Godot's synchronous path, budget it for its own frame.
			if _web_land_job == null and not uploaded:
				_attach_land(_prefetch_land.pop_at(ready))
		elif ready == -2:
			# Only drop speculative work. Entering the viewport loads it in _sync_land_chunks.
			_prefetch_land.pop_front()
	else:
		_land_job = LandDecode.new(_prefetch_land.front(), _season)


func _discard_land_job() -> void:
	_web_land_job = null
	if _land_job != null:
		_land_job.finish()
		_land_job = null


func _attach_land(chunk: Vector2i) -> void:
	var sprite := _make_land_chunk(chunk)
	_land_layer.add_child(sprite)
	_land_chunks[chunk] = sprite


func _detach_land(chunk: Vector2i) -> void:
	var sprite := _land_chunks[chunk]
	_land_layer.remove_child(sprite)
	sprite.queue_free()
	_land_chunks.erase(chunk)


func set_boundaries_visible(visible_on_map: bool) -> void:
	_boundaries.visible = visible_on_map
	_boundaries.update_area(Rect2(camera.position, _view_size()))


# The previous season stays on screen until the transition finishes.
func prepare_season_land() -> void:
	var season := state.season()
	var visible := _land_in_area(Rect2(camera.position, _view_size()))
	if OS.has_feature("web"):
		_web_land_job = null
		_season_pending = visible
		var web := JavaScriptBridge.get_interface("san9Backdrop")
		for i in range(0, visible.size(), 2):
			var first := visible[i]
			var second := visible[mini(i + 1, visible.size() - 1)]
			web.prepareLand(season, first.x, first.y, second.x, second.y)
	else:
		for chunk in visible:
			_season_jobs[chunk] = LandDecode.new(chunk, season)


# The map is paused during report slide-out and the seasonal overlay.
# Upload at most one tile, then start decoding the next before yielding.
func advance_season_land() -> void:
	if _season_pending.is_empty():
		return
	var season := state.season()
	var uploading := _season_decode != null
	if uploading:
		if _season_decode.signal.aborted:
			_season_decode = null
			return
		if not _season_decode.ready:
			return
		var completed: Vector2i = _season_pending.pop_front()
		if _season_decode.pixels != null:
			_season_textures[completed] = _decoded_land_texture(_season_decode)
		else:
			_season_textures[completed] = _load_texture(LAND % [season, completed.x, completed.y])
		_season_decode = null
		if _season_pending.is_empty():
			return
	var chunk := _season_pending[0]
	var web := JavaScriptBridge.get_interface("san9Backdrop")
	var status := int(web.prepareLand(season, chunk.x, chunk.y, chunk.x, chunk.y))
	if status == -2:
		_season_pending.pop_front()
		return
	if status != 0:
		return
	_season_decode = web.decodeLand(season, chunk.x, chunk.y)
	if _season_decode == null and not uploading:
		_season_textures[chunk] = _load_texture(LAND % [season, chunk.x, chunk.y])
		_season_pending.pop_front()


func _discard_season_jobs() -> void:
	_season_pending.clear()
	_season_decode = null
	_season_textures.clear()
	for job: LandDecode in _season_jobs.values():
		job.finish()
	_season_jobs.clear()


func refresh_season() -> void:
	var current := state.season()
	if current == _season:
		_discard_season_jobs()
		return
	_discard_land_job()
	_season = current
	_recent_land.clear()
	for chunk: Vector2i in _land_chunks.keys():
		if not _visible_land_bounds.has_point(chunk):
			_detach_land(chunk)
			_prefetch_land.append(chunk)
		elif _season_textures.has(chunk):
			_land_chunks[chunk].texture = _season_textures[chunk]
		elif _season_jobs.has(chunk):
			_land_chunks[chunk].texture = ImageTexture.create_from_image(_season_jobs[chunk].finish())
			_season_jobs.erase(chunk)
		else:
			_land_chunks[chunk].texture = _load_texture(LAND % [_season, chunk.x, chunk.y])
	# The viewport can change during the transition.
	_discard_season_jobs()
	_prioritize_land(Rect2(camera.position, _view_size()))
	if OS.has_feature("web") and not _prefetch_land.is_empty():
		_prepare_web_land()
	_refresh_season_buildings()


func _refresh_season_buildings() -> void:
	# Wind changes the flags and the month seeds smoke and fire.
	var sites: Array[int] = []
	for id: int in state.cities:
		sites.append(id)
	for id: int in state.facilities:
		sites.append(50 + id)
	var ground: Array[Node] = []
	var raised: Array[Node] = []
	for id in sites:
		refresh_building(id, true)
		for sprite: Sprite2D in _building_nodes.get(id, []):
			(ground if sprite.get_parent() == _ground_layer else raised).append(sprite)
	# Keep existing armies and effects ahead of the refreshed buildings
	# in creation order without moving each retained sprite twice.
	var actors := _sprite_layer.get_children()
	for sprite in raised:
		actors[sprite.get_index()] = null
	actors = actors.filter(func(node: Node) -> bool: return node != null)
	actors.append_array(raised)
	_order_sprites(_sprite_layer, actors, false)
	_order_sprites(_ground_layer, ground, false)


# --- labels ---------------------------------------------------------------

func _build_labels(rules: Dictionary) -> void:
	_label_rules = rules
	# Adjacent frames and normal fills can share a draw without reordering
	# the plate text or changing the precomposed RGB555 warning phases.
	var paths: Dictionary[int, String] = {}
	for style in 2:
		for graphic: int in [int(rules["bar_background"][style]), int(rules["bar_fill"][style][0])]:
			paths[graphic] = SPRITES % graphic
	_textures.merge(OriginalImage.load_keyed_atlas(paths))
	rules["bar_textures"] = BuildingLabel.bar_textures(rules, _sprite_texture)
	var entries: Array = []  # [ground y, BuildingLabel]
	for city: GameState.City in state.cities.values():
		entries.append(_place_label(_city_label(city), rules, city.building_type, city.cell))
	for facility: GameState.Facility in state.facilities.values():
		entries.append(_place_label(_facility_label(facility), rules, facility.building_type, facility.cell))
	entries.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for entry: Array in entries:
		_label_layer.add_child(entry[1])
		_all_labels.append(entry[1])
	for id: int in _building_nodes:
		_index_building_hit(id)
	_refresh_imperial_label()


func _refresh_imperial_label() -> void:
	var current := _map_label(ImperialCourt.site_id(state)) if not state.han_dynasty_abolished else null
	if is_instance_valid(_imperial_label) and _imperial_label != current:
		_imperial_label.set_emperor(false)
	_imperial_label = current
	if current != null:
		current.set_emperor(true)


func refresh_building_labels() -> void:
	_siege_values.clear()
	var labels_added := false
	var changed_layers := {}
	for id: int in _facility_labels.keys():
		# A construction district keeps its ID when another facility replaces it.
		var site: GameState.Facility = state.facilities.get(id)
		var plate: BuildingLabel = _facility_labels[id]
		if site != null and plate.get_meta("building_type") == site.building_type and plate.get_meta("cell") == site.cell:
			continue
		_all_labels.erase(plate)
		_facility_labels.erase(id)
		for text in plate._text_sprites:
			_unregister_capture(text, plate.position + text.position)
		_label_layer.remove_child(plate)
		plate.queue_free()
		if site == null:
			_refresh_building(50 + id, changed_layers)
	for city: GameState.City in state.cities.values():
		_refresh_building(city.id, changed_layers)
		var label: BuildingLabel = _labels.get(city.id)
		if label == null:
			label = _city_label(city)
			_place_label(label, _label_rules, city.building_type, city.cell)
			_label_layer.add_child(label)
			_index_building_hit(city.id)
			_all_labels.append(label)
			labels_added = true
		else:
			label.update_values(city.soldiers, city.morale, city.durability, city.max_durability)
	for facility: GameState.Facility in state.facilities.values():
		_refresh_building(50 + facility.id, changed_layers)
		var label: BuildingLabel = _facility_labels.get(facility.id)
		if label == null:
			label = _facility_label(facility)
			_place_label(label, _label_rules, facility.building_type, facility.cell)
			_label_layer.add_child(label)
			_index_building_hit(facility.id + 50)
			_all_labels.append(label)
			labels_added = true
		else:
			label.update_values(facility.soldiers, facility.morale, facility.durability, facility.max_durability)
	# Stable depth ties retain creation order even when several garrisons change.
	_sort_building_layers(changed_layers)
	if labels_added:
		_buildings_flash_due = 0
		_sort_sprites(_label_layer)
	_refresh_imperial_label()
	refresh_vision()
	hover_changed.emit(true)


func _city_label(city: GameState.City) -> BuildingLabel:
	var label := BuildingLabel.new(font, _label_rules, _sprite_texture, _label_text_materials, _keyed_material)
	label.build(0x160000 | city.id, false, city.name_code, city.soldiers, city.morale,
		city.durability, city.max_durability, city.major_city, city.id in _label_rules["special_city_ordinals"])
	_labels[city.id] = label
	_refresh_label_selection(city.id)
	return label


func _facility_label(facility: GameState.Facility) -> BuildingLabel:
	var name := facility.name_code.duplicate()
	var category := _art.type_class(facility.building_type)
	if category != 0 and category != 2:
		name.append_array(String(_label_rules["class_suffix_hex"][category]).hex_decode())
	var label := BuildingLabel.new(font, _label_rules, _sprite_texture, _label_text_materials, _keyed_material)
	label.build(0x160000 | (facility.id + 50), facility.building_type >= 10, name, facility.soldiers,
		facility.morale, facility.durability, facility.max_durability, false, false)
	label.set_meta("building_type", facility.building_type)
	label.set_meta("cell", facility.cell)
	label.visible = not _hidden_sites.has(facility.id + 50)
	_facility_labels[facility.id] = label
	_refresh_label_selection(facility.id + 50)
	return label


func _place_label(label: BuildingLabel, rules: Dictionary, building_type: int, cell: Vector2i) -> Array:
	var anchor := geometry.ground_point(cell)
	var offset: Array = rules["offsets"][building_type]
	label.position = anchor + Vector2i(int(offset[0]), int(offset[1]))
	for text in label._text_sprites:
		_register_capture(text, label.position + text.position)
	label.set_meta("draw_order", anchor.y)
	return [anchor.y, label]


func _animate_labels(tick: int) -> void:
	# New field units can start between building flashes. Keep the two clocks independent.
	if tick >= _buildings_flash_due:
		_buildings_flash_due = tick + int(_label_rules["bar_flash_ms"])
		for label in _all_labels:
			_buildings_flash_due = mini(_buildings_flash_due, label.advance_flash(tick))
	if tick >= _armies_flash_due:
		_armies_flash_due = tick + int(_label_rules["bar_flash_ms"])
		for id: int in _army_labels:
			var plate: BuildingLabel = _army_labels[id]
			_armies_flash_due = mini(_armies_flash_due, plate.advance_flash(tick))


# --- water ----------------------------------------------------------------

func _build_water(water: Dictionary) -> void:
	_water_frames = int(water["frames"])
	_water_frame_ms = int(water["frame_ms"])
	_water_material.shader = WATER_SHADER
	_set_water_frame(0)
	_water_material.set_shader_parameter("strength", int(water["add_amount"]))
	_water_layer.setup(water, geometry, SPRITES)


func _set_water_view(material: ShaderMaterial, area: Rect2) -> void:
	if material == _water_material:
		_water_layer.update_area(area, material)
	material.set_shader_parameter("view_bounds", Vector4(area.position.x, area.position.y, area.end.x, area.end.y))


func _animate_water(tick: int) -> void:
	# All water tiles share one clock. A preview keeps its copied material's frame.
	if _water_last_tick < 0:
		_water_last_tick = tick
		return
	var steps := (tick - _water_last_tick) / _water_frame_ms
	if steps <= 0:
		return
	_water_last_tick = tick
	_set_water_frame((_water_frame + steps) % _water_frames)


func _set_water_frame(frame: int) -> void:
	_water_frame = frame
	_water_material.set_shader_parameter("frame_index", frame)


# --- buildings ------------------------------------------------------------

func _build_buildings() -> void:
	var paths: Dictionary[int, String] = {}
	for id in _art.guard_graphics():
		paths[id] = UNIT_SPRITES % id
	var guards := OriginalImage.load_keyed_atlas(paths)
	_army_textures.merge(guards)
	for strip: AtlasTexture in guards.values():
		_largest_unit_frame = _largest_unit_frame.max(strip.get_size() / Vector2(8, 1))
	var parts: Array = []  # [draw_order, sequence, Part, military id]
	for city: GameState.City in state.cities.values():
		_building_signatures[city.id] = _building_signature(city)
		var size_value := maxi(city.commerce, city.agriculture)
		for part in _art.parts(city.building_type, city.durability, city.under_construction,
				city.environment, size_value, geometry.ground_point(city.cell)):
			parts.append([part.draw_order, parts.size(), part, city.id])
		_add_flags(parts, city.building_type, city.durability, city.under_construction,
			city.environment, city.cell, city.owner, city.id)
		_add_garrison_guards(parts, city, city.environment, city.id)
		_add_building_emissions(parts, city.id, city, _building_emission_mask(city.id, city))
		_sync_status_icon(city.id, city.military_status, city.building_type, geometry.ground_point(city.cell))
	for facility: GameState.Facility in state.facilities.values():
		_building_signatures[50 + facility.id] = _building_signature(facility)
		for part in _art.parts(facility.building_type, facility.durability, facility.under_construction,
				0, 0, geometry.ground_point(facility.cell)):
			parts.append([part.draw_order, parts.size(), part, 50 + facility.id])
		_add_flags(parts, facility.building_type, facility.durability, facility.under_construction,
			0, facility.cell, facility.owner, 50 + facility.id)
		_add_garrison_guards(parts, facility, 0, 50 + facility.id)
		_add_building_emissions(parts, 50 + facility.id, facility, _building_emission_mask(50 + facility.id, facility))
		_sync_status_icon(50 + facility.id, facility.military_status, facility.building_type, geometry.ground_point(facility.cell))
	_install_building_parts(parts)


# Each fixed sprite belongs to one cell. Expand the camera backwards by the
# largest frame so a roof or dock crossing a cell edge is active before drawing.
func _update_capture_cells(view: Rect2) -> void:
	var first := Vector2i(((view.position - _capture_extent) / CAPTURE_CELL).floor())
	var end := Vector2i((view.end / CAPTURE_CELL).ceil())
	var next := Rect2i(first, end - first)
	if next == _capture_area:
		return
	for area in [_capture_area, next]:
		for y in range(area.position.y, area.end.y):
			for x in range(area.position.x, area.end.x):
				var cell := Vector2i(x, y)
				if _capture_area.has_point(cell) == next.has_point(cell):
					continue
				for sprite: MapBackdropSprite in _capture_cells.get(cell, []):
					sprite.capture_in_view = next.has_point(cell)
	_capture_area = next


func _register_capture(sprite: MapBackdropSprite, origin: Vector2) -> void:
	var cell := Vector2i((origin / CAPTURE_CELL).floor())
	_capture_cells.get_or_add(cell, []).append(sprite)
	var extent := _capture_extent.max(sprite.get_rect().size)
	if extent != _capture_extent:
		_capture_extent = extent
		if _capture_area.has_area():
			_update_capture_cells(Rect2(camera.position, _view_size()))
	sprite.capture_in_view = _capture_area.has_point(cell)


func _unregister_capture(sprite: MapBackdropSprite, origin: Vector2) -> void:
	var cell := Vector2i((origin / CAPTURE_CELL).floor())
	_capture_cells[cell].erase(sprite)
	if _capture_cells[cell].is_empty():
		_capture_cells.erase(cell)


func _install_building_parts(parts: Array) -> void:
	# Lower draw order first; equal orders keep creation order, as in the original.
	parts.sort_custom(func(a: Array, b: Array) -> bool:
		return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	for entry: Array in parts:
		var part: BuildingArt.Part = entry[2]
		var location := int(entry[3])
		var sprite := _make_part_sprite(part, location)
		if sprite is MapBackdropSprite:
			_register_capture(sprite, sprite.position)
		if part.flag:
			sprite.set_meta("building_flag", true)
		if part.guard:
			_garrison_guards[sprite] = -1
			_guards_due = 0
		elif part.emission:
			_building_emissions[sprite] = -1
			_emissions_due = 0
		elif part.grid != Vector2i.ONE:
			_flag_sprites[sprite] = -1
			_flags_due = 0
		sprite.visible = not _hidden_sites.has(location) and (not (part.guard or part.emission) or intelligence_visible(location))
		(_ground_layer if part.draw_order < 500 else _sprite_layer).add_child(sprite)
		_building_nodes.get_or_add(location, []).append(sprite)
		if part.body:
			_body_sprites.get_or_add(location, []).append(sprite)


func _make_part_sprite(part: BuildingArt.Part, location := -1) -> Sprite2D:
	var sprite: Sprite2D
	if part.blend == BuildingArt.Blend.ALPHA:
		sprite = MapBackdropSprite.new()
		sprite.material = _palette_material
		sprite.texture = _art.palette_texture(part.graphic)
	elif part.dim_in_fog:
		var tile := MapBackdropSprite.new()
		tile.capture_enabled = false
		tile.material = _keyed_material
		sprite = tile
		sprite.texture = _sprite_texture(part.graphic)
		sprite.set_meta("dim_in_fog", true)
	else:
		sprite = Sprite2D.new()
		sprite.material = _keyed_material
		sprite.texture = _unit_texture(part.graphic) if part.guard else _sprite_texture(part.graphic)
	sprite.centered = false
	sprite.position = part.position
	assert(sprite.texture != null, "Missing original map sprite %d" % part.graphic)
	if part.grid != Vector2i.ONE:
		sprite.hframes = part.grid.x
		sprite.vframes = part.grid.y
		sprite.frame = part.frame
	sprite.set_meta("draw_order", part.draw_order)
	if not part.body:
		sprite.set_meta("pick_bounds", part.pick_bounds)
	if part.dim_in_fog and location >= 0:
		_set_building_material(sprite, location, part.body)
	return sprite


## Refreshes only the changed building and leaves other map actors intact.
func refresh_building(military_id: int, season_change := false) -> Error:
	var changed_layers := {}
	_refresh_building(military_id, changed_layers, season_change)
	_sort_building_layers(changed_layers)
	return OK


func _sort_building_layers(changed_layers: Dictionary) -> void:
	for layer: Node2D in changed_layers:
		_sort_sprites(layer)


func _refresh_building(military_id: int, changed_layers: Dictionary, season_change := false) -> void:
	if _update_building_status(military_id) and not season_change:
		changed_layers[_sprite_layer] = true
	_refresh_building_art(military_id, changed_layers, season_change)


func _refresh_building_art(military_id: int, changed_layers: Dictionary, season_change := false) -> void:
	var building := state.building(military_id)
	var signature := _building_signature(building) if building != null else []
	var previous: Array = _building_signatures.get(military_id, [])
	var rebuild_body: bool = building == null or previous.is_empty() or previous[1] != signature[1]
	var rebuild_flags := season_change or rebuild_body or previous != signature
	var mask := _building_emission_mask(military_id, building)
	# Guards use the building template and are visible for any positive troop count.
	var rebuild_guards: bool = rebuild_body or _has_garrison[military_id] != (building.soldiers > 0)
	var rebuild_emissions: bool = season_change or rebuild_body or _building_emission_masks.get(military_id, 0) != mask
	if not rebuild_flags and not rebuild_guards and not rebuild_emissions:
		return
	var nodes: Array = _building_nodes.get(military_id, [])
	for sprite: Sprite2D in nodes.duplicate():
		var replace := rebuild_body or (rebuild_flags and sprite.has_meta("building_flag")) \
				or (rebuild_guards and _garrison_guards.has(sprite)) or (rebuild_emissions and _building_emissions.has(sprite))
		if not replace:
			if season_change and _garrison_guards.has(sprite):
				sprite.frame = 0
				_garrison_guards[sprite] = -1
				_guards_due = 0
			continue
		nodes.erase(sprite)
		if sprite is MapBackdropSprite:
			_unregister_capture(sprite, sprite.position)
		_flag_sprites.erase(sprite)
		_garrison_guards.erase(sprite)
		_building_emissions.erase(sprite)
		sprite.get_parent().remove_child(sprite)
		sprite.queue_free()
	if rebuild_body:
		_body_sprites.erase(military_id)
	if building == null:
		_hidden_sites.erase(military_id)
		_building_nodes.erase(military_id)
		_set_pick_bounds(military_id, Rect2())
		_building_signatures.erase(military_id)
		_has_garrison.erase(military_id)
		_building_emission_masks.erase(military_id)
		return
	var parts := []
	var environment: int = building.environment if building is GameState.City else 0
	if rebuild_body:
		var size_value: int = maxi(building.commerce, building.agriculture) if building is GameState.City else 0
		for part in _art.parts(building.building_type, building.durability, building.under_construction,
				environment, size_value, geometry.ground_point(building.cell)):
			parts.append([part.draw_order, parts.size(), part, military_id])
	if rebuild_flags:
		_add_flags(parts, building.building_type, building.durability, building.under_construction,
			environment, building.cell, building.owner, military_id)
	if rebuild_guards:
		_add_garrison_guards(parts, building, environment, military_id)
	if rebuild_emissions:
		_add_building_emissions(parts, military_id, building, mask)
	_install_building_parts(parts)
	_index_building_hit(military_id)
	_building_signatures[military_id] = signature
	if not season_change:
		changed_layers[_sprite_layer] = true
		if rebuild_body:
			changed_layers[_ground_layer] = true


func set_construction_site_visible(location: int, shown: bool) -> void:
	if shown:
		_hidden_sites.erase(location)
	else:
		_hidden_sites[location] = true
	for sprite: Sprite2D in _building_nodes.get(location, []):
		var requires_intel := _garrison_guards.has(sprite) or _building_emissions.has(sprite)
		sprite.visible = shown and (not requires_intel or intelligence_visible(location))
	if _status_icons.has(location):
		_status_icons[location].sprite.visible = shown and intelligence_visible(location)
	var label: BuildingLabel = _facility_labels.get(location - 50)
	if label != null:
		label.visible = shown
	hover_changed.emit(false)
	# Demolition changes occlusion before the state and the next pose update.
	_refresh_army_outlines()


func _building_signature(building: RefCounted) -> Array:
	var environment: int = building.environment if building is GameState.City else 0
	var size_value: int = maxi(building.commerce, building.agriculture) if building is GameState.City else 0
	var force: GameState.Force = state.forces.get(building.owner)
	var template := _art._template_index(building.building_type, building.durability, building.under_construction, environment)
	var body := [template, building.cell, BuildingArt.size_variant(size_value), building.building_type]
	return [building.owner, body, force.color if force != null else -1, force.emblem if force != null else -1]


## Rebuilds persistent map actors after an army is created, moved or removed.
func refresh_armies(preserve_motion_headings: bool = false) -> void:
	_pressed_armies.clear()
	speech.state = state
	# Smoke and spray have independent clocks. Rebuilding an unchanged
	# formation at day settlement must not reroll its effects.
	var battle_layout := army_battle_effects.formation_layout(_army_animation)
	for id: int in _army_motion:
		var motion: Dictionary = _army_motion[id]
		if preserve_motion_headings and motion["finished"]:
			_render_headings[id] = int(motion["direction"])
		if is_instance_valid(motion["marker"]):
			_sprite_layer.remove_child(motion["marker"])
			motion["marker"].queue_free()
	_army_motion.clear()
	if preserve_motion_headings:
		_render_headings.merge(_attack_headings, true)
	_attack_headings.clear()
	speech.clear_visual_anchors()
	for id: int in _render_headings.keys():
		if not state.armies.has(id):
			_render_headings.erase(id)
	# A formation rebuild should not restart an unchanged actor's animation.
	var poses := {}
	var flag_clocks := {}
	for actor: Dictionary in _army_animation:
		var sprite: Sprite2D = actor["sprite"]
		if sprite.has_meta("retirement_graphic") or siege_effects.owns_attack_pose(sprite):
			continue
		var key := Vector4i(actor["unit_id"], actor["layer"], actor["ordinal"], actor["body"])
		poses[key] = {"frame": sprite.frame, "last": actor["last"], "period": actor["period"],
			"heading": actor["heading"], "unit_heading": actor["unit_heading"], "turn": actor["turn"],
			"variation": actor["idle_period_variation"], "phase": actor["phase"], "shift": actor["shift"]}
	var wake_clocks := {}
	for id: int in _ship_wakes:
		var wake := _ship_wakes[id]
		wake_clocks[id] = {"texture": wake.texture, "frame": wake.frame, "tick": wake.get_meta("wake_tick")}
	for id: int in _sprites_by_army:
		var clocks := {}
		for sprite: Sprite2D in _sprites_by_army[id]:
			_free_army_sprite(sprite, clocks)
		if not clocks.is_empty():
			flag_clocks[id] = clocks
	_sprites_by_army.clear()
	_army_pick_bounds.clear()
	_army_animation.clear()
	_formation_outlines.clear()
	_actors_by_army.clear()
	_ship_wakes.clear()
	var displayed := {}
	var ids := state.armies.keys()
	ids.sort()
	for id: int in ids:
		var army: GameState.Army = state.armies[id]
		var display_heading: int = _render_headings.get(id, army.heading)
		var order: int = 52 if army.military_status in [4, 7] else army.order_type
		if army.military_status == 0 or (army.military_flags & 1) != 0 or order < 38 or order > 52:
			continue
		var types: Dictionary = _army_art.sprite_types(state, army, _terrain)
		var identity: Dictionary = _army_art.flag_identity(state, army)
		if types["error"] != OK or identity["error"] != OK:
			push_error("Missing original army display state for %d" % id)
			continue
		var rectangle: Rect2i = ArmyGeometry.subcell_rect(army, _terrain)
		var result: Dictionary = _army_art.components(rectangle, types["types"], PackedInt32Array([0, 0, 0, 0, 0]), display_heading)
		if result["error"] != OK:
			push_error("Unsupported original formation for army %d" % id)
			continue
		_add_army_formation(army, rectangle, types["types"], display_heading, identity,
			result["components"], poses, flag_clocks.get(id, {}))
		displayed[id] = true
		var wake: Sprite2D = _ship_wakes.get(id)
		if wake != null and wake_clocks.has(id) and wake.texture == wake_clocks[id]["texture"]:
			wake.frame = wake_clocks[id]["frame"]
			wake.set_meta("wake_tick", wake_clocks[id]["tick"])
		if _render_headings.has(id):
			speech.set_visual_anchor(id, _army_art._raised(_army_art._project_rect(rectangle)), display_heading)
	for id: int in _army_labels.keys():
		if not displayed.has(id):
			_remove_army_label(id)
	for location: int in _status_icons.keys():
		if location >= 250 and not _army_labels.has(location):
			_remove_status_icon(location)
	for id: int in _city_area_markers.keys():
		if not _army_labels.has(id):
			_remove_city_area_marker(id)
	army_battle_effects.retain_unchanged(battle_layout, _army_animation)
	_sort_sprites()
	_sort_sprites(_label_layer)
	refresh_vision()
	hover_changed.emit(true)


func refresh_vision(movement_only := false) -> void:
	# Formation rebuilds also finish here when fog is disabled.
	_refresh_army_outlines()
	var enabled := Vision.active(state)
	if not enabled and not _fog_active:
		_refresh_army_battle_effects(WindowPlayback.playback_msec())
		return
	var fog_changed := enabled != _fog_active
	_fog_active = enabled
	var incremental := movement_only and not fog_changed
	var previous_observer: int = _site_observers.get(_hovered_object, -1)
	if not incremental:
		_fog_visible.clear()
		_site_observers.clear()
	var positions := {}
	for id: int in _army_motion:
		var motion: Dictionary = _army_motion[id]
		var from: Vector2i = motion["from"]
		var to: Vector2i = motion["to"]
		positions[id] = from + (to - from) * int(motion["step"]) / 10
	var sources := Vision.observers(state, positions)
	for id: int in _army_labels:
		var shown := Vision.visible(state, id, sources, positions)
		_fog_visible[id] = shown
		_army_labels[id].visible = shown
		if not shown:
			_pressed_armies.erase(id)
	# Update both directions before rendering the newly visible formation.
	_refresh_army_battle_effects(WindowPlayback.playback_msec())
	army_march_effects.refresh_vision(intelligence_visible)
	for id: int in _sprites_by_army:
		var revealed := intelligence_visible(id)
		for sprite: Sprite2D in _sprites_by_army[id]:
			sprite.visible = revealed
	for id: int in _army_motion:
		var marker: Sprite2D = _army_motion[id]["marker"]
		if marker != null:
			marker.visible = intelligence_visible(id)
	# Only a moving scout can change the observer of a stationary site.
	if not incremental or sources.any(func(source: Dictionary) -> bool: return positions.has(source["id"])):
		_refresh_site_vision(sources, positions, incremental)
	for location: int in _status_icons:
		_status_icons[location].sprite.visible = intelligence_visible(location) and not _hidden_sites.has(location)
	for id: int in _city_area_markers:
		_city_area_markers[id].sprite.visible = intelligence_visible(id)
	speech.refresh_vision()
	# A new scout changes the estimate. Full refreshes can also change its
	# error percentage or season without moving the pointer or the scout.
	var observer: int = _site_observers.get(_hovered_object, -1)
	hover_changed.emit(fog_changed or observer != previous_observer or (observer >= 0 and not incremental))


func _refresh_site_vision(sources: Array[Dictionary], positions: Dictionary, incremental: bool) -> void:
	for id: int in _building_nodes:
		var site := state.building(id)
		if site == null:
			continue
		var own := not _fog_active or Vision.player_owned(state, site.owner)
		if incremental and own:
			continue
		var observer := -1 if own else Vision.observing_site(site, id, sources, positions)
		if incremental and _site_observers.get(id) == observer:
			continue
		var shown := own or observer >= 0
		_fog_visible[id] = shown
		var label := _map_label(id)
		if label != null:
			label.set_intelligence_visible(shown)
			if not own:
				_site_observers[id] = observer
			var values: Vector3i = _siege_values.get(id, Vector3i(site.soldiers, site.morale, site.durability))
			_show_garrison(id, label, values, site.max_durability)
		for sprite: Sprite2D in _building_nodes[id]:
			if sprite.has_meta("dim_in_fog"):
				_set_building_material(sprite, id, sprite in _body_sprites.get(id, []))
			if _garrison_guards.has(sprite) or _building_emissions.has(sprite):
				sprite.visible = shown and not _hidden_sites.has(id)


func intelligence_visible(id: int) -> bool:
	return not _fog_active or _fog_visible.get(id, false)


func _set_building_material(sprite: MapBackdropSprite, site: int, body: bool) -> void:
	var material: ShaderMaterial
	if body and site in _order_targets:
		material = _order_target_material
	elif _fog_active and not _fog_visible.get(site, true):
		material = _building_fog_material
	elif body and site == selected_city:
		material = _building_selection_material
	sprite.capture_enabled = material != null
	sprite.material = material if material != null else _keyed_material


func _set_army_target_material(sprite: MapBackdropSprite, eligible: bool) -> void:
	sprite.capture_enabled = eligible
	sprite.material = _order_target_material if eligible else _keyed_material


func _add_army_formation(army: GameState.Army, rectangle: Rect2i, types: PackedInt32Array,
		display_heading: int, identity: Dictionary, components: Array, poses := {}, flag_clocks := {}) -> void:
	var id := army.id
	_formation_outlines.erase(id)
	for part: Dictionary in components:
		var sprite := MapBackdropSprite.new()
		_set_army_target_material(sprite, id in _order_targets)
		sprite.centered = false
		sprite.position = part["position"]
		var graphic: int = part["graphic"]
		var kind: int = types[int(part["layer"])]
		var source_anchor: Array = _army_art.rules["sprite_anchors"][kind]
		var flat: Vector2i = part["flat_point"]
		sprite.set_meta("unit_id", id)
		var offset: Vector2i = part["flat_offset"]
		sprite.set_meta("sprite_anchor", Vector2i(int(source_anchor[0]), int(source_anchor[1])))
		sprite.set_meta("graphic_base", graphic - display_heading)
		var key := Vector4i(id, part["layer"], part["ordinal"], kind)
		var prior: Dictionary = poses.get(key, {})
		var heading: int = prior["heading"] if prior.get("unit_heading", -1) == display_heading else display_heading
		sprite.texture = _unit_texture(graphic - display_heading + heading)
		assert(sprite.texture != null, "missing unit graphic %d" % graphic)
		sprite.hframes = 8
		sprite.frame = _rng.randi_range(0, 7) if prior.is_empty() else prior["frame"]
		var amplitude := ArmyArtClass.formation_amplitude(army.morale, part["layer"], part["ordinal"])
		var variation := 0 if int(part["ordinal"]) == 0 else amplitude
		var period: int = prior["period"] if prior.get("variation", -1) == variation else 100 + _rng.randi_range(0, maxi(0, variation - 1))
		var last: int = WindowPlayback.playback_msec() if prior.is_empty() else prior["last"]
		var actor := {"sprite": sprite, "period": period, "last": last,
			"unit_id": id, "layer": int(part["layer"]), "ordinal": int(part["ordinal"]),
			"body": kind, "heading": heading, "unit_heading": display_heading,
			"turn": ArmyArtClass.Turn.new() if prior.is_empty() else prior["turn"],
			"flat_offset": offset, "outward": ArmyArtClass.movement_heading(Vector2i.ZERO, offset),
			"flat_point": flat, "flat_cell": part["flat_cell"], "idle_period_variation": variation,
			"sight_locations": _army_art.sight_locations(part["flat_cell"], _terrain),
			"phase": prior.get("phase", 0), "shift": prior.get("shift", Vector2i.ZERO)}
		_army_animation.append(actor)
		_army_frames_due = 0
		_actors_by_army.get_or_add(id, []).append(actor)
		_add_army_sprite(sprite, int(part["order"]))
		if actor["shift"] != Vector2i.ZERO:
			_position_army_body(actor)
	var primary: int = types[0]
	var center: Vector2i = _army_art._raised(_army_art._project_rect(rectangle))
	var motion: Dictionary = _army_motion.get(id, {})
	_sync_city_area_marker(army, motion.get("to", army.position), rectangle.size.x, center)
	_sync_status_icon(id, army.military_status, primary, center)
	if primary in range(16, 20):
		_add_ship_wake(id, primary, center)
	_sync_army_label(army, rectangle, primary, display_heading)
	_add_army_flags(id, rectangle, primary, display_heading, identity, flag_clocks)


func _add_ship_wake(id: int, primary: int, anchor: Vector2i) -> void:
	var group := maxi(0, primary - 17)
	var rule: Dictionary = _army_art.rules["ship_wake"]
	var offset: Array = rule["offsets"][group]
	var wake := MapBackdropSprite.new()
	wake.centered = false
	wake.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	wake.material = _ship_wake_material
	wake.texture = _unit_texture(int(rule["graphic_base"]) + group)
	wake.hframes = 8
	wake.set_meta("unit_id", id)
	wake.set_meta("wake_offset", Vector2i(int(offset[0]), int(offset[1])))
	wake.set_meta("wake_tick", -1)
	wake.position = Vector2(anchor + Vector2i(wake.get_meta("wake_offset")))
	_ship_wakes[id] = wake
	_ship_wakes_due = 0
	_add_army_sprite(wake, anchor.y + 20000)


func _sync_army_label(army: GameState.Army, rectangle: Rect2i, primary: int, heading: int) -> void:
	var commander: GameState.Person = state.persons[army.officers[0]]
	var name := commander.surname_code + commander.given_name_code + "b6a4".hex_decode()  # 隊
	var flag := 1241 if (army.military_flags & 0x100000) != 0 else (1242 if (army.military_flags & 0x200000) != 0 else -1)
	var marker := state.is_command_phase() and state.player_force >= 0 and (army.military_flags & 0x10000) != 0
	var layout := [name, flag, marker]
	var label: BuildingLabel = _army_labels.get(army.id)
	if label != null and label.get_meta("army_layout") == layout:
		label.update_army_values(army.soldiers, army.morale)
	else:
		_remove_army_label(army.id)
		label = BuildingLabel.new(font, _label_rules, _sprite_texture, _label_text_materials, _keyed_material)
		# Field labels stagger their flashes by unit slot, after the 250 building IDs.
		label.build_army(army.id - 250, name, army.soldiers, army.morale, flag, marker)
		label.set_meta("army_layout", layout)
		_army_labels[army.id] = label
		_armies_flash_due = 0
		_label_layer.add_child(label)
	_refresh_label_selection(army.id)
	var anchor: Vector2i = _army_art._raised(_army_art._project_rect(rectangle))
	_position_army_label(army.id, anchor, _army_label_offset(rectangle, primary, heading, anchor))


func _army_label_offset(rectangle: Rect2i, primary: int, heading: int, anchor: Vector2i) -> Vector2i:
	var first_flag: Vector2i = _army_art.flag_anchor(rectangle, primary, heading, 0)["position"]
	return _art.flag_shadow_position(first_flag) - anchor + ARMY_LABEL_OFFSET


func _position_army_label(id: int, anchor: Vector2i, offset: Vector2i) -> void:
	var label: BuildingLabel = _army_labels[id]
	label.position = anchor + offset
	label.set_meta("draw_order", anchor.y)
	if _status_icons.has(id):
		_position_status_icon(_status_icons[id], anchor)
	if _city_area_markers.has(id):
		_position_city_area_marker(_city_area_markers[id], anchor)
	army_battle_effects.move_for(id, anchor)


func _sync_status_icon(location: int, status: int, kind: int, anchor: Vector2i) -> bool:
	if status < 4 or status > 8:
		_remove_status_icon(location)
		return false
	var icon: StatusIcon = _status_icons.get(location)
	if icon != null and icon.status == status and icon.kind == kind:
		var order_changed := int(icon.sprite.get_meta("draw_order")) != anchor.y + STATUS_DRAW_OFFSET
		_position_status_icon(icon, anchor)
		return order_changed
	_remove_status_icon(location)
	var original := _art.status_icon(status, kind, location >= 250)
	icon = StatusIcon.new()
	icon.status = status
	icon.kind = kind
	icon.offset = original["offset"]
	icon.frames = original["frames"]
	icon.sprite = MapBackdropSprite.new()
	icon.sprite.centered = false
	icon.sprite.texture = original["texture"]
	icon.sprite.material = _half_additive_material
	icon.sprite.hframes = 8
	icon.sprite.visible = intelligence_visible(location) and not _hidden_sites.has(location)
	_position_status_icon(icon, anchor)
	_status_icons[location] = icon
	_status_icons_due = 0
	_sprite_layer.add_child(icon.sprite)
	return true


func _position_status_icon(icon: StatusIcon, anchor: Vector2i) -> void:
	icon.sprite.position = Vector2(anchor + icon.offset)
	icon.sprite.set_meta("draw_order", anchor.y + STATUS_DRAW_OFFSET)


func _remove_status_icon(location: int) -> void:
	var icon: StatusIcon = _status_icons.get(location)
	if icon != null:
		_status_icons.erase(location)
		_sprite_layer.remove_child(icon.sprite)
		icon.sprite.queue_free()


func refresh_building_status(location: int) -> void:
	if _update_building_status(location):
		_sort_sprites()


func _update_building_status(location: int) -> bool:
	if _tactic_status.erase(location) and location == _hovered_object:
		hover_changed.emit(true)
	var site := state.building(location)
	if site == null:
		_remove_status_icon(location)
		return false
	return _sync_status_icon(location, site.military_status, site.building_type, geometry.ground_point(site.cell))


func _show_garrison(id: int, plate: BuildingLabel, values: Vector3i, maximum: int) -> void:
	var soldiers := values.x
	if _site_observers.has(id):
		soldiers = Vision.estimate(state, id, _site_observers[id], soldiers)
	plate.update_values(soldiers, values.y, values.z, maximum)


func show_battle_values(event: Dictionary) -> void:
	var values: Dictionary = event["unit_values"]
	for id: int in values:
		var plate := _map_label(id)
		var strength: Vector2i = values[id]
		if plate == null or not intelligence_visible(id):
			continue
		if id >= 250:
			if plate.army_values() == strength:
				continue
			plate.update_army_values(strength.x, strength.y)
		else:
			var previous := plate.building_values()
			var wall: int = event.get("wall_remaining", previous.z)
			var current := Vector3i(strength.x, strength.y, wall)
			_siege_values[id] = current
			_show_garrison(id, plate, current, state.building(id).max_durability)
			if previous == plate.building_values():
				continue
		if _hovered_object == id:
			hover_changed.emit(true)


func play_tactic_status(event: Dictionary) -> void:
	var status := int(event["military_status"])
	var location := int(event["army"] if event.has("army") else event["building"])
	if status == 1:
		show_status_recovery(location)
		return
	if event.has("army"):
		var army: GameState.Army = state.armies.get(location)
		if army == null or not _army_labels.has(army.id):
			return
		var types: Dictionary = _army_art.sprite_types_at(state, army, _terrain, event["position"])
		if types["error"] != OK:
			return
		if _sync_status_icon(location, status, int(types["types"][0]), battle_effect_anchor(event)):
			_sort_sprites()
	else:
		var site := state.building(location)
		if site == null:
			return
		if _sync_status_icon(location, status, site.building_type, geometry.ground_point(site.cell)):
			_sort_sprites()
	_tactic_status[location] = status
	if location == _hovered_object:
		hover_changed.emit(true)


func show_status_recovery(location: int) -> void:
	# Recovery has no icon, but must still override yesterday's disorder.
	_remove_status_icon(location)
	_tactic_status[location] = 1
	if location == _hovered_object:
		hover_changed.emit(true)


func _animate_status_icons(tick: int) -> void:
	if tick < _status_icons_due or _status_icons.is_empty():
		return
	_status_icons_due = tick + STATUS_FRAME_MS
	for id in _status_icons:
		var icon := _status_icons[id]
		if icon.last_frame_at < 0:
			icon.last_frame_at = tick
			continue
		var steps := (tick - icon.last_frame_at) / STATUS_FRAME_MS
		if steps > 0:
			# Three successive entries can share the last image of the strip.
			icon.sequence_index = (icon.sequence_index + steps) % icon.frames.size()
			icon.sprite.frame = icon.frames[icon.sequence_index]
			icon.last_frame_at = tick
		else:
			_status_icons_due = mini(_status_icons_due, icon.last_frame_at + STATUS_FRAME_MS)


func _sync_city_area_marker(army: GameState.Army, position: Vector2i, size: int, anchor: Vector2i) -> void:
	var cell := position / 5
	var area: Dictionary = _terrain.in_controlled_city_area(state, army.owner, cell.y * _terrain.width + cell.x)
	if not area.get("value", false):
		_remove_city_area_marker(army.id)
		return
	var marker: CityAreaMarker = _city_area_markers.get(army.id)
	if marker == null or marker.size != size:
		_remove_city_area_marker(army.id)
		var original := _art.army_city_area_marker(size)
		marker = CityAreaMarker.new()
		marker.sprite = MapBackdropSprite.new()
		marker.sprite.centered = false
		marker.sprite.texture = original["texture"]
		marker.sprite.material = _city_area_material
		marker.sprite.hframes = 8
		marker.sprite.visible = intelligence_visible(army.id)
		marker.size = size
		marker.offset = original["offset"]
		_city_area_markers[army.id] = marker
		_city_markers_due = 0
		_sprite_layer.add_child(marker.sprite)
	_position_city_area_marker(marker, anchor)


func _position_city_area_marker(marker: CityAreaMarker, anchor: Vector2i) -> void:
	marker.sprite.position = Vector2(anchor + marker.offset)
	marker.sprite.set_meta("draw_order", anchor.y + CITY_AREA_DRAW_OFFSET)


func _remove_city_area_marker(army_id: int) -> void:
	var marker: CityAreaMarker = _city_area_markers.get(army_id)
	if marker != null:
		_city_area_markers.erase(army_id)
		_sprite_layer.remove_child(marker.sprite)
		marker.sprite.queue_free()


func _animate_city_area_markers(tick: int) -> void:
	if tick < _city_markers_due or _city_area_markers.is_empty():
		return
	_city_markers_due = tick + CITY_AREA_FRAME_MS
	for id in _city_area_markers:
		var marker := _city_area_markers[id]
		if _refresh_loop(marker.sprite, marker.last_frame_at, tick, CITY_AREA_FRAME_MS):
			marker.last_frame_at = tick
		else:
			_city_markers_due = mini(_city_markers_due, marker.last_frame_at + CITY_AREA_FRAME_MS)


func _remove_army_label(id: int) -> void:
	var label: BuildingLabel = _army_labels.get(id)
	if label != null:
		_army_labels.erase(id)
		_label_layer.remove_child(label)
		label.queue_free()


func _sort_sprites(layer: Node2D = _sprite_layer) -> void:
	_order_sprites(layer, layer.get_children(), true)


func _order_sprites(layer: Node2D, sprites: Array[Node], in_sibling_order: bool) -> void:
	# Input order breaks depth ties. The single-move shortcuts apply only
	# when the input already matches the actual sibling indices.
	var keys := PackedInt64Array()
	keys.resize(sprites.size())
	var split := 0 if in_sibling_order else -1
	for i in sprites.size():
		keys[i] = (int(sprites[i].get_meta("draw_order")) << 32) | i
		if i > 0 and keys[i] < keys[i - 1]:
			split = i if split == 0 else -1
	if split == 0:
		return
	# A waypoint or a new effect often breaks an otherwise ordered layer
	# at one boundary. Move that sprite, not every sibling it crosses.
	if split > 0:
		if split == 1 or keys[split - 2] < keys[split]:
			var forward := keys.slice(split).bsearch(keys[split - 1])
			layer.move_child(sprites[split - 1], split - 1 + forward)
			return
		if split + 1 == keys.size() or keys[split - 1] < keys[split + 1]:
			var backward := keys.slice(0, split).bsearch(keys[split])
			layer.move_child(sprites[split], backward)
			return
	keys.sort()
	for i in keys.size():
		var sprite := sprites[keys[i] & 0xffffffff]
		if sprite.get_index() != i:
			layer.move_child(sprite, i)


func _add_army_sprite(sprite: Sprite2D, order: int) -> void:
	sprite.set_meta("draw_order", order)
	_sprite_layer.add_child(sprite)
	var id := int(sprite.get_meta("unit_id"))
	_sprites_by_army.get_or_add(id, []).append(sprite)
	_army_pick_bounds.erase(id)
	# Attack and idle strips can have different frame sizes.
	sprite.texture_changed.connect(_invalidate_army_bounds.bind(id))


func _invalidate_army_bounds(id: int) -> void:
	_army_pick_bounds.erase(id)
	# Returning from an attack can replace the idle strip and restart its clock.
	_army_frames_due = 0
	_refresh_army_outlines()


## A movement record changes only the map presentation. The execution host
## commits the corresponding candidate state after its event stream finishes.
func begin_army_motion(army_id: int, from: Vector2i, to: Vector2i, defer_sort := false) -> Error:
	var prepared := prepare_army_motion(army_id, from, to)
	if prepared["error"] != OK:
		return prepared["error"] as Error
	var army: GameState.Army = state.armies.get(army_id)
	var old_rect: Rect2i = prepared["old_rect"]
	var old_types: PackedInt32Array = prepared["types"]
	var identity: Dictionary = prepared["identity"]
	var old_point: Vector2i = prepared["old_point"]
	var new_point: Vector2i = prepared["new_point"]
	var direction: int = prepared["direction"]
	var marker_path: String = prepared["marker_path"]
	# The motion can start after the map tick. Do not carry a stationary
	# combat effect into the first moving frame alongside the ship wake.
	army_battle_effects.remove_for(army_id)
	var bodies := []
	for animation: Dictionary in _actors_by_army[army_id]:
		var sprite: Sprite2D = animation["sprite"]
		var graphic: int = int(sprite.get_meta("graphic_base")) + direction
		sprite.texture = _unit_texture(graphic)
		assert(sprite.texture != null, "missing unit graphic %d" % graphic)
		animation["heading"] = direction
		animation["unit_heading"] = direction
		var initial: Vector2i = old_point + animation["flat_offset"]
		var layer: int = animation["layer"]
		var ordinal: int = animation["ordinal"]
		var amplitude := ArmyArtClass.formation_amplitude(army.morale, layer, ordinal)
		var delay := mini(_rng.randi_range(0, 799) * amplitude / 10000, 8)
		var queue: Array[Vector2i] = []
		for i in mini(delay, 7):
			queue.append(initial)
		bodies.append({"animation": animation, "initial": initial, "current": initial, "queue": queue,
			"lead": layer == 0 and ordinal == 0})
	var flags := _rebuild_army_flags(army, old_rect, old_types, direction, identity)
	var old_anchor: Vector2i = _army_art._raised(old_point)
	var label_offset := _army_label_offset(old_rect, old_types[0], direction, old_anchor)
	# Use the new logical tile while the anchor interpolates from the former position.
	_sync_city_area_marker(army, to, int(prepared["new_size"]), old_anchor)
	_position_army_label(army_id, old_anchor, label_offset)
	var marker := MapBackdropSprite.new()
	marker.centered = false
	if not _movement_textures.has(marker_path):
		_movement_textures[marker_path] = _load_texture(marker_path)
	marker.texture = _movement_textures[marker_path]
	marker.material = _movement_material
	marker.position = Vector2(_army_art._raised(old_point)) - marker.texture.get_size() / 2
	marker.set_meta("draw_order", _army_art._raised(old_point).y + 20000)
	_sprite_layer.add_child(marker)
	_army_motion[army_id] = {"from": from, "to": to, "old_point": old_point, "new_point": new_point,
		"old_anchor": _army_art._raised(old_point), "new_anchor": _army_art._raised(new_point), "direction": direction,
		"bodies": bodies, "flags": flags, "marker": marker, "step": 0, "finished": false, "sound_type": old_types[0],
		"arrival_formation": prepared["arrival_formation"], "label_offset": label_offset}
	speech.set_visual_anchor(army_id, _army_art._raised(old_point), direction)
	if not defer_sort:
		_sort_sprites()
	return OK


func displayed_formation(army: GameState.Army, definition: ArmyDefinitions) -> Dictionary:
	# The hull replaces the walking formation at the end of the movement,
	# before the simulated day commits the new position.
	var motion: Dictionary = _army_motion.get(army.id, {})
	var position: Vector2i = motion["to"] if motion.get("finished", false) else army.position
	var cell := position / 5
	var water: bool = _terrain.terrain_groups[cell.y * _terrain.width + cell.x] == 4
	var status := displayed_status(army.id, army)
	var order := 52 if status in [4, 7] else army.order_type
	return definition.effective_formation(army.formation, army.ship, status, order, water)


func prepare_army_motion(army_id: int, from: Vector2i, to: Vector2i) -> Dictionary:
	var army: GameState.Army = state.armies.get(army_id)
	if army == null or army.position != from or _army_motion.has(army_id):
		return {"error": ERR_INVALID_PARAMETER}
	var old_rect := ArmyGeometry.subcell_rect(army, _terrain)
	var new_rect := ArmyGeometry.subcell_rect_at(army, _terrain, to)
	var old_types: Dictionary = _army_art.sprite_types(state, army, _terrain)
	var new_types: Dictionary = _army_art.sprite_types_at(state, army, _terrain, to)
	if old_types["error"] != OK or new_types["error"] != OK:
		return {"error": ERR_UNAVAILABLE}
	var identity: Dictionary = _army_art.flag_identity(state, army)
	if identity["error"] != OK:
		return {"error": ERR_UNAVAILABLE}
	var old_point: Vector2i = _army_art._project_rect(old_rect)
	var new_point: Vector2i = _army_art._project_rect(new_rect)
	var direction: int = _army_art.movement_heading(old_point, new_point)
	var arrival := {}
	if old_rect.size != new_rect.size or old_types["types"] != new_types["types"]:
		var result: Dictionary = _army_art.components(new_rect, new_types["types"], PackedInt32Array([0, 0, 0, 0, 0]), direction)
		if result["error"] != OK:
			return result
		arrival = {"rectangle": new_rect, "types": new_types["types"], "identity": identity, "components": result["components"]}
	var definition := ArmyDefinitions.new(state.scenario_id, state)
	var formation := displayed_formation(army, definition)
	if formation["error"] != OK or int(formation["formation"]) < 0:
		return {"error": ERR_UNAVAILABLE}
	var width: int = definition.formation_parameter(int(formation["formation"]), "sector")
	var marker_path := "res://imported/sprites/unit/movement_%d_%d.png" % [width, direction]
	if not _movement_textures.has(marker_path) and not FileAccess.file_exists(marker_path):
		return {"error": ERR_UNAVAILABLE}
	if not _actors_by_army.has(army_id):
		return {"error": ERR_UNAVAILABLE}
	return {"error": OK, "old_rect": old_rect, "types": old_types["types"], "identity": identity,
		"old_point": old_point, "new_point": new_point, "direction": direction, "marker_path": marker_path,
		"arrival_formation": arrival, "new_size": new_rect.size.x}


func set_army_motion_step(ids: Array[int], step: int) -> Error:
	if step < 1 or step > 10:
		return ERR_INVALID_PARAMETER
	for id in ids:
		var current: Dictionary = _army_motion.get(id, {})
		if current.is_empty() or current["finished"] or step != int(current["step"]) + 1:
			return ERR_INVALID_PARAMETER
	# Observers and targets move together. Evaluate sight once at their new positions
	# before emitting wakes, dust or march sounds for this step.
	for id in ids:
		_move_formation(id, step)
	refresh_vision(true)
	var now := WindowPlayback.playback_msec()
	for id in ids:
		if intelligence_visible(id):
			_play_march_effects(id, step, now)
	_sort_sprites()
	_sort_sprites(_label_layer)
	return OK


func _move_formation(army_id: int, step: int) -> void:
	_army_pick_bounds.erase(army_id)
	var motion: Dictionary = _army_motion[army_id]
	var first: Vector2i = motion["old_point"]
	var second: Vector2i = motion["new_point"]
	var center := first + (second - first) * step / 10
	var bodies: Array = motion["bodies"]
	for index in bodies.size():
		var body: Dictionary = bodies[index]
		var point: Vector2i = center + body["animation"]["flat_offset"]
		if point == body["current"]:
			continue
		if body["lead"]:
			_set_moving_body(body, point)
		else:
			var queue: Array = body["queue"]
			if not queue.is_empty():
				_set_moving_body(body, queue.pop_front())
			queue.append(point)
			body["animation"]["follower_index"] = index
			if queue.size() > 7:
				queue.pop_front()
	var anchor: Vector2i = motion["old_anchor"] + (Vector2i(motion["new_anchor"]) - Vector2i(motion["old_anchor"])) * step / 10
	for flag: Dictionary in motion["flags"]:
		var sprite: Sprite2D = flag["sprite"]
		sprite.position = Vector2(anchor + Vector2i(flag["offset"]))
		sprite.set_meta("draw_order", anchor.y + int(flag["order_offset"]))
	var marker: Sprite2D = motion["marker"]
	marker.position = Vector2(anchor) - marker.texture.get_size() / 2
	marker.set_meta("draw_order", anchor.y + 20000)
	var wake: Sprite2D = _ship_wakes.get(army_id)
	if wake != null:
		wake.position = Vector2(anchor + Vector2i(wake.get_meta("wake_offset")))
		wake.set_meta("draw_order", anchor.y + 20000)
	motion["step"] = step
	motion["anchor"] = anchor
	_position_army_label(army_id, anchor, motion["label_offset"])
	hover_changed.emit(false)
	# Following a moving unit restores normal depth without changing text selection.
	_army_labels[army_id].z_index = 0
	speech.set_visual_anchor(army_id, anchor, int(motion["direction"]))


func _play_march_effects(army_id: int, step: int, now: int) -> void:
	var motion: Dictionary = _army_motion[army_id]
	if battle_effect_visible(motion["anchor"], false):
		for body: Dictionary in motion["bodies"]:
			army_march_effects.emit_for(army_id, body["animation"], now)
	if step == 1 and siege_effects._ambience_active:
		var army: GameState.Army = state.armies[army_id]
		if (army.military_flags & (1 | 4 | 0x400000)) == 0:
			siege_effects.army_audio.play_march(army_id, motion["sound_type"], battle_sound_controls(motion["old_anchor"]), _rng)


func finish_army_motion(army_id: int) -> Error:
	if not _army_motion.has(army_id) or int(_army_motion[army_id]["step"]) != 10:
		return ERR_INVALID_PARAMETER
	var motion: Dictionary = _army_motion[army_id]
	motion["finished"] = true
	hover_changed.emit(true)
	var marker: Sprite2D = motion["marker"]
	_sprite_layer.remove_child(marker)
	marker.queue_free()
	motion["marker"] = null
	var arrival: Dictionary = motion["arrival_formation"]
	if not arrival.is_empty():
		# The original rebuilds the formation as soon as the movement reaches
		# the other terrain. Replace both the old bodies and their flag anchors.
		var flag_clocks := _remove_army_sprites(army_id)
		motion["bodies"].clear()
		motion["flags"].clear()
		_add_army_formation(state.armies[army_id], arrival["rectangle"], arrival["types"],
			motion["direction"], arrival["identity"], arrival["components"], {}, flag_clocks)
		_refresh_army_outlines()
		_sort_sprites(_label_layer)
	var added := _sync_army_battle_effect(army_id, WindowPlayback.playback_msec())
	if added or not arrival.is_empty():
		_sort_sprites()
	return OK


func army_motions_settled() -> bool:
	for motion: Dictionary in _army_motion.values():
		if not motion["finished"]:
			return false
		for body: Dictionary in motion["bodies"]:
			if not body["lead"] and not body["queue"].is_empty():
				return false
	return true


## Face the opponent and play the original attack strip of each active layer.
func prepare_attack_animation(army_id: int, position: Vector2i, target: Vector2i,
		target_footprint: Rect2i, building := false) -> Dictionary:
	var army: GameState.Army = state.armies.get(army_id)
	if army == null:
		return {"error": ERR_INVALID_PARAMETER}
	var appearance: Dictionary = _army_art.sprite_types_at(state, army, _terrain, position)
	if appearance["error"] != OK:
		return appearance
	var types: PackedInt32Array = appearance["types"]
	var lead_type := types[0]
	var footprint := ArmyGeometry.subcell_rect_at(army, _terrain, position)
	var source: Vector2i = _army_art._project_rect(footprint)
	var destination: Vector2i = _army_art._raised(_army_art._project(target))
	var facing := {}
	var direction: int = _render_headings.get(army_id, army.heading)
	if lead_type < 16:
		var aim: Vector2i = geometry.ground_point(target / 5) if building else _army_art._raised(_army_art._project_rect(target_footprint))
		direction = ArmyArtClass.movement_heading(source, aim)
		facing[army_id] = {"heading": direction, "footprint": footprint, "types": types}
	elif position != army.position:
		var previous: Vector2i = _army_art._project_rect(ArmyGeometry.subcell_rect(army, _terrain))
		direction = ArmyArtClass.movement_heading(previous, source)
	var contact := footprint.grow(5).intersects(target_footprint)
	var parts := []
	var cues := []
	var stone := {}
	var formation: Array[Dictionary] = []
	if lead_type != SiegeEffects.CATAPULT:
		var prepared: Dictionary = _army_art.components(footprint, types, PackedInt32Array([0, 0, 0, 0, 0]), direction)
		if prepared["error"] != OK:
			return prepared
		formation = prepared["components"]
	if lead_type == SiegeEffects.CATAPULT:
		var launcher: Vector2i = _army_art._raised(source) - Vector2i(0, 36)
		stone = siege_effects.prepare_stone(source, launcher, _army_art._project(target), _rng)
		if stone["error"] != OK:
			return stone
		cues.append(stone)
	for layer in types.size():
		if types[layer] != lead_type or (lead_type == SiegeEffects.CATAPULT and layer != 0):
			continue
		var bank := ArmyArtClass.attack_bank(lead_type, contact, _rng)
		if bank < 0:
			return {"error": OK, "parts": [], "cues": [], "facing": facing}
		var graphic := int(_army_art.rules["graphic_bases"][bank][lead_type]) + direction
		var texture := _unit_texture(graphic)
		if texture == null:
			return {"error": ERR_FILE_NOT_FOUND, "graphic": graphic}
		var part := {"army": army_id, "layer": layer, "texture": texture, "cycles": 1,
			"graphic_base": graphic - direction, "wait_min": 0, "wait_max": 2, "sound": null}
		if not stone.is_empty():
			part["wait_min"] = stone["delay_polls"]
			part["wait_max"] = stone["delay_polls"]
			part["sound"] = stone["sound"]
		elif contact:
			var sample := siege_effects.prepare_contact_sound(lead_type, building, _rng)
			if sample["error"] != OK:
				return sample
			part["cycles"] = 2
			part["sound"] = sample["sound"]
		parts.append(part)
	if lead_type != SiegeEffects.CATAPULT:
		var origins: Array = [null, null, null, null, null]
		for body: Dictionary in formation:
			if body["ordinal"] != 0:
				continue
			var texture := _unit_texture(body["graphic"])
			if texture == null:
				return {"error": ERR_FILE_NOT_FOUND, "graphic": body["graphic"]}
			origins[body["layer"]] = body["position"] + Vector2i(texture.get_width() / 16, texture.get_height() / 2)
		if lead_type == 14 or lead_type >= 16:
			origins.fill(origins[0])
		var volley := siege_effects.prepare_arrows(origins, _army_art._raised(source), destination, _rng)
		if volley["error"] != OK:
			return volley
		cues.append(volley)
	return {"error": OK, "parts": parts, "cues": cues, "facing": facing} if not parts.is_empty() else {"error": ERR_UNAVAILABLE}


func _unit_texture(graphic: int) -> Texture2D:
	if not _army_textures.has(graphic):
		var path := UNIT_SPRITES % graphic
		if not FileAccess.file_exists(path):
			return null
		var strip := OriginalImage.load_keyed_texture(path)
		_army_textures[graphic] = strip
		if strip != null:
			_largest_unit_frame = _largest_unit_frame.max(strip.get_size() / Vector2(8, 1))
	return _army_textures[graphic]


func prepare_garrison_counter(garrison: RefCounted, army_position: Vector2i, rock_cells: PackedInt32Array) -> Dictionary:
	var destination: Vector2i = _army_art._raised(_army_art._project(army_position))
	var anchor := geometry.ground_point(garrison.cell)
	var cue: Dictionary
	if CombatStats.uses_garrison_stones(garrison):
		var waypoints: Array[Vector2i] = []
		for square in rock_cells:
			waypoints.append(geometry.ground_point(Vector2i(square % _terrain.width, square / _terrain.width)))
		cue = siege_effects.prepare_garrison_rock(anchor, destination, waypoints)
	else:
		var heading := ArmyArtClass.movement_heading(anchor, destination)
		var environment: int = garrison.environment if garrison is GameState.City else 0
		var origins := BuildingArt.counter_arrow_origins(garrison.building_type, environment, anchor, heading)
		cue = siege_effects.prepare_arrows(origins, anchor, destination, _rng)
	if cue["error"] == OK:
		cue["garrison_anchor"] = anchor
	return cue


func play_attack_animation(attack: Dictionary) -> Dictionary:
	var turned := false
	for id: int in attack["facing"]:
		turned = _face_army_for_attack(id, attack["facing"][id]) or turned
	if turned:
		if _fog_active:
			refresh_vision()
		_sort_sprites()
	var parts := []
	var cues: Array[Dictionary] = []
	var seconds := 0.0
	for cue: Dictionary in attack["cues"]:
		if cue.has("garrison_anchor") and not battle_effect_visible(cue["garrison_anchor"], true):
			continue
		cues.append(cue)
		seconds = maxf(seconds, float(cue.get("seconds", cue["delay"])))
	for strip: Dictionary in attack["parts"]:
		for actor: Dictionary in _actors_by_army.get(strip["army"], []):
			if actor["layer"] != strip["layer"]:
				continue
			var part := strip.duplicate()
			part["sprite"] = actor["sprite"]
			part["clock"] = actor
			parts.append(part)
			seconds = maxf(seconds, 0.8 * int(part["cycles"]))
	if parts.is_empty() and cues.is_empty() and not attack["parts"].is_empty():
		return {"error": ERR_UNAVAILABLE}
	if seconds > 0.0:
		siege_effects.play(parts, cues, battle_sound_controls)
	return {"error": OK, "seconds": seconds}


func _face_army_for_attack(army_id: int, facing: Dictionary) -> bool:
	if not _army_labels.has(army_id):
		return false
	var army: GameState.Army = state.armies[army_id]
	var motion: Dictionary = _army_motion.get(army_id, {})
	var heading: int = facing["heading"]
	var current: int = _attack_headings.get(army_id, motion.get("direction", _render_headings.get(army_id, army.heading)))
	for actor: Dictionary in _actors_by_army.get(army_id, []):
		if actor["heading"] != heading or actor["unit_heading"] != heading:
			var sprite: Sprite2D = actor["sprite"]
			sprite.texture = _unit_texture(int(sprite.get_meta("graphic_base")) + heading)
			actor["heading"] = heading
			actor["unit_heading"] = heading
	if current == heading:
		return false
	_attack_headings[army_id] = heading
	var footprint: Rect2i = facing["footprint"]
	var types: PackedInt32Array = facing["types"]
	_rebuild_army_flags(army, footprint, types, heading, _army_art.flag_identity(state, army))
	var anchor: Vector2i = _army_art._raised(_army_art._project_rect(footprint))
	_position_army_label(army_id, anchor, _army_label_offset(footprint, types[0], heading, anchor))
	speech.set_visual_anchor(army_id, anchor, heading)
	return true


func battle_sound_controls(point: Vector2i) -> Dictionary:
	return OriginalAudio.positional_controls(point, _battle_view_rect())


func _army_sound_controls(army_id: int, sample: int) -> Dictionary:
	if not _army_labels.has(army_id) or not intelligence_visible(army_id):
		return {}
	var army: GameState.Army = state.armies[army_id]
	if (army.military_flags & (1 | 4 | 0x400000)) != 0:
		return {"retiring": true}
	if (sample < 30) != ((army.military_flags & Construction.SITE_OPEN) != 0):
		return {"retiring": true}
	return battle_sound_controls(speech._anchor(army_id)["position"])


func refresh_army_sounds() -> void:
	var audio := siege_effects.army_audio
	audio.refresh(_army_sound_controls)
	for army: GameState.Army in state.armies.values():
		if army.military_status == 1 and (army.military_flags & Construction.SITE_OPEN) != 0:
			var site := state.building(Construction.district_for(_terrain, army))
			if site != null:
				var sample := 22 if site.building_type >= 10 else 21
				if not audio.has_voice(army.id, sample):
					audio.play(army.id, sample, _army_sound_controls(army.id, sample))


func _battle_view_rect() -> Rect2i:
	var size := Vector2i(get_viewport_rect().size)
	return Rect2i(Vector2i(camera.get_screen_center_position()) - size / 2, size)


func battle_effect_anchor(event: Dictionary) -> Vector2i:
	var footprint: Rect2i
	if event.has("army"):
		var army: GameState.Army = state.armies[event["army"]]
		footprint = ArmyGeometry.subcell_rect_at(army, _terrain, event["position"])
	else:
		footprint = _terrain.building_rect(state, event["building"])
	return _army_art._raised(_army_art._project_rect(footprint))


func battle_effect_visible(anchor: Vector2i, building: bool) -> bool:
	var view := _battle_view_rect()
	var margin := Vector2i(200, 140) if building else Vector2i(80, 80)
	return Rect2i(view.position - margin, view.size + 2 * margin).has_point(anchor)


func set_execution_engagements(events: Array) -> void:
	var hovered_battle := _garrison_engagements.has(_hovered_object) or _presented_army_engagements.has(_hovered_object) \
			or _tactic_status.has(_hovered_object)
	_tactic_status.clear()
	var completed := _garrison_engagements.keys()
	_garrison_engagements.clear()
	for location: int in completed:
		refresh_building(location)
	_execution_engagements.clear()
	for id: int in _presented_army_engagements:
		var army: GameState.Army = state.armies.get(id)
		if army == null or not Military.combat_flag_predicate(army.military_flags):
			army_battle_effects.remove_for(id)
	_presented_army_engagements.clear()
	if hovered_battle:
		hover_changed.emit(true)
	for event: Dictionary in events:
		if event["type"] in ["field_exchange", "siege_exchange", "duel_closeup"]:
			for id: int in [int(event.get("army", -1)), int(event.get("defender", -1))]:
				if id >= 250:
					_execution_engagements[id] = true
		for id: int in event.get("battle_actors", []):
			if id >= 250:
				_execution_engagements[id] = true


func displayed_combat(location: int, flags: int) -> bool:
	# Planned exchanges are not visible until their animation starts.
	return Military.combat_flag_predicate(flags) or _garrison_engagements.has(location) or _presented_army_engagements.has(location)


func displayed_status(location: int, unit: RefCounted) -> int:
	var status: int = _tactic_status.get(location, unit.military_status)
	if status == 1 and displayed_combat(location, unit.military_flags):
		return 2
	return status


func show_garrison_engagement(location: int) -> void:
	if not _garrison_engagements.has(location):
		_garrison_engagements[location] = true
		# A tactic can already be visible while state still holds the previous day.
		var changed_layers := {}
		_refresh_building_art(location, changed_layers)
		_sort_building_layers(changed_layers)
		if _hovered_object == location:
			hover_changed.emit(true)


func show_engagements(ids: Array) -> void:
	for id: int in ids:
		if id < 250:
			if state.building(id) != null:
				show_garrison_engagement(id)
		elif state.armies.has(id) and not _presented_army_engagements.has(id):
			_presented_army_engagements[id] = true
			if _hovered_object == id:
				hover_changed.emit(true)
	_refresh_army_battle_effects(WindowPlayback.playback_msec())


func _refresh_army_battle_effects(tick: int) -> void:
	var added := false
	for id: int in _army_labels:
		added = _sync_army_battle_effect(id, tick) or added
	if added:
		_sort_sprites()


func _sync_army_battle_effect(id: int, tick: int) -> bool:
	var army: GameState.Army = state.armies[id]
	var engaged := displayed_combat(id, army.military_flags)
	if engaged and intelligence_visible(id) and (not _army_motion.has(id) or _army_motion[id]["finished"]):
		var anchor: Vector2i = speech._anchor(id)["position"]
		if battle_effect_visible(anchor, false):
			return army_battle_effects.show_for(id, anchor, _actors_by_army.get(id, []), tick)
	army_battle_effects.remove_for(id)
	return false


func _visible_ambience_armies() -> Dictionary:
	var visible := false
	var elephants: Array[Vector2i] = []
	# Formation components are appended in layer and ordinal order.
	for id: int in _actors_by_army:
		var army: GameState.Army = state.armies[id]
		if (army.military_flags & (4 | 0x400000)) == 0 and not _execution_engagements.has(id):
			continue
		var actor: Dictionary = _actors_by_army[id][0]
		if actor["layer"] != 0 or actor["ordinal"] != 0:
			continue
		var sprite: Sprite2D = actor["sprite"]
		if not sprite.visible:
			continue
		if _army_motion.has(id) and not _army_motion[id]["finished"]:
			continue
		var point: Vector2i = speech._anchor(id)["position"]
		if battle_effect_visible(point, false):
			visible = true
			if actor["body"] == 10:
				elephants.append(point)
	return {"present": visible, "elephants": elephants}


func prepare_combat_effect(event: Dictionary) -> Dictionary:
	if event["type"] == "sabotage_effect":
		var site := state.building(event["building"])
		var category := _art.type_class(site.building_type)
		if category >= 10:
			return {"error": OK, "seconds": 0.0}
		var sound := siege_effects._sound(28)
		if sound == null:
			return {"error": ERR_FILE_NOT_FOUND}
		return {"error": OK, "texture": _art.sabotage_texture(), "frames": 8, "frame_time": 0.125,
			"seconds": 1.0, "sound": sound, "anchor": geometry.ground_point(site.cell),
			"offsets": SABOTAGE_OFFSETS[category if category < 6 else 1]}
	if _combat_effect_art.is_empty():
		_combat_effect_art = JSON.parse_string(FileAccess.get_file_as_string(COMBAT_ART + "art.json"))
	var raid: bool = event["type"] == "raid_effect"
	var casting: bool = event["type"] == "tactic_activation"
	var style: Dictionary = _combat_effect_art["garrison"][str(int(event["tactic"]))] if not raid and not casting \
		else _combat_effect_art["raid" if raid else "casting"]
	var graphic := int(style["graphic"])
	var source: Dictionary = _combat_effect_art["images"][str(graphic)]
	var image_path := COMBAT_ART + "%d.png" % graphic
	var sound_path := COMBAT_ART + String(style["wave"])
	if not FileAccess.file_exists(image_path) or not FileAccess.file_exists(sound_path):
		return {"error": ERR_FILE_NOT_FOUND}
	var wave := AudioStreamWAV.load_from_buffer(FileAccess.get_file_as_bytes(sound_path))
	if wave == null or wave.stereo or wave.format != AudioStreamWAV.FORMAT_16_BITS:
		return {"error": ERR_FILE_CORRUPT}
	if not _combat_textures.has(graphic):
		_combat_textures[graphic] = OriginalImage.load_keyed_texture(image_path)
	var frames := int(source["frames"])
	var anchor: Vector2i
	var offset: Vector2i
	if raid:
		var building := state.building(event["building"])
		var category := _art.type_class(building.building_type)
		if category >= 10:
			return {"error": OK, "seconds": 0.0}
		anchor = geometry.ground_point(building.cell)
		offset = Vector2i(int(style["offset_x"]), int(style["offset_y"][category]))
	else:
		anchor = battle_effect_anchor(event)
		offset = Vector2i(-int(source["size"][0]) / frames / 2, int(style["offset_y"]))
	var frame_time := float(style["frame_ms"]) / 1000.0
	var prepared := {"error": OK, "graphic": graphic, "texture": _combat_textures[graphic], "frames": frames, "frame_time": frame_time,
		"additive": source["additive"], "sound": wave, "seconds": frame_time * frames, "anchor": anchor,
		"position": anchor + offset, "first_frame": 0,
		"building": event.has("building")}
	if raid:
		prepared["offsets"] = [offset]
	if casting:
		var marker_audio := AudioStreamWAV.load_from_buffer(FileAccess.get_file_as_bytes("res://imported/messages/sound_2.wav"))
		if marker_audio == null:
			return {"error": ERR_FILE_NOT_FOUND}
		prepared["marker_audio"] = marker_audio
		prepared["marker_point"] = geometry.ground_point(event["square"])
	return prepared


func covert_effect_playing() -> bool:
	return not _covert_sprites.is_empty()


func play_covert_effect(animation: Dictionary) -> void:
	stop_covert_effect()
	if animation["seconds"] == 0.0:
		return
	var anchor: Vector2i = animation["anchor"]
	if not battle_effect_visible(anchor, true):
		return
	var view := _battle_view_rect()
	var margin := Vector2i(192, 96)
	var expanded := Rect2i(view.position - margin, view.size + margin * 2)
	var texture: Texture2D = animation["texture"]
	var size := Vector2i(texture.get_width() / int(animation["frames"]), texture.get_height())
	for offset: Vector2i in animation["offsets"]:
		if not expanded.intersects(Rect2i(anchor + offset, size)):
			continue
		var sprite := MapBackdropSprite.new()
		sprite.centered = false
		sprite.position = anchor + offset
		sprite.texture = texture
		sprite.hframes = animation["frames"]
		sprite.frame = _rng.randi_range(0, sprite.hframes - 1)
		sprite.material = _half_additive_material
		sprite.set_meta("draw_order", anchor.y + 40000)
		_sprite_layer.add_child(sprite)
		_covert_sprites.append(sprite)
	_sort_sprites()
	siege_effects.play_positional_sound(animation["sound"], anchor, battle_sound_controls)
	_covert_interval_ms = roundi(animation["frame_time"] * 1000.0)
	_covert_last_ms = WindowPlayback.playback_msec()


func _animate_covert_effect(now: int) -> void:
	if _covert_sprites.is_empty() or _execution_playback_paused:
		return
	var steps := (now - _covert_last_ms) / _covert_interval_ms
	if steps < 1:
		return
	_covert_last_ms = now
	# Each one-shot starts at its own phase and expires at the first wrap.
	for i in range(_covert_sprites.size() - 1, -1, -1):
		var sprite := _covert_sprites[i]
		if sprite.frame + steps >= sprite.hframes:
			_covert_sprites.remove_at(i)
			_sprite_layer.remove_child(sprite)
			sprite.queue_free()
		else:
			sprite.frame += steps


func stop_covert_effect() -> void:
	for sprite in _covert_sprites:
		_sprite_layer.remove_child(sprite)
		sprite.queue_free()
	_covert_sprites.clear()


func play_tactic_activation(animation: Dictionary) -> void:
	siege_effects.play_positional_sound(animation["marker_audio"], animation["marker_point"], battle_sound_controls)
	play_tactic_effect(animation)


func play_tactic_effect(animation: Dictionary) -> Sprite2D:
	if not battle_effect_visible(animation["anchor"], animation["building"]):
		return null
	var sprite := MapBackdropSprite.new() if animation["additive"] else Sprite2D.new()
	sprite.centered = false
	sprite.material = _tactic_effect_material if animation["additive"] else _keyed_material
	var graphic: int = animation["graphic"]
	var position: Vector2i = animation["position"]
	var draw_offset := 20000 if graphic == PIT_TRAP_GRAPHIC else 40000
	sprite.set_meta("draw_order", position.y + draw_offset)
	sprite.set_meta("tactic_graphic", graphic)
	_setup_combat_effect(sprite, animation)
	_sprite_layer.add_child(sprite)
	_tactic_effects[sprite] = -1
	_sort_sprites()
	return sprite


func _setup_combat_effect(sprite: Sprite2D, animation: Dictionary) -> void:
	sprite.texture = animation["texture"]
	sprite.position = animation["position"]
	sprite.hframes = animation["frames"]
	sprite.frame = animation["first_frame"]
	sprite.show()
	siege_effects.play_positional_sound(animation["sound"], animation["anchor"], battle_sound_controls)


func _animate_tactic_effects(tick: int) -> void:
	for sprite: Sprite2D in _tactic_effects.keys():
		var last := _tactic_effects[sprite] as int
		if last < 0:
			_tactic_effects[sprite] = tick
			continue
		var elapsed := tick - last
		if elapsed < TACTIC_FRAME_MS:
			continue
		var frame := sprite.frame + elapsed / TACTIC_FRAME_MS
		if frame >= sprite.hframes:
			_tactic_effects.erase(sprite)
			_sprite_layer.remove_child(sprite)
			sprite.queue_free()
		else:
			sprite.frame = frame
			_tactic_effects[sprite] = tick


func set_execution_playback_paused(paused: bool) -> void:
	if _execution_playback_paused == paused:
		return
	_execution_playback_paused = paused
	siege_effects.set_playback_paused(paused)
	if paused:
		_covert_pause_ms = WindowPlayback.playback_msec()
	elif covert_effect_playing():
		_covert_last_ms += WindowPlayback.playback_msec() - _covert_pause_ms


func stop_tactic_effects() -> void:
	for sprite: Sprite2D in _tactic_effects:
		_sprite_layer.remove_child(sprite)
		sprite.queue_free()
	_tactic_effects.clear()


func play_army_retirement(army_id: int, dispersal: bool) -> void:
	if not intelligence_visible(army_id):
		return
	var tick := WindowPlayback.playback_msec()
	for actor: Dictionary in _actors_by_army.get(army_id, []):
		var body: int = actor["body"]
		if actor["layer"] == 0 and actor["ordinal"] == 0:
			siege_effects.play_retirement_sound(body, speech._anchor(army_id)["position"], battle_sound_controls, _rng)
		var sprite: Sprite2D = actor["sprite"]
		var point := Vector2i(sprite.position + sprite.get_rect().get_center())
		if not sprite.visible or not battle_effect_visible(point, false):
			continue
		var heading: int = actor["heading"]
		var offset: Vector2i = actor["flat_offset"]
		if dispersal:
			heading = ArmyArtClass.movement_heading(Vector2i.ZERO, offset)
		var graphic := int(_army_art.rules["graphic_bases"][2][body]) + heading
		var texture := _unit_texture(graphic)
		if texture == null:
			push_error("Original army retirement strip %d is unavailable" % graphic)
			continue
		# Detached bodies no longer receive target changes from the formation.
		_set_army_target_material(sprite, false)
		sprite.texture = texture
		sprite.remove_meta("unit_id")
		sprite.set_meta("retirement_graphic", graphic)
		_sprites_by_army[army_id].erase(sprite)
		siege_effects.play_retirement(sprite, actor, _art, tick)
	_sort_sprites()


func remove_army_presentation(army_id: int) -> void:
	_pressed_armies.erase(army_id)
	siege_effects.army_audio.remove_army(army_id)
	var motion: Dictionary = _army_motion.get(army_id, {})
	if not motion.is_empty() and is_instance_valid(motion["marker"]):
		_sprite_layer.remove_child(motion["marker"])
		motion["marker"].queue_free()
	_army_motion.erase(army_id)
	_render_headings.erase(army_id)
	_attack_headings.erase(army_id)
	_presented_army_engagements.erase(army_id)
	_remove_status_icon(army_id)
	_remove_city_area_marker(army_id)
	_remove_army_label(army_id)
	_remove_army_sprites(army_id)
	_refresh_army_outlines()
	speech.detach_owner(army_id)
	hover_changed.emit(false)


func _free_army_sprite(sprite: Sprite2D, clocks: Dictionary) -> void:
	siege_effects.remove_attack_pose(sprite)
	if _flag_sprites.has(sprite):
		_remember_flag_clock(sprite, clocks)
		_flag_sprites.erase(sprite)
	_sprite_layer.remove_child(sprite)
	sprite.queue_free()


func _remove_army_sprites(army_id: int) -> Dictionary:
	var flag_clocks := {}
	army_battle_effects.remove_for(army_id)
	_ship_wakes.erase(army_id)
	for sprite: Sprite2D in _sprites_by_army.get(army_id, []):
		_free_army_sprite(sprite, flag_clocks)
	_sprites_by_army.erase(army_id)
	_army_pick_bounds.erase(army_id)
	_actors_by_army.erase(army_id)
	_formation_outlines.erase(army_id)
	_army_animation = _army_animation.filter(func(animation: Dictionary) -> bool: return int(animation["unit_id"]) != army_id)
	return flag_clocks


func _set_moving_body(body: Dictionary, point: Vector2i, update_order := true) -> void:
	body["current"] = point
	var actor: Dictionary = body["animation"]
	actor["flat_point"] = point
	_position_army_body(actor)
	if update_order:
		actor["sprite"].set_meta("draw_order", point.y + Vector2i(actor["shift"]).y + 30000)


func _position_army_body(actor: Dictionary) -> void:
	_army_pick_bounds.erase(actor["unit_id"])
	var sprite: Sprite2D = actor["sprite"]
	var point: Vector2i = actor["flat_point"] + actor["shift"]
	var cell: Vector2i = _army_art._flat_cell(point)
	if cell != actor["flat_cell"]:
		actor["flat_cell"] = cell
		var locations := _army_art.sight_locations(cell, _terrain)
		if locations != Vector2i(-1, -1) or actor["sight_locations"] != Vector2i(-1, -1):
			_formation_outlines.erase(actor["unit_id"])
		actor["sight_locations"] = locations
	sprite.position = Vector2(_army_art.raised_at(point, cell) - Vector2i(sprite.get_meta("sprite_anchor")))


func _advance_attack_pose(part: Dictionary) -> void:
	_refresh_army_outlines()
	var actor: Dictionary = part["clock"]
	var old_heading: int = actor["heading"]
	_advance_formation(actor, true)
	if old_heading == actor["heading"]:
		return
	var sprite: Sprite2D = part["sprite"]
	var attacking: bool = sprite.texture == part["texture"]
	part["texture"] = _unit_texture(int(part["graphic_base"]) + int(actor["heading"]))
	part["idle_texture"] = _unit_texture(int(sprite.get_meta("graphic_base")) + int(actor["heading"]))
	sprite.texture = part["texture"] if attacking else part["idle_texture"]


func _advance_formation(actor: Dictionary, attacking := false) -> void:
	var army: GameState.Army = state.armies.get(actor["unit_id"])
	if army == null:
		return
	var sprite: Sprite2D = actor["sprite"]
	var follower: int = actor.get("follower_index", -1)
	var draining: bool = follower >= 0 and _army_motion[army.id]["finished"]
	var turn: ArmyArtClass.Turn = actor["turn"]
	var status: int = _tactic_status.get(army.id, army.military_status)
	var rules := _unit_animation_rules
	var heading := turn.advance(rules, actor, status,
		displayed_combat(army.id, army.military_flags), not (draining or attacking or _execution_playback_paused))
	if heading != actor["heading"]:
		actor["heading"] = heading
		if not attacking:
			sprite.texture = _unit_texture(int(sprite.get_meta("graphic_base")) + heading)
	if _execution_playback_paused:
		return
	# Pose callbacks keep the previous depth, even when they drain a queued point.
	if draining:
		# After the final point, one empty poll releases the follower.
		var body: Dictionary = _army_motion[army.id]["bodies"][follower]
		if body["queue"].is_empty():
			actor.erase("follower_index")
		else:
			_set_moving_body(body, body["queue"].pop_front(), false)
		return
	var layer: int = actor["layer"]
	actor["phase"] = (int(actor["phase"]) + layer / 2 + 6) & 255
	var amplitude := ArmyArtClass.formation_amplitude(army.morale, layer, actor["ordinal"])
	var shift := ArmyArtClass.formation_shift(rules, actor["phase"],
		actor["flat_offset"], amplitude, status)
	if actor["shift"] != shift:
		actor["shift"] = shift
		_position_army_body(actor)


func _remember_flag_clock(sprite: Sprite2D, clocks: Dictionary) -> void:
	clocks[sprite.get_meta("flag_ordinal")] = {"phase": sprite.frame % 4, "tick": _flag_sprites[sprite]}


func _rebuild_army_flags(army: GameState.Army, rectangle: Rect2i, types: PackedInt32Array, direction: int, identity: Dictionary) -> Array:
	var clocks := {}
	var sprites: Array = _sprites_by_army[army.id]
	for index in range(sprites.size() - 1, -1, -1):
		var sprite: Sprite2D = sprites[index]
		if sprite.has_meta("flag_ordinal"):
			sprites.remove_at(index)
			_free_army_sprite(sprite, clocks)
	return _add_army_flags(army.id, rectangle, types[0], direction, identity, clocks)


func _add_army_flags(id: int, rectangle: Rect2i, primary: int, direction: int, identity: Dictionary, clocks: Dictionary) -> Array:
	var output := []
	var center: Vector2i = _army_art._raised(_army_art._project_rect(rectangle))
	for ordinal in (2 if primary == 19 else 1):
		var anchor: Dictionary = _army_art.flag_anchor(rectangle, primary, direction, ordinal)
		var clock: Dictionary = clocks.get(ordinal, {})
		var phase: int = _rng.randi_range(0, 3) if clock.is_empty() else clock["phase"]
		var frame := direction * 4 + phase
		for part: BuildingArt.Part in _art.flag_parts(anchor["position"], anchor["order"], int(identity["color"]), int(identity["emblem"]), frame):
			var sprite := _make_part_sprite(part)
			sprite.set_meta("unit_id", id)
			sprite.set_meta("flag_ordinal", ordinal)
			if part.grid != Vector2i.ONE:
				_flag_sprites[sprite] = clock.get("tick", -1)
				_flags_due = 0
			_add_army_sprite(sprite, part.draw_order)
			output.append({"sprite": sprite, "offset": part.position - center, "order_offset": part.draw_order - center.y})
	return output


func _animate_ship_wakes(tick: int) -> void:
	if tick < _ship_wakes_due or _ship_wakes.is_empty():
		return
	_ship_wakes_due = tick + SHIP_WAKE_FRAME_MS
	for id: int in _ship_wakes:
		var wake := _ship_wakes[id]
		var last: int = wake.get_meta("wake_tick")
		if _refresh_loop(wake, last, tick, SHIP_WAKE_FRAME_MS):
			wake.set_meta("wake_tick", tick)
		else:
			_ship_wakes_due = mini(_ship_wakes_due, last + SHIP_WAKE_FRAME_MS)


func _animate_armies(tick := WindowPlayback.playback_msec()) -> void:
	_animate_ship_wakes(tick)
	if tick < _army_frames_due or _army_animation.is_empty():
		return
	var due := 0x7fffffffffffffff
	var changed := false
	for animation: Dictionary in _army_animation:
		var period: int = animation["period"]
		var next: int = int(animation["last"]) + period
		if tick < next:
			due = mini(due, next)
			continue
		var sprite: Sprite2D = animation["sprite"]
		if siege_effects.owns_attack_pose(sprite):
			continue
		animation["last"] = tick
		due = mini(due, tick + period)
		changed = true
		sprite.frame = (sprite.frame + 1) % 8
		_advance_formation(animation)
	# During attacks another clock owns the sprites, including their return to idle.
	_army_frames_due = 0 if siege_effects.attack_playing() else due
	if changed:
		_refresh_army_outlines()


func _add_flags(parts: Array, building_type: int, durability: int, under_construction: bool,
		environment: int, cell: Vector2i, owner: int, military_id: int) -> void:
	var force: GameState.Force = state.forces.get(owner)
	var color := force.color if force != null else BuildingArt.NEUTRAL_FLAG_COLOR
	var emblem := force.emblem if force != null else -1
	for flag: Array in _art.flags(building_type, durability, under_construction, environment,
			geometry.ground_point(cell), _season, color, emblem, _rng):
		for part: BuildingArt.Part in flag:
			parts.append([part.draw_order, parts.size(), part, military_id])


func _add_garrison_guards(parts: Array, site: RefCounted, environment: int, military_id: int) -> void:
	_has_garrison[military_id] = site.soldiers > 0
	if site.soldiers <= 0:
		return
	var anchor := geometry.ground_point(site.cell)
	for part: BuildingArt.Part in _art.guard_parts(site.building_type, site.durability, site.under_construction, environment, anchor):
		parts.append([part.draw_order, parts.size(), part, military_id])


func _building_emission_mask(location: int, site: RefCounted, durability := -1) -> int:
	if site == null:
		return 0
	var combat := displayed_combat(location, site.military_flags)
	return _art.emission_mask(site.building_type, site.durability if durability < 0 else durability, site.under_construction, combat)


func _add_building_emissions(parts: Array, location: int, site: RefCounted, mask: int) -> void:
	if mask == 0:
		_building_emission_masks.erase(location)
		return
	_building_emission_masks[location] = mask
	var city := site as GameState.City
	var environment := city.environment if city != null else 0
	var size_value := maxi(city.commerce, city.agriculture) if city != null else 0
	for part in _emission_parts(location, site, mask, site.durability, environment, size_value, site.morale):
		parts.append([part.draw_order, parts.size(), part, location])


func _emission_parts(location: int, site: RefCounted, mask: int, durability: int,
		environment: int, size_value: int, morale: int) -> Array[BuildingArt.Part]:
	var template := _art._template_index(site.building_type, durability, site.under_construction, environment)
	var flat := geometry.cell_center(site.cell)
	var raised_y := geometry.ground_point(site.cell).y
	return _art.emission_parts(site.building_type, template, BuildingArt.size_variant(size_value),
			flat, raised_y, mask, state.month, morale, location)


# The first refresh starts each clock. A late refresh consumes whole steps
# and restarts the interval without carrying the fractional remainder.
static func _refresh_loop(sprite: Sprite2D, last: int, tick: int, period: int) -> bool:
	if last < 0:
		return true
	if tick - last < period:
		return false
	sprite.frame = (sprite.frame + (tick - last) / period) % sprite.hframes
	return true


static func advance_building_frames(sprites: Dictionary[Sprite2D, int], tick: int, period: int) -> int:
	var due := tick + period
	for sprite in sprites:
		var last := sprites[sprite]
		if _refresh_loop(sprite, last, tick, period):
			sprites[sprite] = tick
		else:
			due = mini(due, last + period)
	return due


## Each flag starts on its first refresh. Late refreshes advance only once.
func _animate_flags(tick: int) -> void:
	if tick < _flags_due:
		return
	var period := _art.flag_frame_ms()
	_flags_due = tick + period
	for sprite: Sprite2D in _flag_sprites:
		var last := _flag_sprites[sprite]
		if last < 0:
			_flag_sprites[sprite] = tick
		elif tick - last >= period:
			_flag_sprites[sprite] = tick
			sprite.frame = sprite.frame / 4 * 4 + (sprite.frame + 1) % 4
		else:
			_flags_due = mini(_flags_due, last + period)


func _sprite_texture(graphic: int) -> Texture2D:
	if not _textures.has(graphic):
		_textures[graphic] = OriginalImage.load_keyed_texture(SPRITES % graphic)
	return _textures[graphic]


static func _load_texture(path: String) -> Texture2D:
	var image := OriginalImage.load_png(path)
	assert(image != null, "missing %s (run tools/import/import_original.sh)" % path)
	return ImageTexture.create_from_image(image)


static func _actor_color_material(mode_word: int) -> ShaderMaterial:
	var parameters := San9Palette.packed_color_parameters(mode_word)
	var material := ShaderMaterial.new()
	material.shader = ACTOR_COLOR_SHADER
	material.set_shader_parameter("tint_color", Vector3i(parameters.x & 255, (parameters.x >> 8) & 255, parameters.x >> 16))
	material.set_shader_parameter("tint_weight", parameters.z)
	material.set_shader_parameter("opacity", parameters.y)
	return material


# --- camera and input -------------------------------------------------------

func _resize_view() -> void:
	var old := _previous_view
	_previous_view = _view_size()
	if old != _previous_view:
		_set_camera(camera.position + (old - _previous_view) / 2.0)


func _view_size() -> Vector2:
	return get_viewport_rect().size


func _set_camera(top_left: Vector2, skip_unchanged := false) -> void:
	var view := _view_size()
	var low := Vector2(_bounds.position)
	var high := Vector2(_bounds.end) - view
	var target := Vector2(clampf(top_left.x, low.x, maxf(low.x, high.x)),
		clampf(top_left.y, low.y, maxf(low.y, high.y))).round()
	if skip_unchanged and camera.position == target:
		return
	camera.position = target
	# Keep same-tick picking and sprite captures in sync with the water and terrain bounds.
	camera.force_update_scroll()
	_refresh_visible_land()


func _refresh_army_outlines() -> void:
	_army_outlines.visible = not _army_animation.is_empty()
	if _army_outlines.visible:
		_army_outlines.queue_redraw()


# Group only consecutive bodies so overlapping outlines keep their draw order.
func _build_formation_outline(id: int) -> FormationOutline:
	var outline := FormationOutline.new()
	var runs := outline.runs
	var origins := Rect2()
	for actor: Dictionary in _actors_by_army[id]:
		if actor["sight_locations"] == Vector2i(-1, -1):
			continue
		var sprite: Sprite2D = actor["sprite"]
		if runs.is_empty():
			origins.position = sprite.position
		else:
			origins = origins.expand(sprite.position)
		if runs.is_empty() or runs[-1].cell != actor["flat_cell"]:
			runs.append(OutlineRun.new(actor))
		runs[-1].sprites.append(sprite)
	outline.origins = origins
	_formation_outlines[id] = outline
	return outline


func _visible_outline_bodies(view: Rect2) -> Array[Sprite2D]:
	var bodies: Array[Sprite2D] = []
	# Sprite origins drift by at most one diamond until their cell changes.
	# Allow for the largest loaded attack or idle frame extending right/down.
	const DRIFT := MapGeometry.CELL_SIZE
	var reach := view.grow_individual(_largest_unit_frame.x + DRIFT.x, _largest_unit_frame.y + DRIFT.y,
			DRIFT.x, DRIFT.y)
	# A building may disappear without a soldier moving. Only cache occupancy for this draw.
	var occlusion: Dictionary[Vector2i, bool] = {}
	for id: int in _actors_by_army:
		var outline: FormationOutline = _formation_outlines.get(id)
		if outline == null:
			outline = _build_formation_outline(id)
		if not reach.intersects(outline.origins, true):
			continue
		for run: OutlineRun in outline.runs:
			var cell := run.cell
			var blocked: Variant = occlusion.get(cell)
			if blocked == null:
				blocked = _army_art.cell_occluded(cell, run.locations, state, _hidden_sites)
				occlusion[cell] = blocked
			if blocked:
				for sprite: Sprite2D in run.sprites:
					if not sprite.visible:
						continue
					# Army bodies are anchored at the top left. Only a partial
					# overlap needs the exact frame dimensions.
					var origin := sprite.position
					if view.has_point(origin) or view.intersects(Rect2(origin, sprite.get_rect().size)):
						bodies.append(sprite)
	return bodies


func _draw_army_outlines() -> void:
	var view := Rect2(camera.position, _view_size())
	for sprite in _visible_outline_bodies(view):
		var dest := Rect2(sprite.position, sprite.get_rect().size)
		var source := Rect2(Vector2(sprite.frame * dest.size.x, 0), dest.size)
		_army_outlines.draw_texture_rect_region(sprite.texture, dest, source)


func _process(_delta: float) -> void:
	# Never defer visible tiles. Spread only speculative decodes across frames.
	_advance_land_prefetch()
	var now := WindowPlayback.playback_msec()
	_animate_water(now)
	_animate_flags(now)
	_animate_order_markers(now)
	_animate_sortie_markers(now)
	if now >= _guards_due:
		_guards_due = advance_building_frames(_garrison_guards, now, _art.guard_frame_ms())
	if now >= _emissions_due:
		_emissions_due = advance_building_frames(_building_emissions, now, BuildingArt.EMISSION_FRAME_MS)
	_animate_status_icons(now)
	_animate_city_area_markers(now)
	_animate_tactic_effects(now)
	_animate_covert_effect(now)
	# Camera, vision, formation and engagement changes sync membership before drawing.
	# Between those changes only the existing effects need to advance.
	army_battle_effects.advance(now)
	army_march_effects.advance(now)
	siege_effects.advance_retirements(now, battle_sound_controls)
	siege_effects.advance_execution_ambience(now, _visible_ambience_armies, battle_sound_controls, _army_sound_controls, _rng)
	_animate_armies()
	_animate_labels(now)
	var direction := Vector2.ZERO
	if get_viewport().gui_get_hovered_control() == null:
		direction = _edge_direction(get_viewport().get_mouse_position())
	_advance_edge_scroll(direction, now)
	_update_cursor(direction)


func _advance_edge_scroll(direction: Vector2, now: int) -> void:
	if now < _next_edge_scroll_at:
		return
	# Advance to the next interval after a late frame without replaying missed moves.
	_next_edge_scroll_at = now + EDGE_SCROLL_INTERVAL_MS - (now - _next_edge_scroll_at) % EDGE_SCROLL_INTERVAL_MS
	if direction == Vector2.ZERO:
		return
	if not _edge_scroll_repeating and _first_edge_scroll_at >= 0 and now - _first_edge_scroll_at <= EDGE_SCROLL_START_PAUSE_MS:
		return
	_set_camera(camera.position + direction * EDGE_SCROLL_PIXELS, true)
	if _first_edge_scroll_at < 0:
		_first_edge_scroll_at = now
	else:
		_edge_scroll_repeating = true


func _edge_direction(mouse: Vector2) -> Vector2:
	var view := _view_size()
	# Touch pans directly. The edge strip only suppresses tooltips when a mouse can scroll it.
	if not _edge_pointer_ready or not pointer_active or not Rect2(Vector2.ZERO, view).has_point(mouse):
		return Vector2.ZERO
	var direction := Vector2.ZERO
	if mouse.x < EDGE and camera.position.x > _bounds.position.x:
		direction.x = -1
	elif view.x - mouse.x <= EDGE and camera.position.x + view.x < _bounds.end.x:
		direction.x = 1
	if mouse.y < EDGE and camera.position.y > _bounds.position.y:
		direction.y = -1
	elif view.y - mouse.y <= EDGE and camera.position.y + view.y < _bounds.end.y:
		direction.y = 1
	return direction


func _pan_touch_to(point: Vector2) -> void:
	if not _cursor_pressed or not _touch_origin.is_finite() or not pointer_active or not get_viewport_rect().has_point(point):
		return
	var offset := point - _touch_origin
	if touch_panning or offset.length() > TOUCH_SLOP:
		touch_panning = true
		_set_camera(_touch_camera - offset, true)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed and _touch_origin.is_finite():
		# Godot sends the emulated mouse press first. The first finger may
		# have any WebKit identifier, including a nonzero one.
		if _touch_index == -1:
			_touch_index = event.index
		elif event.index != _touch_index:
			cancel_pointer_press()
	if event is InputEventMouseMotion and event.device == InputEvent.DEVICE_ID_EMULATION:
		_pan_touch_to(event.position)
	if OS.has_feature("web") and event is InputEventMouseMotion \
			and event.device != InputEvent.DEVICE_ID_EMULATION and event.relative != Vector2.ZERO:
		_edge_pointer_ready = true
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT] \
			and (event.pressed or event.is_canceled()):
		_pressed_armies.clear()
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		# A fast swipe can end between motion samples. Finish the pan before
		# releasing capture so the same gesture cannot select or open a menu.
		if not event.pressed and not event.is_canceled() and event.device == InputEvent.DEVICE_ID_EMULATION:
			_pan_touch_to(event.position)
		if not event.pressed and (event.is_canceled() or touch_panning or not get_viewport_rect().has_point(event.position)):
			cancel_pointer_press()
			return
		_map_release_pending = not event.pressed and _cursor_pressed
		touch_panning = false
		_cursor_pressed = false


func _notification(what: int) -> void:
	# WebKit retains the last canvas position through suspension and rotation.
	# Wait for fresh motion before scrolling from that edge again.
	if what == NOTIFICATION_PAUSED and OS.has_feature("web"):
		_edge_pointer_ready = false
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_WM_MOUSE_EXIT:
		cancel_pointer_press()


func cancel_pointer_press() -> void:
	_touch_origin = Vector2.INF
	_touch_index = -1
	touch_panning = false
	_cursor_pressed = false
	_map_release_pending = false
	_pressed_armies.clear()
	_first_edge_scroll_at = -1
	_edge_scroll_repeating = false


func _unhandled_input(event: InputEvent) -> void:
	if not pointer_active:
		return
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		if event.is_canceled() or not get_viewport_rect().has_point(event.position):
			return
		var point: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			cancel_pointer_press()
			if event.device == InputEvent.DEVICE_ID_EMULATION:
				_touch_origin = event.position
				_touch_camera = camera.position
				_touch_time = Time.get_ticks_msec()
			speech.dismiss_at(Vector2i(point))
		if event.pressed and state.is_command_phase():
			_army_press_point = point
			_army_press_button = event.button_index
			_army_press_touch = event.device == InputEvent.DEVICE_ID_EMULATION and event.button_index == MOUSE_BUTTON_LEFT
			_pressed_armies = _visible_armies_at(point)
		if event.button_index == MOUSE_BUTTON_RIGHT:
			return
		_cursor_pressed = event.pressed
		if not event.pressed and _map_release_pending and _touch_origin.is_finite():
			var moved := _touch_origin.distance_to(event.position) > TOUCH_SLOP
			_touch_origin = Vector2.INF
			_map_release_pending = false
			if moved:
				return
			if Time.get_ticks_msec() - _touch_time >= TOUCH_HOLD_MS:
				map_held.emit(event.position)
			else:
				_click(point, event.position, false)
		elif not event.pressed and _map_release_pending and _edge_direction(event.position) == Vector2.ZERO:
			_click(point, event.position, event.alt_pressed)
	elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		speech.dismiss_at(Vector2i(get_global_transform_with_canvas().affine_inverse() * event.position))


func _click(point: Vector2, viewport_point: Vector2, compact: bool) -> void:
	var cell := geometry.cell_at(point)
	var targets: Array[int] = []
	if exploration_targets.is_valid():
		targets = exploration_targets.call()
	if not targets.is_empty():
		var region := _visible_region_at(cell)
		if region in targets:
			exploration_region_clicked.emit(region)
		return
	if is_construction_picker_open.is_valid() and is_construction_picker_open.call():
		empty_clicked.emit(cell)
		return
	var eligible: Variant = map_target_ids.call() if map_target_ids.is_valid() else null
	var candidates := _release_candidates(point, MOUSE_BUTTON_LEFT)
	var empty_ground := candidates.is_empty()
	if eligible != null:
		candidates = candidates.filter(func(id: int) -> bool: return id in eligible)
	else:
		candidates = candidates.filter(func(id: int) -> bool:
			return id < 250 or (state.is_command_phase() and FieldAdvanceOrder.can_select(state, state.armies.get(id))))
		var owned := candidates.filter(func(id: int) -> bool:
			var item: RefCounted = state.armies[id] if id >= 250 else state.building(id)
			return Vision.player_owned(state, item.owner) if _fog_active else item.owner == state.player_force)
		if _fog_active or not owned.is_empty():
			candidates = owned
	if candidates.size() > 1:
		overlapping_objects_clicked.emit(candidates, viewport_point, compact)
	elif candidates.size() == 1:
		_emit_object_click(candidates[0], viewport_point)
	elif eligible == null or empty_ground:
		empty_clicked.emit(cell)


func _emit_object_click(site: int, point: Vector2) -> void:
	if site >= 250:
		army_clicked.emit(site, point)
	elif site >= 50:
		facility_clicked.emit(site - 50, point)
	else:
		city_clicked.emit(site, point)


func _building_footprint_at(cell: Vector2i) -> int:
	for city: GameState.City in state.cities.values():
		if city.cell_rect.has_point(cell):
			return city.id
	for facility: GameState.Facility in state.facilities.values():
		# A removal cue hides the site before the day commits its new state.
		if facility.cell_rect.has_point(cell) and not _hidden_sites.has(facility.id + 50):
			return facility.id + 50
	return -1


func _visible_region_at(cell: Vector2i) -> int:
	if not geometry.contains(cell):
		return -1
	var square: int = cell.y * _terrain.width + cell.x
	return -1 if not _terrain.contains(square) or _hidden_region_names[square] != 0 else _terrain.region_location(square)


func hovered_region(point: Vector2) -> int:
	return _visible_region_at(geometry.cell_at(get_global_transform_with_canvas().affine_inverse() * point))


func _load_sortie_marker_art() -> void:
	_sortie_marker_loaded = true
	for kind: String in ["attack", "advance"]:
		var art: Dictionary = _art.target_marker(kind)
		if not art.is_empty():
			_sortie_marker_art[kind] = art


func _sync_sortie_markers() -> void:
	var selection: RefCounted = sortie_marker_selection.call() if sortie_marker_selection.is_valid() else null
	var ids: Array[int] = []
	if selection != null:
		ids = _order_targets
	var force_id: int = selection.force_id if selection != null else -1
	if ids == _sortie_marker_ids and force_id == _sortie_marker_force:
		return
	_remove_preview_sprites(_sortie_marker_layer)
	_sortie_marker_ids = ids.duplicate()
	_sortie_marker_force = force_id
	if selection == null:
		return
	if not _sortie_marker_loaded:
		_load_sortie_marker_art()
	if _sortie_marker_art.is_empty():
		return
	_sortie_marker_last_tick = -1
	for id: int in ids:
		var intercept := id >= 250
		var target: RefCounted = state.armies.get(id) if intercept else state.building(id)
		if target == null or not intelligence_visible(id):
			continue
		# Follow the actual sortie order's friendly advance versus attack decision.
		var owner: GameState.Force = state.forces.get(target.owner)
		var obstacle := target is GameState.Facility and BuildingTypes.is_obstacle_type(target.building_type)
		var kind := "advance" if not intercept and not obstacle and owner != null and owner.parent_force == force_id else "attack"
		var art: Dictionary = _sortie_marker_art.get(kind, {})
		if art.is_empty():
			continue
		var position: Vector2i
		if intercept:
			var rectangle: Rect2i = ArmyGeometry.subcell_rect_at(target, _terrain, target.position)
			position = _army_art._raised(_army_art._project_rect(rectangle)) + _art.target_marker_unit_offset()
		else:
			position = geometry.cell_center(target.cell) + _art.target_marker_building_offset(target.building_type)
			var sampled := geometry._flat_cell_at(Vector2(position))
			position.y -= (geometry.level(sampled) - 1) * MapGeometry.LEVEL_HEIGHT
		var marker := Sprite2D.new()
		marker.name = "SortieMarker_%d" % id
		marker.centered = false
		marker.texture = art["texture"]
		marker.hframes = int(art["columns"])
		marker.position = Vector2(position)
		marker.set_meta("frame_ms", int(art["frame_ms"]))
		_sortie_marker_layer.add_child(marker)


func set_exploration_targets(targets: Array[int], hovered: int) -> void:
	# Reuse the existing terrain-only dimming pass while an order target is
	# picked on the map. Actor-specific candidate/fog materials remain separate.
	_sync_sortie_markers()
	var order_dim: bool = not _order_targets.is_empty() and map_target_ids.is_valid() and map_target_ids.call() != null
	var mode_changed := _order_terrain_dim != order_dim
	_order_terrain_dim = order_dim
	var darken := not targets.is_empty() or _construction_preview_type >= 0 or order_dim
	if not darken:
		_region_hover = hovered
		if _region_darken.visible:
			_region_targets = targets
			_region_darken.hide()
			_region_overlay.hide()
		return
	if _region_mesh == null:
		_region_mesh = OriginalImage.load_keyed_texture(REGION_ART + "mesh-variants.png")
	var view := Rect2(camera.position, _view_size())
	# Pointer movement changes the highlight, not the eligible terrain beneath it.
	var terrain_changed := not _region_darken.visible or _region_view != view or _region_targets != targets or mode_changed
	if terrain_changed:
		_region_targets = targets
		_region_view = view
		_region_darken.show()
		_region_darken.queue_redraw()
	if terrain_changed or _region_hover != hovered:
		_region_hover = hovered
		_region_overlay.visible = not targets.is_empty() and hovered >= 0
		if _region_overlay.visible:
			_region_overlay.queue_redraw()


func _draw_region_mesh(layer: Node2D, hover: bool) -> void:
	var expanded := _region_view.grow(160)
	var min_cell := geometry._flat_cell_at(Vector2(expanded.position.x, expanded.position.y))
	var max_cell := geometry._flat_cell_at(expanded.end)
	var min_row := geometry._flat_cell_at(Vector2(expanded.end.x, expanded.position.y)).y
	var max_row := geometry._flat_cell_at(Vector2(expanded.position.x, expanded.end.y)).y
	for y in range(maxi(0, min_row), mini(geometry.cells.y, max_row + 1)):
		for x in range(maxi(0, min_cell.x), mini(geometry.cells.x, max_cell.x + 1)):
			var cell := Vector2i(x, y)
			var point := Vector2(geometry.ground_point(cell))
			if not expanded.has_point(point):
				continue
			var square: int = y * _terrain.width + x
			if not (_order_terrain_dim and not hover):
				if _construction_preview_type >= 0 and not hover:
					if not _terrain.contains(square) or Construction.district_at(state, _terrain, _construction_preview_type, cell) >= 0:
						continue
				else:
					var site := _visible_region_at(cell)
					if (hover and site != _region_hover) or (not hover and site in _region_targets):
						continue
			var variant := _region_variants[square]
			var area := Rect2(point - Vector2(32, 26), Vector2(64, 44))
			layer.draw_texture_rect_region(_region_mesh, area, Rect2(variant * 64, 44 if hover else 0, 64, 44))


func context_at(viewport_point: Vector2) -> Dictionary:
	var hits := object_candidates(viewport_point)
	if hits.is_empty():
		return {}
	var site := hits[0]
	return {"site": site, "kind": &"army" if site >= 250 else &"area" if site >= 50 else &"city"}


func object_candidates(viewport_point: Vector2) -> Array[int]:
	return _objects_at(get_global_transform_with_canvas().affine_inverse() * viewport_point)


func context_release_candidates(viewport_point: Vector2, button := MOUSE_BUTTON_RIGHT) -> Array[int]:
	var point := get_global_transform_with_canvas().affine_inverse() * viewport_point
	return _release_candidates(point, button)


func _release_candidates(point: Vector2, button: MouseButton) -> Array[int]:
	var hits := _objects_at(point)
	# A pose change during a tap or hold can expose a city under a soldier.
	# Keep the current hits first, then offer any still-present pressed army.
	if button == _army_press_button:
		var stationary := point == _army_press_point
		if _army_press_touch:
			# Match the tap/pan threshold, but never carry a hit across a camera move.
			stationary = camera.position == _touch_camera and point.distance_to(_army_press_point) <= TOUCH_SLOP
		if stationary and (_army_press_touch or hits.is_empty()):
			for id in _pressed_armies:
				if id not in hits and state.armies.has(id):
					hits.append(id)
		_pressed_armies.clear()
	return hits


static func _drawn_above(a: CanvasItem, b: CanvasItem) -> bool:
	# Selection raises a plate without changing its position in the scene tree.
	return a.z_index > b.z_index if a.z_index != b.z_index else a.is_greater_than(b)


func hover_owner(viewport_point: Vector2) -> int:
	# Hover picks the frontmost actual visual, without the click list's ground fallback.
	var point := get_global_transform_with_canvas().affine_inverse() * viewport_point
	var hits := _building_hits(point)
	hits.merge(_army_hits(point))
	var front := -1
	for id: int in hits:
		if front < 0 or _drawn_above(hits[id], hits[front]):
			front = id
	return front


# Fixed parts animate inside their frame. Keep a conservative envelope for
# the 4x4 probe, integer truncation, fog name and possible emperor marker.
func _index_building_hit(id: int) -> void:
	var label := _map_label(id)
	var bounds := Rect2()
	if label != null:
		var nameplate := label._text_sprites.back() as Sprite2D
		bounds = Rect2(label.position, Vector2(116, 55)).merge(
			label.transform * nameplate.transform * nameplate.get_rect())
	for part: Sprite2D in _building_nodes.get(id, []):
		var frame := part.transform * part.get_rect()
		bounds = bounds.merge(frame) if bounds.has_area() else frame
	_set_pick_bounds(id, bounds.grow(3))


# A label, roof or dock can straddle several cells. Index the full envelope
# and keep the precise sprite test for points inside it.
func _set_pick_bounds(id: int, bounds: Rect2) -> void:
	var previous: Rect2 = _pick_bounds.get(id, Rect2())
	if previous == bounds:
		return
	for area: Rect2 in [previous, bounds]:
		var first := Vector2i((area.position / CAPTURE_CELL).floor())
		var end := Vector2i((area.end / CAPTURE_CELL).ceil())
		for y in range(first.y, end.y):
			for x in range(first.x, end.x):
				var cell := Vector2i(x, y)
				if area == previous:
					_pick_cells[cell].erase(id)
					if _pick_cells[cell].is_empty():
						_pick_cells.erase(cell)
				else:
					_pick_cells.get_or_add(cell, []).append(id)
	if bounds.has_area():
		_pick_bounds[id] = bounds
	else:
		_pick_bounds.erase(id)


func _building_hits(point: Vector2) -> Dictionary[int, CanvasItem]:
	var buildings: Dictionary[int, CanvasItem] = {}
	for site: int in _pick_cells.get(Vector2i((point / CAPTURE_CELL).floor()), []):
		if not _pick_bounds[site].has_point(point):
			continue
		var label := _map_label(site)
		if label != null and label.contains_point(point):
			buildings[site] = label
			continue
		for sprite: Sprite2D in _building_nodes[site]:
			if _sprite_hit(sprite, point):
				if not buildings.has(site) or _drawn_above(sprite, buildings[site]):
					buildings[site] = sprite
	return buildings


func _objects_at(point: Vector2) -> Array[int]:
	# The original walks from front to back, prepending each building
	# and appending each army on its first hit.
	var buildings := _building_hits(point)
	var hits: Array[int] = buildings.keys()
	hits.sort_custom(func(a: int, b: int) -> bool: return _drawn_above(buildings[b], buildings[a]))
	var cell := geometry.cell_at(point)
	if geometry.contains(cell):
		var footprint := _building_footprint_at(cell)
		if footprint >= 0 and not buildings.has(footprint):
			hits.push_front(footprint)
	hits.append_array(_visible_armies_at(point))
	return hits


func _army_hit_bounds(id: int, wake: Sprite2D) -> Rect2:
	if _army_pick_bounds.has(id):
		return _army_pick_bounds[id]
	var bounds := Rect2()
	for sprite: Sprite2D in _sprites_by_army[id]:
		if sprite == wake:
			continue
		var frame := sprite.transform * sprite.get_rect()
		bounds = bounds.merge(frame) if bounds.has_area() else frame
	# The pixel test truncates local coordinates and probes a 4x4 square.
	bounds = bounds.grow(3)
	_army_pick_bounds[id] = bounds
	return bounds


func _army_hits(point: Vector2) -> Dictionary[int, CanvasItem]:
	var parts: Dictionary[int, CanvasItem] = {}
	for id: int in _army_labels:
		if state.armies.has(id) and _army_labels[id].contains_point(point):
			parts[id] = _army_labels[id]
	for id: int in _sprites_by_army:
		var army: GameState.Army = state.armies.get(id)
		if army == null or (army.military_flags & 8) == 0:
			continue
		var wake: Sprite2D = _ship_wakes.get(id)
		if not _army_hit_bounds(id, wake).has_point(point):
			continue
		var top: CanvasItem = parts.get(id)
		for sprite: Sprite2D in _sprites_by_army[id]:
			if sprite != wake and (top == null or _drawn_above(sprite, top)) and _sprite_hit(sprite, point):
				top = sprite
		if top != null:
			parts[id] = top
	return parts


func _visible_armies_at(point: Vector2) -> Array[int]:
	var parts := _army_hits(point)
	var hits: Array[int] = parts.keys()
	hits.sort_custom(func(a: int, b: int) -> bool: return _drawn_above(parts[a], parts[b]))
	return hits


func begin_construction_preview(building_type: int) -> void:
	_construction_preview_type = building_type
	set_exploration_targets(_region_targets, _region_hover)
	for part in _art.construction_preview_parts(building_type):
		for layer: Node2D in [_construction_cursor, _construction_preview]:
			var sprite := MapBackdropSprite.new()
			sprite.centered = false
			sprite.texture = _sprite_texture(part.graphic)
			sprite.position = part.position
			sprite.material = _construction_preview_material
			layer.add_child(sprite)


func move_construction_preview(point: Vector2, eligible: bool) -> void:
	_construction_cursor.visible = point.is_finite()
	if _construction_cursor.visible:
		_construction_cursor.position = point.floor()
		var blend := _construction_eligible_material if eligible else _construction_preview_material
		for sprite: Sprite2D in _construction_cursor.get_children():
			sprite.material = blend


func show_construction_preview(destination: Vector2i, path: PackedInt32Array, waypoint: int) -> void:
	_construction_preview.position = geometry.ground_point(destination)
	_construction_preview.show()
	show_order_route(path, waypoint)


func show_order_route(path: PackedInt32Array, waypoint: int) -> void:
	_order_route_cells = path.duplicate()
	_route_centers.resize(path.size())
	_route_positions.clear()
	for index in path.size():
		var square := path[index]
		var cell := Vector2i(square % _terrain.width, square / _terrain.width)
		# Clipping uses the flat grid, but drawing includes terrain height.
		_route_centers[index] = Vector2(geometry.cell_center(cell))
		_route_positions[square] = Vector2(geometry.ground_point(cell)) + Vector2(0, -6)
	_refresh_order_route()
	_order_waypoint.visible = waypoint >= 0
	if waypoint >= 0:
		var cell := Vector2i(waypoint % _terrain.width, waypoint / _terrain.width)
		var variant := int(_season >= 2)
		_order_waypoint.texture = OriginalImage.load_keyed_texture("res://imported/sprites/map/construction_waypoint_%d.png" % variant)
		_order_waypoint.position = geometry.ground_point(cell) + Vector2i(-38 if variant == 0 else -2, -67)
		_order_waypoint.frame = 0
		_order_waypoint_last_tick = -1
		_order_waypoint.set_meta("draw_order", geometry.cell_center(cell).y + 30000)
		_sort_sprites()


func _refresh_order_route() -> void:
	var margin := Vector2(64, 32)
	var low := camera.position - margin
	var high := camera.position + _view_size() + margin
	var cells := PackedInt32Array()
	for index in range(_route_centers.size() - 1, -1, -1):
		var center := _route_centers[index]
		if center.x < low.x or center.x > high.x or center.y < low.y or center.y > high.y:
			continue
		cells.append(_order_route_cells[index])
	if cells == _visible_route_cells:
		return
	_visible_route_cells = cells
	# Keep each draw slot and its backdrop capture attached while panning.
	while _order_route.get_child_count() > cells.size():
		var extra := _order_route.get_child(-1)
		_order_route.remove_child(extra)
		extra.queue_free()
	if _order_route_texture == null:
		_order_route_texture = _load_texture("res://imported/sprites/map/construction_route.png")
	while _order_route.get_child_count() < cells.size():
		var marker := MapBackdropSprite.new()
		marker.texture = _order_route_texture
		marker.hframes = 8
		marker.material = _order_route_material
		_order_route.add_child(marker)
	for index in cells.size():
		var marker := _order_route.get_child(index) as Sprite2D
		marker.frame = index % marker.hframes
		marker.position = _route_positions[cells[index]]
	_order_route_last_tick = -1


func _animate_order_markers(tick: int) -> void:
	if _order_waypoint.visible and _refresh_loop(_order_waypoint, _order_waypoint_last_tick, tick, 142):
		_order_waypoint_last_tick = tick
	if _order_route.get_child_count() == 0:
		return
	var first := _order_route.get_child(0) as Sprite2D
	if _refresh_loop(first, _order_route_last_tick, tick, 200):
		_order_route_last_tick = tick
		for i in range(1, _order_route.get_child_count()):
			var marker := _order_route.get_child(i) as Sprite2D
			marker.frame = (first.frame + i) % marker.hframes


func _animate_sortie_markers(tick: int) -> void:
	if _sortie_marker_layer.get_child_count() == 0:
		return
	var first := _sortie_marker_layer.get_child(0) as Sprite2D
	var period := int(first.get_meta("frame_ms"))
	if _refresh_loop(first, _sortie_marker_last_tick, tick, period):
		_sortie_marker_last_tick = tick
		for i in range(1, _sortie_marker_layer.get_child_count()):
			var marker := _sortie_marker_layer.get_child(i) as Sprite2D
			marker.frame = first.frame % marker.hframes


func clear_construction_preview() -> void:
	_construction_preview_type = -1
	set_exploration_targets(_region_targets, _region_hover)
	for layer: Node2D in [_construction_cursor, _construction_preview]:
		layer.hide()
		_remove_preview_sprites(layer)
	clear_order_route()


func clear_order_route() -> void:
	_order_route_cells.clear()
	_route_centers.clear()
	_route_positions.clear()
	_visible_route_cells.clear()
	_order_waypoint.hide()
	_remove_preview_sprites(_order_route)


func _remove_preview_sprites(layer: Node2D) -> void:
	for sprite: Sprite2D in layer.get_children():
		layer.remove_child(sprite)
		sprite.queue_free()


func _command_armies_at(point: Vector2, picking_target := false) -> Array[int]:
	var eligible: Variant = map_target_ids.call() if map_target_ids.is_valid() else null
	return _visible_armies_at(point).filter(func(id: int) -> bool:
		var army: GameState.Army = state.armies[id]
		if eligible != null:
			return id in eligible
		if picking_target:
			return army.owner != state.player_force and army.soldiers > 0 and (army.military_flags & 10) == 8
		return FieldAdvanceOrder.can_select(state, army))


func _owned_building_hit(point: Vector2) -> bool:
	for id: int in _pick_cells.get(Vector2i((point / CAPTURE_CELL).floor()), []):
		if not _pick_bounds[id].has_point(point):
			continue
		var building: RefCounted = state.cities.get(id) if id < 50 else state.facilities.get(id - 50)
		if building == null or building.owner != state.player_force or building.under_construction:
			continue
		for sprite: Sprite2D in _building_nodes[id]:
			if _sprite_hit(sprite, point):
				return true
	return false


static func _sprite_hit(sprite: Sprite2D, point: Vector2) -> bool:
	var pixels := Rect2i(sprite.get_rect())
	var local := Vector2i(sprite.to_local(point))
	# Reject distant probes before fetching optional per-sprite clipping metadata.
	if not pixels.grow(2).has_point(local):
		return false
	var bounds: Rect2i = sprite.get_meta("pick_bounds", pixels)
	var clip := bounds.intersection(Rect2i(local - Vector2i(2, 2), Vector2i(4, 4)))
	if not clip.has_area() or not sprite.is_visible_in_tree():
		return false
	for probe: Vector2i in [clip.position, clip.end, Vector2i(clip.end.x, clip.position.y), Vector2i(clip.position.x, clip.end.y)]:
		if bounds.has_point(probe) and pixels.has_point(probe) and sprite.is_pixel_opaque(Vector2(probe)):
			return true
	return false


## Original scroll cursors 12000-12007 (pressed: +8), clockwise from up.
func _update_cursor(direction: Vector2) -> void:
	var index := -1
	if direction != Vector2.ZERO:
		var lookup := {Vector2(0, -1): 0, Vector2(1, -1): 4, Vector2(1, 0): 1, Vector2(1, 1): 5,
			Vector2(0, 1): 2, Vector2(-1, 1): 6, Vector2(-1, 0): 3, Vector2(-1, -1): 7}
		index = int(lookup[direction]) + (8 if _cursor_pressed else 0)
	if index == _cursor_direction:
		return
	_cursor_direction = index
	if index < 0:
		Input.set_custom_mouse_cursor(null)
		return
	var resource := 12000 + index
	if not _cursor_textures.has(resource):
		var path := CURSORS + "%d.png" % resource
		# The streamed Web pack contains the original PNGs without editor imports.
		_cursor_textures[resource] = _load_texture(path) if OS.has_feature("web") else load(path)
	Input.set_custom_mouse_cursor(_cursor_textures[resource], Input.CURSOR_ARROW, _cursor_hotspots[resource])


func _load_cursor_hotspots() -> void:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CURSORS + "manifest.json"))
	for row: Dictionary in manifest["resources"]:
		_cursor_hotspots[int(row["resource_id"])] = Vector2(row["hotspot"][0], row["hotspot"][1])


func _exit_tree() -> void:
	_discard_land_job()
	_discard_season_jobs()
	if _cursor_direction >= 0:
		Input.set_custom_mouse_cursor(null)
