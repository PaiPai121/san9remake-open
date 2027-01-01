extends "res://presentation/map/map_backdrop_sprite.gd"
## Original glyphs blend with the underlying pixels in drawing order.

const LABEL_BLEND := preload("res://presentation/map/map_label_text.gdshader")


static func make_material(font: OriginalFont, style: int, outline := 0) -> ShaderMaterial:
	var blend := ShaderMaterial.new()
	blend.shader = LABEL_BLEND
	blend.set_shader_parameter("shade_palette", ImageTexture.create_from_image(font.outlined_palette(style, outline)))
	return blend


func set_text(font: OriginalFont, text: PackedByteArray, font_size: int, outline := true) -> void:
	var image := font.blend_passes(text, font_size, outline)
	var passes := AtlasTexture.new()
	passes.atlas = ImageTexture.create_from_image(image)
	passes.region = Rect2(0, 0, image.get_width(), image.get_height() / 2)
	texture = passes
	if _backdrop != null:
		_backdrop.rect = get_rect().grow(1)
