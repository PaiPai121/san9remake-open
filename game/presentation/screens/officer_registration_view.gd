extends Control
## Original title registration and officer creation screens.

signal command_requested(command: int)
signal name_changed(field: String, value: String)

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const ART := "res://imported/startup/officer-registration/"
const RULES := "res://assets/original/art/officer-registration.json"
const Portraits := preload("res://scripts/original/portrait_data.gd")
const Definitions := preload("res://core/data/army_definitions.gd")
const Registration := preload("res://core/commands/officer_registration.gd")
const InputEncoding := preload("res://core/data/original_text_encoding.gd")
const MENU_STYLES := [22, 22, 6, 6, 15, 0, 15, 0]
const MENU_OUTLINES := [21, 21, 9, 9, 8, 7, 8, 7]
const CHOICE_FRAMES := [0, 1, 2, 3, 4, 4, 5, 5]
const FIELD_CAPTIONS := ["b2ceb276", "aa5aa44f", "b4bca44f", "ac46aa76"]
const FIELD_STYLES := [6, 2, 4, 25]
const GROUP_CAPTIONS := ["a842a74c", "c34da74c", "a47dc34d", "a9b8a74c", "a4f4ad78",
	"a7f0abb0", "b4bcb2a4", "bfd1b2a4", "b5a6b2a4"]

var _font: OriginalFont
var _text := San9TextData.new()
var _bitmaps := San9BitmapData.new()
var _portraits := Portraits.new()
var _art: Dictionary
var _rules: Dictionary
var _textures: Dictionary
var _buttons: Dictionary
var _number_labels: Array[TextureRect]
var _name_fields: Dictionary
var _names: Dictionary
var _draft: RefCounted
var _portrait: TextureRect
var _point_label: TextureRect
var _birth_label: TextureRect
var _bio_label: TextureRect
var _parent_label: TextureRect
var _affinity_label: TextureRect
var _header_hint: TextureRect
var _default_hint: int
var _preview: TextureRect
var _clock := 0.0
var _definitions: RefCounted


func setup(font: OriginalFont) -> Error:
	_font = font
	var error := _text.load_bundle()
	if error != OK:
		return error
	error = _bitmaps.load_bundle()
	if error != OK:
		return error
	error = _portraits.load_original(_bitmaps)
	if error != OK:
		return error
	_art = JSON.parse_string(FileAccess.get_file_as_string(ART + "art.json"))
	_rules = JSON.parse_string(FileAccess.get_file_as_string(RULES))
	_definitions = Definitions.new(19)
	return OK


func open_menu(count: int, editable: int) -> void:
	_begin_page("menu")
	_preview = _layer(_art["preview"])
	_layer(_art["menu_panel"])
	var count_text := ("%3d/100" % count).to_ascii_buffer()
	_put_text(count_text, Vector2i(240, 131), 24, 18, 23)
	var controls: Dictionary = _rules["menu"]["controls"]
	for i in 8:
		var id := 1000 + i
		var spec: Dictionary = controls[str(id)]
		var caption := String(spec["caption"]).hex_decode()
		var graphic: int = _art["menu_graphics"][i]
		var disabled := (i == 0 and count == Registration.SLOT_COUNT) or (i in [1, 3] and editable == 0) or (i == 2 and count == 0)
		var hint: int = [8120, 8122, 8124, 8125, 8126, 8127, 8118, 8118][i]
		if disabled and i <= 2:
			hint -= 1
		_add_button(id, spec, graphic, caption, 24, 100 if i < 6 else -1, MENU_STYLES, MENU_OUTLINES, hint)
		_buttons[id].disabled = disabled
	_buttons[1000].grab_focus()


