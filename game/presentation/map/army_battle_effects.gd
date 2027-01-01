extends RefCounted
## Original effects attached to the formation's active combat sprites.

const BackdropSprite := preload("res://presentation/map/map_backdrop_sprite.gd")
const PALETTE_SHADER := preload("res://presentation/map/map_palette_sprite.gdshader")
const SiegeEffects := preload("res://presentation/map/siege_effects.gd")

class Effect:
	var sprite: Sprite2D
	var offset: Vector2i
	var order_offset: int
	var period: int
	var last_frame_at: int

var _layer: Node2D
var _art: BuildingArt
var _palette := ShaderMaterial.new()
var _additive := SiegeEffects.rgb555_material(83, true)
var _rng := RandomNumberGenerator.new()
var _effects: Dictionary[int, Array] = {}


func _init(layer: Node2D, art: BuildingArt) -> void:
	_layer = layer
	_art = art
	_palette.shader = PALETTE_SHADER


func show_for(id: int, anchor: Vector2i, formation: Array, tick: int) -> bool:
	if _effects.has(id):
		return false
	var sources := formation.duplicate()
	sources.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["sprite"].get_index() < b["sprite"].get_index())
	var effects: Array[Effect] = []
	for actor: Dictionary in sources:
		if int(actor["ordinal"]) != 0 and _rng.randi_range(0, 2) != 0:
			continue
		var source: Sprite2D = actor["sprite"]
		var original := _art.army_battle_effect(int(actor["body"]))
		var center := Vector2i(source.position + source.get_rect().get_center())
		var rows: Array = original["rows"]
		for ordinal in rows.size():
			var row: Array = rows[ordinal]
			var effect := Effect.new()
			effect.offset = center + Vector2i(int(row[0]), int(row[1])) - anchor
			effect.order_offset = int(source.get_meta("draw_order")) - anchor.y + (1 if ordinal >= int(original["foreground_start"]) else -1)
			effect.period = _rng.randi_range(100, 149)
			effect.last_frame_at = tick
			effect.sprite = BackdropSprite.new()
			effect.sprite.centered = false
			effect.sprite.texture = original["texture"]
			effect.sprite.hframes = 4 if original["naval"] else 8
			effect.sprite.frame = _rng.randi_range(0, effect.sprite.hframes - 1)
			effect.sprite.material = _additive if original["naval"] else _palette
			_layer.add_child(effect.sprite)
			effects.append(effect)
	if effects.is_empty():
		return false
	_effects[id] = effects
	move_for(id, anchor)
	return true


func move_for(id: int, anchor: Vector2i) -> void:
	for effect: Effect in _effects.get(id, []):
		effect.sprite.position = Vector2(anchor + effect.offset)
		effect.sprite.set_meta("draw_order", anchor.y + effect.order_offset)


func advance(tick: int) -> void:
	for id: int in _effects:
		for effect: Effect in _effects[id]:
			var elapsed := tick - effect.last_frame_at
			if elapsed >= effect.period:
				effect.sprite.frame = (effect.sprite.frame + elapsed / effect.period) % effect.sprite.hframes
				effect.last_frame_at = tick


func remove_for(id: int) -> void:
	if not _effects.has(id):
		return
	for effect: Effect in _effects[id]:
		_layer.remove_child(effect.sprite)
		effect.sprite.queue_free()
	_effects.erase(id)


func formation_layout(actors: Array[Dictionary]) -> Dictionary:
	var layout := {}
	if _effects.is_empty():
		return layout
	for actor in actors:
		var id: int = actor["unit_id"]
		if _effects.has(id):
			layout.get_or_add(id, []).append([actor["body"], actor["flat_point"]])
	return layout


func retain_unchanged(previous: Dictionary, actors: Array[Dictionary]) -> void:
	var current := formation_layout(actors)
	for id: int in _effects.keys():
		if not current.has(id) or current[id] != previous.get(id):
			remove_for(id)
