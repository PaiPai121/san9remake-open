extends RefCounted
## Short-lived dust and stern wakes left on the map by marching formations.

const BackdropSprite := preload("res://presentation/map/map_backdrop_sprite.gd")
const SiegeEffects := preload("res://presentation/map/siege_effects.gd")
const FRAME_MS := 125
const WAKE_STRENGTHS := [83, 79, 70, 57, 41, 25, 12, 3]

class Trail:
	var sprite: Sprite2D
	var army_id: int
	var last_frame_at: int
	var wake_step := -1

var _layer: Node2D
var _art: BuildingArt
var _unit_texture: Callable
var _dust_material: ShaderMaterial
var _rng := RandomNumberGenerator.new()
var _trails: Array[Trail] = []
var _wake_materials: Array[ShaderMaterial] = []


func _init(layer: Node2D, art: BuildingArt, unit_texture: Callable, dust_material: ShaderMaterial) -> void:
	_layer = layer
	_art = art
	_unit_texture = unit_texture
	_dust_material = dust_material
	for strength: int in WAKE_STRENGTHS:
		_wake_materials.append(SiegeEffects.rgb555_material(strength, true))


func emit_for(army_id: int, actor: Dictionary, tick: int) -> void:
	var kind := int(actor["body"])
	var naval := kind >= 16
	if not naval and _rng.randi_range(0, 15) != 0:
		return
	var body: Sprite2D = actor["sprite"]
	var trail := Trail.new()
	trail.army_id = army_id
	trail.last_frame_at = tick
	trail.sprite = BackdropSprite.new() if naval else Sprite2D.new()
	trail.sprite.centered = false
	trail.sprite.hframes = 8 if naval else 4
	var center := Vector2i(body.position + body.get_rect().get_center())
	if naval:
		trail.sprite.texture = _unit_texture.call(5643 + maxi(0, kind - 17))
		trail.wake_step = 0
		trail.sprite.material = _wake_materials[0]
		center = Vector2i(body.position) + Vector2i(body.get_meta("sprite_anchor"))
	else:
		trail.sprite.texture = _art.march_dust_texture()
		trail.sprite.material = _dust_material
	var half_frame := Vector2i(trail.sprite.get_rect().size) / 2
	trail.sprite.position = Vector2(center - half_frame)
	trail.sprite.set_meta("draw_order", int(body.get_meta("draw_order")) - int(naval))
	_layer.add_child(trail.sprite)
	_trails.append(trail)


func refresh_vision(intelligence_visible: Callable) -> void:
	for trail in _trails:
		trail.sprite.visible = intelligence_visible.call(trail.army_id)


func advance(tick: int) -> void:
	for index in range(_trails.size() - 1, -1, -1):
		var trail := _trails[index]
		var elapsed := tick - trail.last_frame_at
		if elapsed < FRAME_MS:
			continue
		var next := trail.sprite.frame + elapsed / FRAME_MS
		if next >= trail.sprite.hframes:
			_remove(index)
			continue
		trail.last_frame_at = tick
		trail.sprite.frame = next
		if trail.wake_step >= 0:
			trail.wake_step += 1
			trail.sprite.material = _wake_materials[trail.wake_step]


func clear() -> void:
	for index in range(_trails.size() - 1, -1, -1):
		_remove(index)


func _remove(index: int) -> void:
	var sprite := _trails[index].sprite
	_trails.remove_at(index)
	_layer.remove_child(sprite)
	sprite.queue_free()
