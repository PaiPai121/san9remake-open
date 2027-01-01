extends RefCounted
## Bind the original epilogue dialogue to the victorious court.

const MessageVM = preload("res://scripts/original/message_vm.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const SortieFeedback = preload("res://core/rules/sortie_feedback.gd")

# Each list gives the speakers and people referenced by that line, in message slot order.
# Roles 0–4 are the ruler, chancellor, marshal, protector, and successor.
const PEOPLE := {
	7577: [0], 7578: [0], 7579: [0], 7584: [1, 2, 3, 4], 7585: [0, 1, 2, 3],
	7586: [1, 0], 7587: [2, 0], 7588: [3, 0], 7589: [0, 4], 7590: [4, 0],
	7594: [0], 7595: [2, 3], 7597: [0], 7598: [2, 3, 0], 7599: [0, 2, 3],
	7600: [3], 7601: [3], 7602: [3, 3, 3], 7603: [1], 7607: [0], 7608: [0],
	7609: [0], 7610: [0], 7611: [0], 7612: [1], 7614: [0], 7616: [0],
	7619: [0, 1], 7621: [1, 2, 3], 7622: [0], 7623: [0, 2, 3], 7624: [1],
	7627: [0], 7628: [0], 7629: [0, 4, 1], 7630: [0, 1], 7631: [0, 4, 1],
}
const YEAR_OFFSETS := {7574: 0, 7594: 2, 7595: 3, 7599: 6, 7602: 6, 7603: 6, 7607: 10, 7620: 5,
	7628: 15, 7639: 18}

var roles: Array[int] = []
var country: PackedByteArray
var year: int
var _state: GameState
var _vm := MessageVM.new()
var _texts := San9TextData.new()
var _rng := RandomNumberGenerator.new()


func setup(state: GameState, winner: int) -> Error:
	_state = state
	roles.assign([state.forces[winner].ruler])
	country = state.force_name_bytes(winner)
	year = state.year
	_rng.state = state.rng.state
	return _texts.load_bundle()


func line(id: int) -> PackedByteArray:
	var people: Array[GameState.Person] = []
	var slots: Array = PEOPLE.get(id, [])
	if id in range(7632, 7640):
		slots = [0, 4, 1] if roles.size() == 5 else [0]
	for role: int in slots:
		people.append(_state.persons[roles[role]])
	var numbers: Array[int] = []
	if YEAR_OFFSETS.has(id):
		numbers.append(year + int(YEAR_OFFSETS[id]))
	var message := _vm.prepare_with_entities(_texts, id, _atom.bind(people), _relation.bind(people),
		_rng.randi(), _state.story_mode, numbers)
	if not message["resolved"]:
		push_error("Ending message %d: %s" % [id, message["error"]])
		return PackedByteArray()
	return message["display_bytes"]


func _atom(family: int, slot: int, field: int, people: Array[GameState.Person]) -> Variant:
	if family == 3 and slot == 0 and field == 0xc7:
		return Feedback._name("name_inline_prefix", country)
	if family != 0 or slot < 0 or slot >= people.size():
		return null
	var person := people[slot]
	match field:
		0x91: return person.disposition
		0xda: return Feedback._name("name_inline_prefix", Feedback._trim(person.surname_code) + Feedback._trim(person.given_name_code))
		0xdb: return Feedback._name("name_inline_prefix", person.surname_code)
		0xf7: return int(person.female)
	return null


static func _relation(operation: int, first: int, second: int, people: Array[GameState.Person]) -> int:
	var a := people[first]
	var b := people[second]
	match operation:
		3: return int(a.id == b.parent or b.id == a.parent)
		5: return int(a.kinship_group >= 0 and a.kinship_group == b.kinship_group)
		6: return int(SortieFeedback.senior_relative(a, b))
	return 0
