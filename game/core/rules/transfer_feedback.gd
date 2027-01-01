extends RefCounted
## Departure message 0x161a and its original speaker-dependent variants.

const Departure = preload("res://core/rules/sortie_feedback.gd")
const MESSAGES := "res://imported/development/messages.json"


static func prepare(random: RandomNumberGenerator, speaker: GameState.Person, ruler: GameState.Person, force: int, destination: PackedByteArray) -> Dictionary:
	var message := 0x1623 if speaker.health >= 5 else 0x1624
	if speaker.female:
		if speaker.status == 0:
			message = 0x161b if speaker.health >= 5 else 0x161c
		elif Departure.senior_relative(speaker, ruler):
			message = 0x161d if speaker.health >= 5 else 0x161e
	elif speaker.status == 0:
		message = 0x161f if speaker.health >= 5 else 0x1620
	elif Departure.senior_relative(speaker, ruler):
		message = 0x1622
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MESSAGES))
	var options: Array = source["normal_speech_variants"][str(message)]
	if options.size() != 3:
		return {}
	var variant := random.randi_range(0, 2)
	var template := String(options[variant])
	var styled_name := "1b5b3462" + destination.hex_encode() + "1b5b62"
	var raw := template.replace("023da8", styled_name).hex_decode()
	return {"type": "transfer_departure", "speaker": speaker.id, "force": force,
		"text": raw + PackedByteArray([0]), "sound_id": 170, "message_id": message, "variant": variant}
