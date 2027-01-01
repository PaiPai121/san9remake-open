extends RefCounted
## The original five-entry rotation, exposed in Companion's slots 36–40.

const DIRECTORY := "user://saves/auto"
const FIRST_SLOT := 36
const SLOT_COUNT := 5


static func path_for(state: GameState, directory: String) -> String:
	var start := CampaignLoader.scenario_start_date(state.scenario_id)
	var elapsed := (state.year - start.x) * 360 + (state.month - start.y) * 30 + state.day - start.z
	var slot := FIRST_SLOT + (elapsed / 10) % SLOT_COUNT
	return slot_path(directory, slot)


static func slot_path(directory: String, slot: int) -> String:
	return directory.path_join("auto_%02d.json" % slot)


static func is_slot_path(path: String, directory: String) -> bool:
	if directory.is_empty():
		return false
	var absolute := ProjectSettings.globalize_path(path).simplify_path()
	if absolute.get_base_dir() != ProjectSettings.globalize_path(directory).simplify_path():
		return false
	for slot in range(FIRST_SLOT, FIRST_SLOT + SLOT_COUNT):
		if absolute.get_file() == "auto_%02d.json" % slot:
			return true
	return false
