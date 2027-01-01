extends RefCounted
## The allied siege of Shu and Liu Bei's return at Huarong.

const Dialogue := preload("res://core/sim/scripted_dialogue.gd")
const History := preload("res://core/sim/historical_battle.gd")
const Sortie := preload("res://core/sim/trial_sortie.gd")
const Geometry := preload("res://core/sim/army_geometry.gd")

const LIU_SHAN := 616
const ZHUGE_LIANG := 278
const JIANG_WEI := 129
const ZHAO_YUN := 376
const WEI_YAN := 119
const LIU_BEI := 621
const GUAN_YU := 95
const SUN_QUAN := 349
const LU_XUN := 590
const CAO_PI := 330
const ZUO_CI := 682
const REPORTER := 695
const XIANGYANG := 29
const JIANGLING := 30
const YONGAN := 37
const CHENGDU := 40
const HUARONG := 142
const START := Vector3i(226, 1, 1)
const DEADLINE := 226 * 360 + 9 * 30
const GUIDE_MESSAGE := 0x3731
const FIRST_WU_COLUMN: Array[int] = [SUN_QUAN, LU_XUN, 342, 308, 270]
const SECOND_WU_COLUMN: Array[int] = [282, 236, 240, 548]
const LIU_BEI_COLUMN: Array[int] = [LIU_BEI, 502, 176]
const GUAN_YU_COLUMN: Array[int] = [GUAN_YU, 416]


static func introduction_pending(state: GameState) -> bool:
	return not state.trial_introduction_seen and Vector3i(state.year, state.month, state.day) == START


static func introduction(state: GameState) -> Dictionary:
	var opening := Dialogue.prepare(state, CHENGDU, [[0x3612, ZHUGE_LIANG], [0x3613, LIU_SHAN],
		[0x3614, ZHUGE_LIANG], [0x3615, LIU_SHAN], [0x3616, ZHUGE_LIANG]])
	if opening["error"] != OK:
		return opening
	opening["events"][0]["messages"].back()["guide_after"] = GUIDE_MESSAGE
	var bonus := History.shu_relic_bonus(state, 0x3617)
	if not bonus.is_empty():
		var reward := Dialogue.prepare(state, CHENGDU, bonus)
		if reward["error"] != OK:
			return reward
		opening["events"].append_array(reward["events"])
	return opening


static func opening_orders(state: GameState, terrain: RefCounted) -> Dictionary:
	var idle := {"error": OK, "events": []}
	var wu := History.realm(state, state.person_force(SUN_QUAN))
	var harbor: GameState.City = state.cities[JIANGLING]
	if wu == null or harbor.soldiers < 55000 or not (FIRST_WU_COLUMN + SECOND_WU_COLUMN).all(
			func(id: int) -> bool: return id in harbor.officers):
		return idle
	var first := Sortie.attack(state, terrain, wu.id, Vector2i(JIANGLING, YONGAN), FIRST_WU_COLUMN, 55000, 5, 23)
	if first["error"] != OK:
		return first
	var second := Sortie.attack(state, terrain, wu.id, Vector2i(JIANGLING, YONGAN), SECOND_WU_COLUMN, mini(45000, harbor.soldiers), 5, 23)
	if second["error"] != OK:
		return second
	if not first.has("army") and not second.has("army"):
		return idle
	state.shu_xiangyang_wu_deployed = true
	var warning := Dialogue.prepare(state, JIANGLING, [[0x361f, SUN_QUAN, wu.id], [0x3620, LU_XUN, wu.id],
		[0x3621, JIANG_WEI], [0x3622, ZHUGE_LIANG]])
	if warning["error"] != OK:
		return warning
	var ally := _ghost_relief(state, terrain)
	if ally["error"] != OK:
		return ally
	warning["events"].append_array(ally["events"])
	return warning


static func advance(state: GameState, terrain: RefCounted) -> Dictionary:
	var idle := {"error": OK, "events": []}
	if not state.shu_xiangyang_wu_deployed:
		return idle
	var wu := History.realm(state, state.person_force(SUN_QUAN))
	var harbor: GameState.City = state.cities[JIANGLING]
	if wu != null:
		for column: Array in [[FIRST_WU_COLUMN, 55000], [SECOND_WU_COLUMN, 45000]]:
			if harbor.soldiers < 15000:
				break
			var sent := Sortie.attack(state, terrain, wu.id, Vector2i(JIANGLING, YONGAN), column[0],
				mini(column[1], harbor.soldiers - 10000), 2, 23)
			if sent["error"] != OK:
				return sent
	return idle


