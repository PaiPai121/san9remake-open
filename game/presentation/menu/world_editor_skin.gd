extends "res://presentation/menu/menu_art.gd"
## The shared original PK editor frame, panel surfaces and resource bindings.

var map_anchors: Array[Vector2i]


func load_editor_art() -> Error:
	var error := bitmaps.load_bundle()
	if error != OK:
		return error
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/world-editor.json"))
	if not manifest is Dictionary:
		return ERR_FILE_CORRUPT
	palette_bindings = manifest["graphics"]
	for city: Array in manifest["information_map"]["cities"]:
		map_anchors.append(Vector2i(city[0], city[1]))
	return OK


func editor_frame(size: Vector2i, title_width: int, panels: Array[Rect2i], sidebar_height: int) -> Image:
	var w := size.x
	var h := size.y
	var result := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	result.blit_rect(graphic(1296), Rect2i(0, 0, w - 76, h - 97), Vector2i(39, 44))
	for piece: Array in [[1294, 104, 12, title_width, 80], [1288, 248 + title_width, 12, w - 480 - title_width, 36],
			[1283, w - 428, h - 100, 336, 80], [1285, 196, h - 56, w - 768, 36],
			[1286, 20, 132, 24, h - 308], [1287, w - 44, 132, 24, h - 308]]:
		tile(result, graphic(piece[0]), Rect2i(piece[1], piece[2], piece[3], piece[4]))
	for piece: Array in [[1295, 104 + title_width, 12], [1282, w - 572, h - 100],
			[1290, 0, 0], [1292, w - 232, 0], [1289, 0, h - 176], [1291, w - 92, h - 172]]:
		var part := graphic(piece[0])
		result.blend_rect(part, Rect2i(Vector2i.ZERO, part.get_size()), Vector2i(piece[1], piece[2]))
	for panel in panels:
		_panel(result, panel)
	var sidebar := graphic(1311)
	result.blend_rect(sidebar, Rect2i(0, 0, 128, sidebar_height - 20), Vector2i(w - 248, 108))
	result.blend_rect(sidebar, Rect2i(0, sidebar.get_height() - 20, 128, 20), Vector2i(w - 248, 88 + sidebar_height))
	return result


func _panel(target: Image, rect: Rect2i) -> void:
	var border := frame([1303, 1304, 1305, 1306, -1, 1307, 1308, 1309, 1310], rect.size)
	var inner := rect.size - Vector2i(8, 8)
	target.blit_rect(graphic(1360), Rect2i(rect.position - Vector2i(93, 108), inner), rect.position + Vector2i(4, 4))
	target.blend_rect(border, Rect2i(Vector2i.ZERO, border.get_size()), rect.position)
