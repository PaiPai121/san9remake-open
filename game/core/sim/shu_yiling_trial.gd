extends RefCounted
## Liu Bei's Yiling campaign, Lu Xun's ambush and Guan Xing's revenge.

const Dialogue := preload("res://core/sim/scripted_dialogue.gd")
const Duel := preload("res://core/sim/trial_duel.gd")
const Health := preload("res://core/rules/officer_health.gd")
const History := preload("res://core/sim/historical_battle.gd")
const Sortie := preload("res://core/sim/trial_sortie.gd")

const LIU_BEI := 621
const GUAN_XING := 102
const ZHUGE_LIANG := 278
const MA_LIANG := 507
const SUN_QUAN := 349
const LU_XUN := 590
const GAN_NING := 113
const XU_SHENG := 282
const PAN_ZHANG := 511
const MI_FANG := 518
const FU_SHIREN := 524
const HUANG_ZHONG := 176
const FENG_XI := 521
const SHA_MOKE := 224
const ZUO_CI := 682
const REPORTER := 695
const JIANGLING := 30
const YONGAN := 37
const ZITONG := 39
const YIDU := 144
const JIANGJIN := 146
const BAXI := 165
const GUANGHAN := 173
const START := Vector3i(222, 4, 1)
const EXTERNAL_REINFORCEMENTS := 222 * 360 + 4 * 30
const DEADLINE := 222 * 360 + 9 * 30
const GUIDE_MESSAGE := 0x372b
const GAN_NING_COLUMN: Array[int] = [GAN_NING, 240, 641, 640, 271]
const XU_SHENG_COLUMN: Array[int] = [XU_SHENG, 548, 308, 579, 270]


static func introduction_pending(state: GameState) -> bool:
	return not state.trial_introduction_seen and Vector3i(state.year, state.month, state.day) == START


static func introduction(state: GameState) -> Dictionary:
	var opening := Dialogue.prepare(state, JIANGLING, [[0x3510, LIU_BEI], [0x3511, GUAN_XING], [0x3512, LIU_BEI]])
	if opening["error"] == OK:
		opening["events"][0]["messages"].back()["guide_after"] = GUIDE_MESSAGE
	return opening


static func opening_orders(state: GameState, terrain: RefCounted) -> Dictionary:
	var sun := History.realm(state, state.person_force(SUN_QUAN))
	var lines := [[0x3519, LU_XUN, sun.id], [0x351a, HUANG_ZHONG], [0x351b, FENG_XI], [0x351c, SHA_MOKE], [0x351d, SUN_QUAN, sun.id]]
	var gan := Sortie.attack(state, terrain, sun.id, Vector2i(YIDU, YONGAN), GAN_NING_COLUMN, 20000, 4, 20)
	if gan["error"] != OK:
		return gan
	if gan.has("army"):
		lines.append([0x351e, MA_LIANG])
	var xu := Sortie.attack(state, terrain, sun.id, Vector2i(BAXI, YONGAN), XU_SHENG_COLUMN, 20000, 4, 20)
	if xu["error"] != OK:
		return xu
	if xu.has("army"):
		lines.append([0x351f, GUAN_XING])
	lines.append_array([[0x3520, LIU_BEI], [0x3521, GAN_NING, sun.id], [0x3522, XU_SHENG, sun.id]])
	var trap := Dialogue.prepare(state, JIANGLING, lines)
	if trap["error"] == OK:
		for id: int in [HUANG_ZHONG, FENG_XI, SHA_MOKE]:
			var army: GameState.Army = state.armies.get(state.persons[id].location)
			if army != null:
				army.military_status = 6
				army.status_days = maxi(army.status_days, 40)
		History.adjust_morale(History.realm_military(state, state.player_force), -20)
		History.adjust_morale(History.realm_military(state, sun.id), 20)
	return trap


static func settle(state: GameState) -> GameState.Outcome:
	var liu := History.realm(state, state.person_force(LIU_BEI))
	if liu == null or liu.ruler != LIU_BEI or state.persons[LIU_BEI].status != 0 or History.realm(state, state.cities[ZITONG].owner) != liu:
		return GameState.Outcome.DEFEAT
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	if date >= DEADLINE or History.realm(state, state.cities[JIANGLING].owner) == liu:
		return GameState.Outcome.VICTORY
	return GameState.Outcome.IN_PROGRESS


static func advance(state: GameState, terrain: RefCounted) -> Dictionary:
	var idle := {"error": OK, "events": []}
	var sun := History.realm(state, state.person_force(SUN_QUAN))
	if sun == null or sun.ruler != SUN_QUAN:
		return idle
	for officers: Array[int] in [GAN_NING_COLUMN, XU_SHENG_COLUMN]:
		var attack := Sortie.attack(state, terrain, sun.id, Vector2i(YONGAN, ZITONG), officers, 20000, 5, 20)
		if attack["error"] != OK:
			return attack
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	if date >= EXTERNAL_REINFORCEMENTS:
		for wave: Array in [[GUANGHAN, [PAN_ZHANG], 35000], [BAXI, [342, 236, 225, 500, 581], 40000],
				[YIDU, [111, 634, 355, 241, 628], 40000]]:
			var officers: Array[int] = []
			officers.assign(wave[1])
			var attack := Sortie.attack(state, terrain, sun.id, Vector2i(wave[0], ZITONG), officers, wave[2], 5, 20)
			if attack["error"] != OK:
				return attack
	return idle