func open_new_forces(world: GameState, slots: Array[int], courts: Dictionary,
		can_pick_ruler: bool, can_pick_city: bool) -> void:
	_begin_page("forces")
	var page: Dictionary = _rules["forces"]
	var controls: Dictionary = page["controls"]
	for index in 8:
		var ruler_button: Dictionary = controls[str(1000 + index)]
		var at := _position(ruler_button)
		var court: Dictionary = courts.get(slots[index], {}) if index < slots.size() else {}
		var portrait: Dictionary = _art["court_portrait"].duplicate()
		portrait["position"] = [at.x + 246, at.y - 5]
		_layer(portrait)
		_put_text(String(page["ordinals"][index]).hex_decode(), at + Vector2i(-16, -9), 24, 18, 18)
		for group in 3:
			var command := 1000 + group * 8 + index
			var spec: Dictionary = controls[str(command)]
			_add_button(command, spec, 3676 + group, String(spec["caption"]).hex_decode(), 24, 24,
				MENU_STYLES, MENU_OUTLINES, _default_hint)
			_buttons[command].disabled = index >= slots.size() or (court.is_empty() and
				(group == 2 or not can_pick_ruler or not can_pick_city)) or (group == 0 and not can_pick_ruler)
		if not court.is_empty():
			var ruler: GameState.Person = world.persons[court["ruler"]]
			var seat: GameState.City = world.cities[court["city"]]
			_empty_label(at + Vector2i(279, 16)).texture = portrait_texture(ruler.portrait)
			_put_text(ruler.surname_code + ruler.given_name_code, _position(controls[str(1100 + index)]), 24, 7)
			_put_text(seat.name_code, _position(controls[str(1108 + index)]), 24, 7)
	for id in [1024, 1025]:
		var spec: Dictionary = controls[str(id)]
		_add_button(id, spec, 3625 + id - 1024, String(spec["caption"]).hex_decode(), 24, -1,
			MENU_STYLES, MENU_OUTLINES, _default_hint)


func open_creation(draft: RefCounted, names: Dictionary) -> void:
	_begin_page("creation")
	_draft = draft
	_names = names
	for spec: Dictionary in _art["creation_panels"]:
		_layer(spec)
	var controls: Dictionary = _rules["creation"]["controls"]
	for entry: Array in [
		["aa5ab14e", 20, 110], ["a448a657", 20, 296], ["ae65bbaa", 392, 296], ["a9caa74f", 488, 296],
		["ab48a9c0", 20, 360], ["a9caaee6", 304, 360], ["a5cda67e", 20, 404], ["a4f7a5c0", 20, 527],
		["acdba9ca", 304, 527], ["a74caa6b", 674, 113], ["a643b6c7", 674, 576],
	]:
		_put_text(String(entry[0]).hex_decode(), Vector2i(entry[1], entry[2]), 24, 18, 23)
	for i in 4:
		var raw := String(FIELD_CAPTIONS[i]).hex_decode()
		_put_text(raw, Vector2i(394, [113, 158, 202, 246][i]), 16, FIELD_STYLES[i], 0)
		_put_text(raw, [Vector2i(243, 140), Vector2i(180, 191), Vector2i(243, 242), Vector2i(308, 191)][i], 24, FIELD_STYLES[i])
		_number_labels.append(_empty_label(_position(controls[str(1102 + i)])))
	for i in 9:
		_put_text(String(GROUP_CAPTIONS[i]).hex_decode(), Vector2i(735, 120 + i * 50), 16, 7)
	for i in 3:
		var name_field: String = ["surname", "given_name", "courtesy"][i]
		var name_caption := String(["a96d", "a657", "a672"][i]).hex_decode()
		var origin := _position(controls[str(1200 + i)])
		_put_text(name_caption, origin - Vector2i(24, 0), 16, 7)
		_add_name_field(name_field, origin)
	_portrait = _empty_label(Vector2i(92, 115))
	_point_label = _empty_label(_position(controls["1114"]))
	_birth_label = _empty_label(Vector2i(102, 405))
	_bio_label = _empty_label(_position(controls["1115"]))
	_parent_label = _empty_label(_position(controls["1112"]))
	_affinity_label = _empty_label(_position(controls["1113"]))
	for i in 25:
		var id := 1000 + i
		var spec: Dictionary = controls[str(id)]
		var caption := String(spec["caption"]).hex_decode()
		var hint: int = 8396 + i if i < 4 else 8131
		var graphic: int = _art["creation_graphics"][i]
		_add_button(id, spec, graphic, caption, 16 if i < 23 else 24, -1, [], [], hint)
	for tactic in 31:
		var id := 1025 + tactic
		var spec: Dictionary = controls[str(id)]
		var caption := String(_definitions.tactic_names[tactic]).hex_decode()
		var graphic: int = _art["tactic_graphics"][tactic]
		_add_button(id, spec, graphic, caption, 16, -1, [], [], 8131)
	refresh_creation()


