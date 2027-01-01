extends CanvasLayer
## The final court, policy selection, and original national epilogue.

const EndingFrame := preload("res://presentation/screens/ending_frame.gd")
const Ending = preload("res://core/rules/national_ending.gd")
const Dialogue = preload("res://core/rules/ending_dialogue.gd")
const ChoiceWindow = preload("res://presentation/menu/exit_options.gd")
const CountryCatalog = preload("res://presentation/menu/information_catalog.gd")
const Countries = preload("res://core/rules/country_titles.gd")
const Confirmation = preload("res://presentation/menu/sortie_confirmation.gd")
const Preferences = preload("res://presentation/game_preferences.gd")

const OFFICE_COLUMNS := ["1b1e6a6ea21c1d530b", "1b6a6ea21c1d1e530b", "1b1c6a6ea21d1e530b", "1e1b1c1da253510b"]
const POLICY_CAPTIONS := ["bad9c551a46ab3b0abac00", "c163ba61b0eaa4baabac00"]
const MUSIC_FADE_STEPS := 60
const Music = preload("res://presentation/campaign_music.gd")
const START_LINES := [[7594, 7599, 7603, 7607], [7611, 7616, 7620, 7624]]
const SUCCESS_LINES := [[7595, 7600, 7604, 7608], [7612, 7617, 7621, 7625]]
const FAILURE_LINES := [
	{&"undersized": 7596, &"soldiers": 7597, &"leadership": 7598, &"order": 7601,
		&"strength": 7602, &"commerce": 7605, &"naval": 7606, &"tribes": 7609, &"tactics": 7610},
	{&"undersized": 7613, &"durability": 7614, &"knowledge": 7615, &"reputation": 7618,
		&"affinity": 7619, &"supplies": 7622, &"leadership": 7623, &"order": 7626, &"treasures": 7627},
]
const INSETS := {
	7595: 3022, 7596: 3033, 7597: 3033, 7598: 3033, 7600: 3023, 7601: 3033, 7602: 3033,
	7604: 3024, 7605: 3025, 7606: 3025, 7608: 3026, 7609: 3034, 7610: 3034,
	7612: 3027, 7613: 3029, 7614: 3029, 7615: 3029, 7617: 3028, 7618: 3029, 7619: 3036,
	7621: 3030, 7622: 3033, 7623: 3033, 7625: 3031, 7626: 3032, 7627: 3032, 7628: 3035,
}
const CLOUDS := [
	[[3004, 512, 96, -816], [3005, 744, 144, -264], [3006, 80, 472, -816]],
	[[3007, 0, 240, -1024], [3008, 0, 384, -1024], [3009, 0, 0, -1024]],
]
const BADGES := [
	[[3010, 560, 104, 3037, 576, 122], [3011, 368, 116, 3038, 384, 136],
		[3012, 480, 320, 3039, 496, 344], [3013, 184, 128, 3040, 204, 176]],
	[[3018, 112, 88, 3041, 166, 162], [3019, 200, 392, 3042, 256, 460],
		[3020, 624, 408, 3043, 690, 483], [3021, 704, 80, 3044, 763, 157]],
]

var _state: GameState
var _winner: int
var _dialogue := Dialogue.new()
var _narration := OrdinaryMessage.new()
var _speech := BushoMessage.new()
var _choices := ChoiceWindow.new()
var _country_catalog := CountryCatalog.new()
var _confirm := Confirmation.new()
var _selector := PersonSelector.new()
var _court := Node2D.new()
var _landscape := Node2D.new()
var _badges := Node2D.new()
var _overlay := Node2D.new()
var _inset := Node2D.new()
var _curtains: Array[TextureRect] = []
var _scrolls: Array[Tween] = []


func setup(font: OriginalFont) -> void:
	layer = 45
	var stage := MapView.WindowPlayback.centered_content(self)
	for art: Node2D in [_court, _landscape, _badges, _inset, _overlay]:
		stage.add_child(art)
	for window: CanvasLayer in [_narration, _speech, _choices, _country_catalog, _confirm, _selector]:
		add_child(window)
		window.setup(font)
	_selector.layer = 54
	_country_catalog.layer = 54


