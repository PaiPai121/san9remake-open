extends RefCounted
## Original officer response and troop-count report for conscription.

const Development = preload("res://core/rules/development_feedback.gd")
const Patrol = preload("res://core/rules/patrol_feedback.gd")


static func prepare(state: GameState, plan: Dictionary) -> Dictionary:
	var metadata: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Development.TEMPLATE))
	var city: GameState.City = state.cities[plan["city"]]
	var force: GameState.Force = state.forces[plan["force"]]
	var rng := RandomNumberGenerator.new()
	rng.state = state.rng.state
	var speaker: GameState.Person = state.persons[plan["people"][0]]
	var ruler: GameState.Person = state.persons[force.ruler]
	var id := 0x1600
	if speaker.status == 0:
		id = 0x15fc if speaker.female else 0x15fe
	elif Patrol._senior_relative(speaker, ruler):
		id = 0x15fd if speaker.female else 0x15ff
	var line := Patrol._speech_text(city, id, rng.randi_range(0, 2), null, Development.TEMPLATE)
	var raw := String(metadata["reports"]["recruitment"]).hex_decode()
	var recruits: int = plan["recruits"]
	var report := Development.format_report(raw, city, [city.soldiers + recruits, recruits], metadata)
	if line.is_empty() or report.is_empty():
		return {"error": ERR_FILE_CORRUPT}
	return {"error": OK, "rng_after": rng.state, "messages": [
		{"type": "person", "speaker": speaker.id, "force": force.id, "sound_id": 170, "text": line},
		{"type": "report", "sound_id": 15, "text": report}]}