func refresh_creation() -> void:
	var person: Dictionary = _draft.record
	for i in 4:
		_refresh_label(_number_labels[i], str(person[Registration.ABILITIES[i]]).to_ascii_buffer())
	_refresh_label(_point_label, ("%2dP" % mini(_draft.points_left(), 99)).to_ascii_buffer())
	_refresh_label(_birth_label, str(person["birth_year"]).to_ascii_buffer() + "a67e".hex_decode())
	_refresh_label(_parent_label, _names.get(person["parent"], PackedByteArray()))
	_refresh_label(_affinity_label, _names.get(person["affinity_officer"], PackedByteArray()))
	var summary := InputEncoding.encode(String(person["biography"]).get_slice("\n", 0).left(18))
	_refresh_label(_bio_label, summary)
	_portrait.texture = portrait_texture(person["portrait"], true)
	for id in range(1005, 1016):
		var selected := id == 1005 + int(person["female"]) or id == 1007 + int(person["belief"]) or id == 1012 + int(person["disposition"])
		_update_choice(id, selected)
	for tactic in 31:
		var selected := (int(person["learned"]) & (1 << tactic)) != 0
		var id := 1025 + tactic
		_update_choice(id, selected)
		_buttons[id].disabled = not selected and _draft.points_left() < Registration.TACTIC_COSTS[tactic]
	_buttons[1019].disabled = person["parent"] < 0
	_buttons[1021].disabled = person["affinity_officer"] < 0
	_buttons[1023].disabled = person["surname"].strip_edges().is_empty() or person["given_name"].strip_edges().is_empty()


func _begin_page(kind: String) -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_preview = null
	_clock = 0.0
	_buttons.clear()
	_number_labels.clear()
	_name_fields.clear()
	_layer(_art["overlay"])
	var definition: Dictionary = _rules[kind]
	var title: PackedByteArray = _text.literal_message(definition["title"])["display_bytes"]
	_put_text(_without_terminator(title), Vector2i(48, 16), 24, 7)
	_header_hint = _empty_label(Vector2i.ZERO)
	_default_hint = definition["help"]
	_hint(_default_hint)


func _add_name_field(field: String, at: Vector2i) -> void:
	var entry := LineEdit.new()
	entry.position = Vector2(at) - Vector2(2, 5)
	entry.size = Vector2(64, 26)
	entry.max_length = 4
	entry.add_theme_font_size_override("font_size", 16)
	for field_style: StringName in [&"normal", &"focus"]:
		entry.add_theme_stylebox_override(field_style, StyleBoxEmpty.new())
	entry.text = _draft.record[field]
	entry.text_changed.connect(func(value: String) -> void:
		name_changed.emit(field, value)
		if value != _draft.record[field]:
			entry.text = _draft.record[field]
			entry.caret_column = entry.text.length())
	add_child(entry)
	_name_fields[field] = entry


