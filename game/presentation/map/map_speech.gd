extends Node2D
## Original map speech frames, small portraits and five-second lifetime.
## Entries use the speaker and text frozen by the daily execution system.

const Portraits = preload("res://presentation/campaign_portraits.gd")
const OrdinaryMessage = preload("res://presentation/menu/ordinary_message.gd")
const ArmyGeometry = preload("res://core/sim/army_geometry.gd")
const DIR := "res://imported/messages/map/"
const OFFSETS := [Vector2i(30, 0), Vector2i(30, -100), Vector2i(-54, -100), Vector2i(-54, 0)]
const HEADINGS := [0, 0, 1, 1, 2, 2, 3, 3]

var state: GameState
var geometry: MapGeometry
var terrain: RefCounted
var army_art: RefCounted
var font: OriginalFont
var alternate_portraits: Dictionary = {}
var intelligence_visible: Callable
var _frames := {}
var _portraits := {}
var _colors: Array = []
var _entries: Array[Dictionary] = []
var _pending: Array[Dictionary] = []
var _serial := 0
var _visual_anchors := {}
var _detached_owners := {}


func setup(game_state: GameState, map_geometry: MapGeometry, map_terrain: RefCounted, map_army_art: RefCounted, original_font: OriginalFont) -> void:
	state = game_state
	geometry = map_geometry
	terrain = map_terrain
	army_art = map_army_art
	font = original_font
	alternate_portraits = Portraits.alternates(state)
	_colors = JSON.parse_string(FileAccess.get_file_as_string("res://imported/hud/hud.json"))["minimap"]["force_colors"]
	for id in range(5650, 5662):
		_frames[id] = _texture(DIR + "frame_%d.png" % id)


func can_present(event: Dictionary) -> bool:
	var id := int(event["military"])
	var person: GameState.Person = state.persons.get(int(event["speaker"]))
	if person == null or (_detached_owners.has(id) and not event.has("square")):
		return false
	return FileAccess.file_exists(_portrait_path(person.portrait)) and not _text(event["text"]).is_empty() and (not _anchor(id).is_empty() or event.has("square"))


func _portrait_path(id: int) -> String:
	return DIR + "portrait_%d%s.png" % [id, "_bank_1" if alternate_portraits.has(str(id)) else ""]


func present(event: Dictionary) -> bool:
	if not can_present(event):
		return false
	_serial += 1
	var id := int(event["military"])
	var person: GameState.Person = state.persons[int(event["speaker"])]
	var anchor := _anchor(id)
	if event.has("subcell"):
		anchor = {"position": army_art._raised(army_art._project(event["subcell"])), "placement": 3}
	elif _detached_owners.has(id) or anchor.is_empty():
		anchor = {"position": geometry.cell_center(event["square"]), "placement": 3}
	if not _portraits.has(person.portrait):
		_portraits[person.portrait] = _texture(_portrait_path(person.portrait))
	var text := _text(event["text"])
	var body: Vector2i = text["size"]
	var requested_width := body.x + 148
	var frame_width := 160 + maxi(0, (requested_width - 160 + 11) / 12) * 12
	var name := person.surname_code + person.given_name_code
	var end := name.find(0)
	if end >= 0:
		name = name.slice(0, end)
	name = name.slice(0, mini(name.size(), 8))
	var name_front := ImageTexture.create_from_image(font.render(name, 16, 0))
	var name_shadow := ImageTexture.create_from_image(font.render(name, 16, 1))
	var item := {"military": id, "portrait": person.portrait, "color": int(event["color"]), "body": text, "serial": _serial,
		"name": name_front, "shadow": name_shadow, "width": frame_width, "ticks": 50, "elapsed": -1.0}
	var delay := roundi(float(event.get("delay", 0.0)) * 10)
	if delay > 0:
		_pending.append({"item": item, "anchor": anchor, "remaining": delay, "serial": _serial})
	else:
		_show(item, anchor)
	return true