static func garrison_encounter(state: GameState, _terrain: RefCounted, army: GameState.Army, site: int) -> Dictionary:
	var sun := History.realm(state, state.building(YIDU).owner)
	var liu := History.realm(state, army.owner)
	if site != YIDU or state.shu_yiling_avenged or GUAN_XING not in army.officers or sun == null or sun.ruler != SUN_QUAN \
			or liu == null or liu.ruler != LIU_BEI:
		return {"error": OK, "events": []}
	var revenge := Dialogue.prepare(state, YIDU, [[0x3523, GUAN_XING], [0x3524, MI_FANG, sun.id], [0x3525, GUAN_XING],
		[0x3526, FU_SHIREN, sun.id], [0x3527, GUAN_XING], [0x3528, MI_FANG, sun.id], [0x3529, FU_SHIREN, sun.id], [0x352a, GUAN_XING]])
	if revenge["error"] == OK:
		History.adjust_morale(History.realm_military(state, liu.id), 20)
		state.shu_yiling_avenged = true
		revenge["resume_combat"] = true
	return revenge


static func encounter(state: GameState, terrain: RefCounted, first: GameState.Army, second: GameState.Army) -> Dictionary:
	var guan := first if GUAN_XING in first.officers else second
	var pan := second if guan == first else first
	if state.shu_yiling_pan_zhang_dueled or GUAN_XING not in guan.officers or PAN_ZHANG not in pan.officers \
			or not Duel.armies_in_contact(terrain, guan, pan):
		return {"error": OK, "events": []}
	var officers := Vector2i(GUAN_XING, PAN_ZHANG)
	var owners := Vector2i(guan.owner, pan.owner)
	var square := guan.position / 5
	var duel := Duel.prepare(state, square, officers, owners, [[0x352b, 0], [0x352c, 1]], [[[0x3530, 1], [0x3531, 0]], []])
	if duel["error"] != OK:
		return duel
	var death := Duel.resolve_deaths(state, terrain, duel, officers, owners, square)
	if death != OK:
		return {"error": death}
	state.shu_yiling_pan_zhang_dueled = true
	return duel


static func building_entered(state: GameState, site: int, force: int) -> Dictionary:
	var court := History.realm(state, force)
	if site == YONGAN and court != null and court.ruler == SUN_QUAN and not state.shu_yiling_liu_bei_ill and state.persons[LIU_BEI].status == 0:
		var illness := Dialogue.prepare(state, YONGAN, [[0x3537, LIU_BEI], [0x3538, ZHUGE_LIANG]])
		if illness["error"] == OK:
			Health.set_health(state.persons[LIU_BEI], 7)
			state.shu_yiling_liu_bei_ill = true
		return illness
	if site == JIANGJIN and court != null and court.ruler == LIU_BEI and not state.shu_abacus_seen:
		var treasure := Dialogue.prepare(state, JIANGJIN, [[0x3513, REPORTER, -1], [0x3514, LIU_BEI], [0x062a],
			[0x3515, ZUO_CI, -1], [0x3516, REPORTER, -1], [0x3517, ZUO_CI, -1], [0x3518, LIU_BEI]])
		if treasure["error"] == OK:
			treasure["events"][0]["messages"][2]["still_id"] = 165
			treasure["events"][0]["shu_abacus"] = true
			state.shu_abacus_seen = true
		return treasure
	return {"error": OK, "events": []}


static func ending(state: GameState, outcome: GameState.Outcome) -> Dictionary:
	var lines := [[0x374d, ZUO_CI, -1], [0x3753]]
	if outcome == GameState.Outcome.VICTORY:
		var victory := 0x3760 if state.cities[JIANGLING].owner == state.player_force else 0x375f
		lines = [[victory], [0x3542, LIU_BEI], [0x3543, ZHUGE_LIANG], [0x3544, LIU_BEI], [0x3545]]
		if state.shu_yiling_liu_bei_ill:
			lines = [[victory], [0x3539, LIU_BEI], [0x353a, ZHUGE_LIANG], [0x353b, LIU_BEI], [0x353c, ZHUGE_LIANG],
				[0x353d, LIU_BEI], [0x353e, ZHUGE_LIANG], [0x353f, LIU_BEI], [0x3540, ZHUGE_LIANG], [0x3541]]
	var result := Dialogue.prepare(state, ZITONG, lines)
	if result["error"] == OK:
		var messages: Array = result["events"][0]["messages"]
		if outcome == GameState.Outcome.VICTORY:
			messages[0]["still_id"] = 284
			messages.back()["still_id"] = 286
		else:
			messages[1]["still_id"] = 290
	return result


static func next_route(state: GameState) -> int:
	return 20 if state.shu_yiling_liu_bei_ill else 21
