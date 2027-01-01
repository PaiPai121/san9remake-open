extends Node
## Coordinates the original sortie windows without mutating the campaign.
## The owner presents the resulting reports before adopting the candidate.

signal prepared(plan: Dictionary)
signal cancelled
signal unavailable(reason: String)

const Composition = preload("res://presentation/menu/sortie_dialog.gd")
const Target = preload("res://presentation/menu/sortie_target_dialog.gd")
const Settings = preload("res://presentation/menu/sortie_settings_dialog.gd")
const Confirmation = preload("res://presentation/menu/sortie_confirmation.gd")
const TargetConfirmation = preload("res://core/commands/sortie_target_confirmation.gd")
const Order = preload("res://core/commands/sortie_order.gd")

var _composition := Composition.new()
var _target := Target.new()
var _settings := Settings.new()
var _confirmation := Confirmation.new()
var _selection: RefCounted
var _objective := -1
var _warnings: Array = []
var _warning_index := 0
var _caller := -1


func setup(font: OriginalFont, terrain: CampaignTerrain) -> void:
	add_child(_composition)
	_composition.setup(font)
	_composition.cancelled.connect(func() -> void: cancelled.emit())
	_composition.confirmed.connect(func(value: RefCounted) -> void:
		_selection = value
		_target.open(_selection))
	add_child(_target)
	_target.setup(font, terrain)
	_target.cancelled.connect(_composition.resume)
	_target.selected.connect(_target_selected)
	add_child(_settings)
	_settings.setup(font, terrain)
	_settings.closed.connect(_settings_closed)
	add_child(_confirmation)
	_confirmation.setup(font)
	_confirmation.answered.connect(func(accepted: bool) -> void:
		if accepted:
			_show_next_warning()
		else:
			reopen_map())


func open(state: GameState, force_id: int, city_id: int, caller_id: int) -> bool:
	if not state.persons.has(caller_id):
		return false
	_caller = caller_id
	return _composition.open(state, force_id, city_id)


func choose_target(target_id: int) -> bool:
	return _target.choose_target(target_id)


func reopen_map() -> void:
	_target.open(_selection, "sortie", true)


func choosing_map_target() -> bool:
	return _target._root.visible and not _target._list._root.visible


func _target_selected(target_id: int) -> void:
	if Order.validate_sortie(_selection, target_id) != OK:
		unavailable.emit("The selected target cannot receive this sortie order")
		reopen_map()
		return
	var result: Dictionary = TargetConfirmation.prepare(_selection, target_id)
	if result["error"] != OK:
		unavailable.emit(result.get("reason", "Target confirmation is unavailable"))
		reopen_map()
		return
	_objective = target_id
	_warnings = result["warnings"]
	_warning_index = 0
	_show_next_warning()


func _show_next_warning() -> void:
	if _warning_index == _warnings.size():
		if not _settings.open(_selection, _objective):
			unavailable.emit("Final sortie settings are unavailable")
			reopen_map()
		return
	var message: Dictionary = TargetConfirmation.message(_selection.state, _warnings[_warning_index])
	if message["error"] != OK or not _confirmation.open_question(message.get("text", PackedByteArray())):
		unavailable.emit(message.get("reason", "Target confirmation text is unavailable"))
		reopen_map()
		return
	_warning_index += 1


func _settings_closed(accepted: bool) -> void:
	if not accepted:
		reopen_map()
		return
	var plan: Dictionary = Order.prepare_sortie(_selection, _objective, true, _caller)
	if plan["error"] != OK:
		unavailable.emit(plan.get("reason", "Sortie state changed before confirmation"))
		reopen_map()
		return
	prepared.emit(plan)