func _show(entry: Dictionary, anchor: Dictionary) -> void:
	var id: int = entry["military"]
	var requested_width: int = entry["body"]["size"].x + 148
	var frame_width: int = entry["width"]
	var placement: int = anchor["placement"]
	var initial := placement
	var best := _overlap(_candidate(anchor["position"], placement, requested_width), id)
	for candidate in 4:
		if candidate == initial:
			continue
		var score := _overlap(_candidate(anchor["position"], candidate, requested_width), id)
		if score < best:
			best = score
			placement = candidate
	var offset: Vector2i = OFFSETS[placement]
	if placement in [0, 1]:
		offset.x -= frame_width
	var position: Vector2i = anchor["position"] + offset
	var rect := Rect2i(position + Vector2i(38, 20), Vector2i(frame_width - 54, 48))
	_entries = _entries.filter(func(item: Dictionary) -> bool: return int(item["military"]) != id and not (item["rect"] as Rect2i).intersects(rect))
	entry.merge({"placement": placement, "offset": offset, "position": position, "anchor_y": anchor["position"].y, "rect": rect})
	_entries.append(entry)
	queue_redraw()


static func _tick_due(item: Dictionary, delta: float) -> bool:
	# First poll sets the origin. A late poll consumes only one interval.
	var elapsed := float(item["elapsed"])
	elapsed = 0.0 if elapsed < 0.0 else elapsed + delta
	if elapsed < 0.1 and not is_equal_approx(elapsed, 0.1):
		item["elapsed"] = elapsed
		return false
	item["elapsed"] = 0.0
	return true


func _process(delta: float) -> void:
	for item: Dictionary in _entries:
		if _tick_due(item, delta):
			item["ticks"] -= 1
	if not _entries.is_empty():
		_entries = _entries.filter(func(item: Dictionary) -> bool: return int(item["ticks"]) > 0)
		queue_redraw()
	if not _pending.is_empty():
		for planned: Dictionary in _pending:
			if _tick_due(planned["item"], delta):
				planned["remaining"] -= 1
				if planned["remaining"] == 0:
					_show(planned["item"], planned["anchor"])
		_pending = _pending.filter(func(planned: Dictionary) -> bool: return planned["remaining"] > 0)
	for item: Dictionary in _entries:
		var military_id := int(item["military"])
		var anchor := _anchor(military_id)
		if not anchor.is_empty() and _can_follow(military_id):
			var previous: Vector2i = item["position"]
			item["position"] = anchor["position"] + item["offset"]
			item["anchor_y"] = anchor["position"].y
			item["rect"] = Rect2i((item["rect"] as Rect2i).position + Vector2i(item["position"]) - previous, (item["rect"] as Rect2i).size)


func dismiss_at(world_point: Vector2i) -> void:
	_entries = _entries.filter(func(item: Dictionary) -> bool: return not (item["rect"] as Rect2i).has_point(world_point))
	queue_redraw()


func message_checkpoint() -> int:
	return _serial


func refresh_vision() -> void:
	# A hidden callout must not reserve space or displace another speaker later.
	if not _entries.is_empty():
		var count := _entries.size()
		_entries = _entries.filter(func(item: Dictionary) -> bool: return intelligence_visible.call(item["military"]))
		if _entries.size() != count:
			queue_redraw()
	if not _pending.is_empty():
		_pending = _pending.filter(func(reply: Dictionary) -> bool: return intelligence_visible.call(reply["item"]["military"]))


func discard_messages_after(checkpoint: int) -> void:
	_entries = _entries.filter(func(item: Dictionary) -> bool: return int(item["serial"]) <= checkpoint)
	_pending = _pending.filter(func(item: Dictionary) -> bool: return int(item["serial"]) <= checkpoint)
	queue_redraw()


func set_visual_anchor(military_id: int, point: Vector2i, heading: int) -> void:
	_visual_anchors[military_id] = {"position": point, "placement": HEADINGS[clampi(heading, 0, 7)]}


func clear_visual_anchors() -> void:
	_visual_anchors.clear()
	_detached_owners.clear()


func detach_owner(military_id: int) -> void:
	_detached_owners[military_id] = true
	_visual_anchors.erase(military_id)


