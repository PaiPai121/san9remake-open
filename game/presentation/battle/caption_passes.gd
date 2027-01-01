extends RefCounted
## Reuse the original glyph passes while the caption and its background match.

const Art = preload("res://presentation/battle/weapon_closeup_art.gd")
const Surface = preload("res://scripts/original/software_surface.gd")

var area: Rect2i
var background: PackedByteArray
var image: Image
var sprites: Array[Dictionary] = []
var palettes: Dictionary = {}

func blit_indexed(pixels: PackedByteArray, stride: int, size: Vector2i, palette: PackedByteArray,
		position: Vector2i, mode: int, key: int) -> void:
	assert(key == 0 and mode in [Surface.Mode.PALETTE_ALPHA_MMX, Surface.Mode.HIGH_COLOR])
	var glyph := Rect2i(position, size)
	area = area.merge(glyph) if area.has_area() else glyph
	# A caption uses the same outline and fill ramps for every glyph.
	sprites.append({"pixels": pixels, "stride": stride, "size": size, "palette": palette,
		"colors": palettes.get_or_add(palette, {}),
		"position": position, "mode": 0 if mode == Surface.Mode.HIGH_COLOR else 0x40})


func draw(canvas: Image, plate: Dictionary = {}, origin := Vector2i.ZERO) -> void:
	prepare(canvas, plate, origin)
	canvas.blit_rect(image, Rect2i(Vector2i.ZERO, area.size), area.position)


func prepare(canvas: Image, plate: Dictionary, origin: Vector2i) -> void:
	var current := canvas.get_region(area).get_data()
	if background != current:
		var corner := Surface.new(area.size, false)
		OriginalImage.restore_rgb555(corner, current)
		if not plate.is_empty():
			Art.draw(corner, plate, origin - area.position, 0x40, true)
		for sprite: Dictionary in sprites:
			Art.draw(corner, sprite, sprite["position"] - area.position, sprite["mode"], true)
		background = current
		image = Image.create_from_data(area.size.x, area.size.y, false, Image.FORMAT_RG8, corner.words)