func play_ending(state: GameState, soundtrack: AudioStreamPlayer, chronicle: CanvasLayer) -> Error:
	_state = state
	_winner = state.victorious_force()
	var error := _dialogue.setup(state, _winner)
	if error != OK:
		return error
	soundtrack.stop_track()
	soundtrack.play_interlude(26)
	if not _narration.open_illustrated(_dialogue.line(7574), _wait(), 63):
		return ERR_INVALID_DATA
	await _narration.closed
	soundtrack.stop_track()
	chronicle.layer = 47
	if chronicle.open_chronology(state) != OK:
		return ERR_INVALID_DATA
	await chronicle.closed
	_frame(_court, 3047)
	soundtrack.play_track(21)
	if not await _found_country():
		return ERR_INVALID_DATA
	var candidates := Ending.candidates(state, _winner)
	var has_offices := candidates.size() >= 4
	if not await _officer_speech(7579 if has_offices else 7578, 0):
		return ERR_INVALID_DATA
	if has_offices and not await _appoint(candidates):
		return ERR_INVALID_DATA
	var policy := await _choose_policy()
	if policy < 0:
		return ERR_INVALID_DATA
	var appointees: Array[int] = _dialogue.roles.slice(1)
	var result := Ending.resolve(state, _winner, appointees, policy)
	if result["error"] != OK:
		return result["error"]
	_show_curtains()
	if not await _narrate(7593):
		return ERR_INVALID_DATA
	await _open_map(policy)
	for stage in int(result["stage"]):
		if not await _narrate(START_LINES[policy][stage]):
			return ERR_INVALID_DATA
		var success: bool = stage + 1 < result["stage"] or result["reason"] == &"complete"
		var line: int = SUCCESS_LINES[policy][stage] if success else FAILURE_LINES[policy][result["reason"]]
		if success:
			_add_badge(policy, stage)
		if not await _show_inset(line):
			return ERR_INVALID_DATA
	if has_offices:
		if not await _show_inset(7628) or not await _show_succession(result, policy):
			return ERR_INVALID_DATA
		soundtrack.play_track(-1, MUSIC_FADE_STEPS)
		await get_tree().create_timer((MUSIC_FADE_STEPS + 1) * Music.FADE_STEP_TIME).timeout
	if not _narration.open(_dialogue.line(7632 + int(result["outcome"])), _wait(), ""):
		return ERR_INVALID_DATA
	await _narration.closed
	return OK


func _found_country() -> bool:
	var force: GameState.Force = _state.forces[_winner]
	if force.has_country_name and Countries.title(_state, force) != 9:
		return true
	var candidates := Countries.manual_choices(_state)
	if candidates.is_empty():
		return false
	var picked: int = await _country_catalog.choose_country_title(_state, candidates, _narration, _confirm)
	if picked < 0:
		return false
	_dialogue.country = Countries.name_bytes(_state, picked)
	return await _report(7577)


func _appoint(candidates: Array[int]) -> bool:
	while true:
		var role := _dialogue.roles.size() - 1
		if role == 4:
			if not _confirm.open_question(_dialogue.line(7584)):
				return false
			if await _confirm.answered:
				break
			_dialogue.roles.pop_back()
			continue
		if not await _report(7580 + role):
			return false
		var available: Array[int] = candidates.filter(func(id: int) -> bool: return id not in _dialogue.roles)
		available.sort_custom(func(a: int, b: int) -> bool:
			var left: GameState.Person = _state.persons[a]
			var right: GameState.Person = _state.persons[b]
			var left_score := left.effective_politics if role == 3 else left.effective_leadership
			var right_score := right.effective_politics if role == 3 else right.effective_leadership
			return a < b if left_score == right_score else left_score > right_score)
		if not _selector.open_single_choice(_state, available, -1, "national_ending", -1, OFFICE_COLUMNS[role].hex_decode()):
			return false
		if await _selector.closed:
			_dialogue.roles.append(_selector.selection.selector_selected[0])
		elif role > 0:
			_dialogue.roles.pop_back()
		_selector.selection = null
	for i in 6:
		var speakers := [0, 1, 2, 3, 0, 4]
		if not await _officer_speech(7585 + i, speakers[i]):
			return false
	return true


