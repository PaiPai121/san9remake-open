extends RefCounted
## The same original trial palette selection applies to speech, profiles and command portraits.

const Art = preload("res://presentation/menu/menu_art.gd")
static var _trials: Dictionary
static var _small := {}


static func alternates(state: GameState) -> Dictionary:
	if state.head_mode != 9:
		return {}
	if _trials.is_empty():
		var art: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://imported/messages/map/art.json"))
		_trials = art["trial_palettes"]
	var trial := int(CampaignLoader.campaign_definition(state.campaign_id)["trial"])
	return _trials.get(str(trial), {})


static func large(art: Art, state: GameState, id: int) -> Image:
	var member := "G_FaceL.s9" if id < 786 else "G_FacLPK.s9"
	var bank := int(alternates(state).has(str(id)))
	return art.graphic(8000 + id + bank * 1000, [member, id if id < 786 else id - 786, bank, "P_Face.s9"], true)


static func small_override(state: GameState, id: int, selector := false) -> Texture2D:
	if not alternates(state).has(str(id)):
		return null
	if not _small.has(id):
		# The selector keeps index zero opaque, the command panel keys it out.
		var art := Art.new()
		if art.bitmaps.load_bundle() != OK:
			push_error("Cannot read trial portrait %d" % id)
			return null
		var binding := ["G_FaceS.s9", id, 1, "P_Face.s9"]
		_small[id] = [ImageTexture.create_from_image(art.graphic(id, binding)),
			ImageTexture.create_from_image(art.graphic(id, binding, true))]
	return _small[id][int(selector)]
