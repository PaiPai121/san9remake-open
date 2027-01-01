extends Control
## The original three-state, nine-cell formation background. The parent
## composition window owns officers and drag interactions.

signal cell_selected(position: int)

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const DIR := "res://imported/sortie/formation/%d.png"
const RULES := "res://assets/original/art/sortie-dialog-rules.json"
const CELL := Vector2i(144, 88)

var _highlight := -1
var _base := -1
var _bases: Dictionary
var _textures: Dictionary = {}
var _cells: Array[TextureButton] = []


func setup() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RULES))
	_bases = rules["formation_art"]["formation_bases"]
	size = Vector2(CELL * 3)
	for index in 9:
		var cell := CampaignButton.new()
		cell.mouse_filter = Control.MOUSE_FILTER_PASS
		cell.position = Vector2(Vector2i(index % 3, index / 3) * CELL)
		cell.activated.connect(func(_at: Vector2) -> void: cell_selected.emit(index))
		add_child(cell)
		_cells.append(cell)


func cell_rect(index: int) -> Rect2:
	return Rect2(position + _cells[index].position, Vector2(CELL))


func show_formation(formation: int, positions: Array) -> Error:
	var key := str(formation)
	if not _bases.has(key):
		return ERR_UNAVAILABLE
	_highlight = -1
	_base = int(_bases[key])
	for index in 9:
		var active := false
		for position: Variant in positions:
			if int(position) == index:
				active = true
				break
		var cell := _cells[index]
		cell.disabled = not active
		_paint_cell(index, 1 if active else 0)
	return OK


func highlight(index: int) -> void:
	if index == _highlight:
		return
	if _highlight >= 0:
		_paint_cell(_highlight, 1)
	_highlight = index
	if index >= 0:
		_paint_cell(index, 2)


func _paint_cell(index: int, frame: int) -> void:
	var cell := _cells[index]
	var graphic := _base + frame
	if _textures.has(graphic) and cell.texture_normal != null and cell.texture_normal.atlas == _textures[graphic]:
		return
	cell.texture_normal = _cell_texture(graphic, index)
	cell.texture_pressed = cell.texture_normal
	cell.texture_disabled = cell.texture_normal


func _cell_texture(graphic: int, index: int) -> AtlasTexture:
	if not _textures.has(graphic):
		_textures[graphic] = OriginalImage.load_keyed_texture(DIR % graphic)
	var texture := AtlasTexture.new()
	texture.atlas = _textures[graphic]
	texture.region = Rect2(Vector2(Vector2i(index % 3, index / 3) * CELL), Vector2(CELL))
	return texture
