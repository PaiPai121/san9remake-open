extends RefCounted
## Publish an engine profile only after its complete replacement is written.


static func save(profile: ConfigFile, path: String) -> Error:
	var target := ProjectSettings.globalize_path(path)
	var nonce := Crypto.new().generate_random_bytes(16)
	if nonce.is_empty():
		return ERR_CANT_CREATE
	var pending := target + "." + nonce.hex_encode() + ".tmp"
	var error := profile.save(pending)
	if error == OK:
		error = DirAccess.rename_absolute(pending, target)
	if error != OK and FileAccess.file_exists(pending):
		DirAccess.remove_absolute(pending)
	return error