func _draw() -> void:
	_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["anchor_y"]) < int(b["anchor_y"]) or (int(a["anchor_y"]) == int(b["anchor_y"]) and int(a["serial"]) < int(b["serial"])))
	for item: Dictionary in _entries:
		if intelligence_visible.is_valid() and not intelligence_visible.call(item["military"]):
			continue
		var p: Vector2i = item["position"]
		var width: int = item["width"]
		var base := 5650 + int(item["placement"]) * 3
		draw_texture(_frames[base], Vector2(p))
		for x in range(92, width - 68, 12):
			draw_texture(_frames[base + 1], Vector2(p + Vector2i(x, 0)))
		draw_texture(_frames[base + 2], Vector2(p + Vector2i(width - 68, 0)))
		draw_texture(_portraits[item["portrait"]], Vector2(p + Vector2i(52, 25)))
		var color_index: int = int(item["color"]) + 1
		if color_index > 0 and color_index < _colors.size():
			var color: Array = _colors[color_index]
			draw_rect(Rect2(Vector2(p + Vector2i(95, 26)), Vector2(10, 10)), Color8(8, 8, 8))
			draw_rect(Rect2(Vector2(p + Vector2i(96, 27)), Vector2(8, 8)), Color8(int(color[0]), int(color[1]), int(color[2])))
		draw_texture(item["shadow"], Vector2(p + Vector2i(107, 24)))
		draw_texture(item["name"], Vector2(p + Vector2i(106, 23)))
		for glyph: Dictionary in item["body"]["glyphs"]:
			draw_texture(glyph["texture"], Vector2(p + Vector2i(92, 41) + glyph["position"]))


func _anchor(id: int) -> Dictionary:
	if state.armies.has(id):
		if _visual_anchors.has(id):
			return _visual_anchors[id]
		var army: GameState.Army = state.armies[id]
		var rectangle: Rect2i = ArmyGeometry.subcell_rect(army, terrain)
		return {"position": army_art._raised(army_art._project_rect(rectangle)), "placement": HEADINGS[clampi(army.heading, 0, 7)]}
	var building: RefCounted = state.cities.get(id) if id < 50 else state.facilities.get(id - 50)
	return {} if building == null else {"position": geometry.ground_point(building.cell), "placement": 3}


func _can_follow(id: int) -> bool:
	if _detached_owners.has(id):
		return false
	var military: RefCounted = state.armies.get(id) if id >= 250 else (state.cities.get(id) if id < 50 else state.facilities.get(id - 50))
	if military == null or military.military_status == 0:
		return false
	var flags: int = military.military_flags
	return (flags & 0x400000) == 0 if (flags & 1) != 0 else (flags & (4 | 0x400000)) == 0


func _candidate(anchor: Vector2i, placement: int, width: int) -> Rect2i:
	var offset: Vector2i = OFFSETS[placement]
	if placement in [0, 1]:
		offset.x -= width
	return Rect2i(anchor + offset, Vector2i(width, 108))


func _overlap(candidate: Rect2i, owner: int) -> int:
	var total := 0
	for item: Dictionary in _entries:
		if int(item["military"]) != owner:
			var area: Rect2i = candidate.intersection(item["rect"])
			if area.has_area():
				total += area.get_area()
	return total


func _text(raw: PackedByteArray) -> Dictionary:
	raw = raw.slice(0, mini(raw.size(), 200))
	var glyphs: Array[Dictionary] = []
	var position := Vector2i.ZERO
	var max_width := 0
	var style := 0
	var outline := -1
	var cursor := 0
	while cursor < raw.size() and raw[cursor] != 0:
		var byte := int(raw[cursor])
		if byte == 27:
			var changed := OrdinaryMessage._style(raw, cursor, style, outline)
			if changed.is_empty():
				return {}
			cursor = int(changed["end"])
			style = int(changed["style"])
			outline = int(changed["outline"])
		elif byte == 10:
			max_width = maxi(max_width, position.x)
			position = Vector2i(0, position.y + 12)
		elif byte == 9:
			position.x += 1
		elif byte != 13:
			var length := 2 if byte >= 0xa1 and byte <= 0xfa else 1
			if cursor + length > raw.size() or (length == 2 and byte == 0xfa and raw[cursor + 1] >= 0xb0 and raw[cursor + 1] <= 0xfc):
				return {}
			if byte != 32:
				var pad := 1 if outline >= 0 else 0
				glyphs.append({"texture": ImageTexture.create_from_image(font.render(raw.slice(cursor, cursor + length), 12, style, outline)),
					"position": position - Vector2i(pad, pad)})
			position.x += 12 if length == 2 else 6
			cursor += length - 1
		cursor += 1
	return {"glyphs": glyphs, "size": Vector2i(maxi(max_width, position.x), position.y + 12)}


static func _texture(path: String) -> Texture2D:
	return ImageTexture.create_from_image(OriginalImage.load_png(path))