func _choose_policy() -> int:
	var captions: Array[PackedByteArray] = [POLICY_CAPTIONS[0].hex_decode(), POLICY_CAPTIONS[1].hex_decode()]
	while true:
		if _choices.open_choices(captions, _dialogue.line(7591)) != OK:
			return -1
		var picked: int = await _choices.selected
		if not _confirm.open_question(_dialogue.line(7592 if picked == Ending.Policy.EXPANSION else 7640)):
			return -1
		if await _confirm.answered:
			return picked
	return -1


func _officer_speech(line: int, role: int) -> bool:
	var person: GameState.Person = _state.persons[_dialogue.roles[role]]
	if not _speech.open_speech(_dialogue.line(line), person.portrait, person.surname_code + person.given_name_code,
			_dialogue.country, 170, _wait()):
		return false
	await _speech.closed
	return true


func _report(line: int) -> bool:
	if not _narration.open(_dialogue.line(line), _wait(), ""):
		return false
	await _narration.closed
	return true


func _narrate(line: int) -> bool:
	if not _narration.open_ending_narration(_dialogue.line(line), _wait()):
		return false
	await _narration.closed
	return true


func _show_inset(line: int) -> bool:
	var frame := _frame(_inset, 3050, Vector2(240, 176))
	var art := _frame(_inset, INSETS[line], Vector2(256, 192))
	var played := await _narrate(line)
	frame.queue_free()
	art.queue_free()
	return played


func _open_map(policy: int) -> void:
	var expansion := policy == Ending.Policy.EXPANSION
	_frame(_landscape, 3000 if expansion else 3003)
	var clouds := EndingFrame.cloud_window(_landscape)
	for cloud: Array in CLOUDS[policy]:
		var x := float(cloud[1])
		var y := float(cloud[2])
		var lower := float(cloud[3])
		var upper := 1024.0 if expansion else 0.0
		var span := upper - lower
		var first := _frame(clouds, cloud[0], Vector2(x, y))
		var second := _frame(clouds, cloud[0], Vector2(x + 1024, y))
		if expansion:
			first.modulate.a = 128.0 / 255
			second.modulate.a = 128.0 / 255
		var scroll := create_tween().set_loops()
		_scrolls.append(scroll)
		scroll.tween_method(func(distance: float) -> void:
			var left := upper - fposmod(upper - x + floorf(distance), span)
			first.position.x = left
			second.position.x = left + 1024
			, 0.0, span, span / 20.0)
	if expansion:
		_frame(_landscape, 3001, Vector2(0, 88))
		_frame(_landscape, 3002, Vector2(920, 88))
	_landscape.modulate.a = 0.0
	var fade := create_tween()
	fade.tween_property(_landscape, "modulate:a", 1.0, 3.2)
	await fade.finished


func _add_badge(policy: int, stage: int) -> void:
	var badge: Array = BADGES[policy][stage]
	_frame(_badges, badge[0], Vector2(badge[1], badge[2]))
	_frame(_badges, badge[3], Vector2(badge[4], badge[5]))


func _show_curtains() -> void:
	_curtains = [_frame(_overlay, 3045), _frame(_overlay, 3046, Vector2(0, 648))]


func _show_succession(result: Dictionary, policy: int) -> bool:
	var chancellor: GameState.Person = _state.persons[_dialogue.roles[1]]
	var early: bool = result["stage"] == 1 or (policy == Ending.Policy.PROSPERITY and result["stage"] == 3)
	var stable: bool = result["stable"]
	for scroll in _scrolls:
		scroll.kill()
	_landscape.hide()
	_badges.hide()
	var art := _frame(_inset, 3048 if stable else 3049, Vector2(0, -384))
	if not await _narrate(7629 if stable else 7630 if early and chancellor.effective_politics < 80 else 7631):
		return false
	for curtain in _curtains:
		curtain.hide()
	var slide := create_tween()
	slide.tween_property(art, "position:y", 0.0, 0.384)
	await slide.finished
	await get_tree().create_timer(2.5 if stable else 5.0).timeout
	return true


func _frame(parent: Node, graphic: int, at := Vector2.ZERO) -> TextureRect:
	var part := EndingFrame.new(graphic, at)
	parent.add_child(part)
	return part


static func _wait() -> float:
	return Preferences.message_seconds()
