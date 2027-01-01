extends ColorRect
## Apply the original RGB555 curtain over the campaign or close-up frame.

const BLEND = preload("res://presentation/battle/closeup_cover.gdshader")


func _init() -> void:
	var blend := ShaderMaterial.new()
	blend.shader = BLEND
	# Match the map snapshot used by CloseupBackdrop on this renderer.
	blend.set_shader_parameter("round_to_rgb8", OS.has_feature("web"))
	material = blend
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var backdrop := BackBufferCopy.new()
	backdrop.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	backdrop.show_behind_parent = true
	add_child(backdrop)


func set_weight(weight: int) -> void:
	visible = weight > 0
	(material as ShaderMaterial).set_shader_parameter("weight", weight)