static func _ghost_relief(state: GameState, terrain: RefCounted) -> Dictionary:
	var idle := {"error": OK, "events": []}
	var liu := History.realm(state, state.person_force(LIU_BEI))
	var harbor := state.building(HUARONG)
	if liu == null or harbor.soldiers < 20000 or not (LIU_BEI_COLUMN + GUAN_YU_COLUMN).all(
			func(id: int) -> bool: return id in harbor.officers):
		return idle
	var first := Sortie.attack(state, terrain, liu.id, Vector2i(HUARONG, XIANGYANG), LIU_BEI_COLUMN, mini(60000, harbor.soldiers), 2, 23)
	if first["error"] != OK or not first.has("army"):
		return first if first["error"] != OK else idle
	var second := Sortie.attack(state, terrain, liu.id, Vector2i(HUARONG, JIANGLING), GUAN_YU_COLUMN, mini(55000, harbor.soldiers), 2, 23)
	if second["error"] != OK:
		return second
	if not second.has("army"):
		return idle
	var arrival := Dialogue.prepare(state, HUARONG, [[0x3624, WEI_YAN], [0x3625, ZHAO_YUN],
		[0x3626, ZHUGE_LIANG], [0x3627, LIU_BEI, liu.id], [0x3628, GUAN_YU, liu.id]])
	if arrival["error"] == OK:
		state.shu_xiangyang_ghosts_arrived = true
	return arrival


static func garrison_encounter(state: GameState, terrain: RefCounted, army: GameState.Army, site: int) -> Dictionary:
	var idle := {"error": OK, "events": []}
	if not state.shu_xiangyang_ghosts_arrived or site not in [XIANGYANG, JIANGLING]:
		return idle
	var facing_wei := site == XIANGYANG
	var hero := LIU_BEI if facing_wei else GUAN_YU
	var lord := CAO_PI if facing_wei else SUN_QUAN
	var defender := History.realm(state, state.building(site).owner)
	var triggered := state.shu_xiangyang_wei_frightened if facing_wei else state.shu_xiangyang_wu_frightened
	if triggered or hero not in army.officers or defender == null or defender.ruler != lord:
		return idle
	var center: Vector2i = terrain.building_rect(state, site).get_center()
	if (Geometry.subcell_rect(army, terrain).get_center() / 5).distance_to(center / 5) >= 6.0:
		return idle
	var encounter := Dialogue.prepare(state, site, [[0x3774 if facing_wei else 0x3775, hero, army.owner],
		[0x3629 if facing_wei else 0x362a, REPORTER, defender.id]])
	if encounter["error"] == OK:
		History.insert_disorder(state, encounter, 1, hero, state.person_force(lord), 30)
		if facing_wei:
			state.shu_xiangyang_wei_frightened = true
		else:
			state.shu_xiangyang_wu_frightened = true
		encounter["resume_combat"] = true
	return encounter


static func settle(state: GameState) -> GameState.Outcome:
	var shu := History.realm(state, state.person_force(LIU_SHAN))
	if shu == null or shu.ruler != LIU_SHAN or state.persons[LIU_SHAN].status != 0:
		return GameState.Outcome.DEFEAT
	var allies := [shu, History.realm(state, state.person_force(LIU_BEI))]
	if History.realm(state, state.cities[YONGAN].owner) == shu and [XIANGYANG, JIANGLING].all(
			func(site: int) -> bool: return state.cities[site].owner >= 0 and History.realm(state, state.cities[site].owner) in allies):
		return GameState.Outcome.VICTORY
	var date := state.year * 360 + (state.month - 1) * 30 + state.day - 1
	return GameState.Outcome.TIME_LIMIT if date >= DEADLINE else GameState.Outcome.IN_PROGRESS


static func building_entered(_state: GameState, _site: int, _force: int) -> Dictionary:
	return {"error": OK, "events": []}


static func ending(state: GameState, outcome: GameState.Outcome) -> Dictionary:
	var won := outcome == GameState.Outcome.VICTORY
	var lines := [[0x374d, ZUO_CI, -1], [0x3753]]
	if won:
		lines = [[0x362b, ZHUGE_LIANG], [0x362c, LIU_BEI, state.person_force(LIU_BEI)], [0x362d, ZHUGE_LIANG], [0x362e]] \
			if state.shu_xiangyang_ghosts_arrived else [[0x362f, JIANG_WEI], [0x3630, ZHUGE_LIANG], [0x3631, JIANG_WEI], [0x3632]]
	var result := Dialogue.prepare(state, YONGAN, lines)
	if result["error"] == OK:
		result["events"][0]["messages"].back()["still_id"] = 289 if won else 290
	return result