func portrait_texture(id: int, enlarged := false) -> Texture2D:
	var source := _portraits.small_portrait(id, 0, 0, 0)
	var art: Dictionary = source["image"]
	var extent := Vector2i(art["width"], art["height"])
	var image := OriginalImage.indexed_to_rgba(art["pixels"], art["stride"],
		Rect2i(Vector2i.ZERO, extent), source["render_quads"], false)
	if enlarged:
		image.resize(extent.x * 2, extent.y * 2, Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(image)


func _add_button(id: int, spec: Dictionary, graphic: int, caption: PackedByteArray, size: int,
		left: int, styles: Array, outlines: Array, hint: int) -> void:
	var button := CampaignButton.new()
	button.position = _position(spec)
	var variants: Array = _art["sprites"][str(graphic)]["frames"]
	var selectable := variants.size() == 6
	var frames: Array[Texture2D] = []
	for state in (8 if selectable else 4):
		var index: int = CHOICE_FRAMES[state] if selectable else [0, 1, 2, 3][state]
		var source := _texture(variants[index])
		var image := source.get_image().duplicate() as Image
		if not caption.is_empty():
			var style: int = styles[state] if not styles.is_empty() else (22 if state == 3 else 7)
			var outline: int = outlines[state] if not outlines.is_empty() else 0
			var glyph := _font.render(caption, size, style, outline)
			var offset := (image.get_size() - glyph.get_size()) / 2
			if left >= 0:
				offset.x = left - 1
			image.blend_rect(glyph, Rect2i(Vector2i.ZERO, glyph.get_size()), offset)
		frames.append(ImageTexture.create_from_image(image))
	button.set_meta(&"registration_frames", frames)
	_buttons[id] = button
	_update_choice(id, false)
	var mask := BitMap.new()
	mask.create_from_image_alpha(button.texture_normal.get_image())
	button.texture_click_mask = mask
	button.activated.connect(func(_at: Vector2) -> void: command_requested.emit(id))
	button.mouse_entered.connect(_hint.bind(hint))
	button.mouse_exited.connect(_hint.bind(_default_hint))
	add_child(button)


func _update_choice(id: int, selected: bool) -> void:
	var button: TextureButton = _buttons[id]
	var frames: Array = button.get_meta(&"registration_frames")
	var first := 4 if selected and frames.size() == 8 else 0
	var plain_choice := selected and frames.size() == 4
	button.texture_normal = frames[2 if plain_choice else first]
	button.texture_hover = frames[2 if plain_choice else first + 1]
	button.texture_pressed = frames[first + 2]
	button.texture_focused = button.texture_hover
	button.texture_disabled = frames[first + 3]


func _hint(id: int) -> void:
	var line := _without_terminator(_text.literal_message(id)["display_bytes"])
	_refresh_label(_header_hint, line)
	_header_hint.position = Vector2((1024 - _font.measure(line, 16)) / 2, 747)


func _put_text(text: PackedByteArray, at: Vector2i, size: int, style: int, outline := -1) -> void:
	_empty_label(at).texture = ImageTexture.create_from_image(_font.render(text, size, style, outline))


func _refresh_label(label: TextureRect, text: PackedByteArray) -> void:
	label.texture = ImageTexture.create_from_image(_font.render(text, 16, 7, 0)) if not text.is_empty() else null


func _empty_label(at: Vector2i) -> TextureRect:
	var picture := TextureRect.new()
	picture.position = at
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(picture)
	return picture


func _layer(spec: Dictionary) -> TextureRect:
	var picture := _empty_label(_position(spec))
	picture.texture = _texture(spec["frames"][0])
	return picture


func _process(delta: float) -> void:
	if _preview == null:
		return
	_clock += delta
	var frames: Array = _art["preview"]["frames"]
	var next := _texture(frames[int(_clock * 4.0) % frames.size()])
	if _preview.texture != next:
		_preview.texture = next


func _texture(file: String) -> Texture2D:
	if not _textures.has(file):
		_textures[file] = ImageTexture.create_from_image(OriginalImage.load_png(ART + file))
	return _textures[file]


static func _position(spec: Dictionary) -> Vector2i:
	return Vector2i(spec["position"][0], spec["position"][1])


static func _without_terminator(bytes: PackedByteArray) -> PackedByteArray:
	var end := bytes.find(0)
	return bytes if end < 0 else bytes.slice(0, end)
